use std::sync::Arc;

use async_trait::async_trait;
use rusqlite::{params, OptionalExtension};
use tokio_rusqlite::Connection;

use crate::model::*;
use crate::store::{
    migration_files, migration_sql, AuditFilter, Db, DbError, DbResult, LockOutcome,
};

pub struct SqliteDb {
    conn: Connection,
}

impl SqliteDb {
    async fn q<T: Send + 'static>(
        &self,
        f: impl FnOnce(&mut rusqlite::Connection) -> rusqlite::Result<T> + Send + 'static,
    ) -> Result<T, tokio_rusqlite::Error> {
        self.conn
            .call(move |c| f(c).map_err(tokio_rusqlite::Error::from))
            .await
    }
}

pub async fn connect(path: &str) -> Result<Arc<dyn Db>, String> {
    let conn = Connection::open(path)
        .await
        .map_err(|e| format!("open sqlite {path}: {e}"))?;
    conn.call(|c| {
        c.execute_batch(
            "PRAGMA journal_mode=WAL;
             PRAGMA busy_timeout=5000;
             PRAGMA foreign_keys=1;
             PRAGMA synchronous=NORMAL;",
        )
        .map_err(tokio_rusqlite::Error::from)
    })
    .await
    .map_err(|e| format!("sqlite pragmas: {e}"))?;
    run_migrations(&conn).await?;
    Ok(Arc::new(SqliteDb { conn }))
}

fn dberr(e: tokio_rusqlite::Error) -> DbError {
    match e {
        tokio_rusqlite::Error::Rusqlite(rusqlite::Error::QueryReturnedNoRows) => DbError::NotFound,
        tokio_rusqlite::Error::Rusqlite(rusqlite::Error::SqliteFailure(se, _))
            if se.code == rusqlite::ErrorCode::ConstraintViolation =>
        {
            DbError::Conflict
        }
        other => DbError::Other(other.to_string()),
    }
}

async fn run_migrations(conn: &Connection) -> Result<(), String> {
    conn.call(|c| {
        c.execute_batch(
            "CREATE TABLE IF NOT EXISTS wfm_migrations(
               name TEXT PRIMARY KEY,
               applied_at INTEGER NOT NULL)",
        )
        .map_err(tokio_rusqlite::Error::from)
    })
    .await
    .map_err(|e| e.to_string())?;

    for file in migration_files("sqlite") {
        let sql = migration_sql(&file).ok_or_else(|| format!("migration {file} unreadable"))?;
        let fname = file.clone();
        let applied: i64 = conn
            .call(move |c| {
                c.query_row(
                    "SELECT COUNT(*) FROM wfm_migrations WHERE name=?",
                    [fname],
                    |r| r.get::<_, i64>(0),
                )
                .map_err(tokio_rusqlite::Error::from)
            })
            .await
            .map_err(|e| e.to_string())?;
        if applied > 0 {
            continue;
        }
        let fname = file.clone();
        conn.call(move |c| {
            let tx = c.transaction()?;
            tx.execute_batch(&sql)?;
            tx.execute(
                "INSERT INTO wfm_migrations(name, applied_at) VALUES(?, strftime('%s','now'))",
                [fname],
            )?;
            Ok(tx.commit()?)
        })
        .await
        .map_err(|e| format!("migration {file}: {e}"))?;
        tracing::info!(%file, "applied sqlite migration");
    }
    Ok(())
}

fn map_user(r: &rusqlite::Row<'_>) -> rusqlite::Result<User> {
    let role: i64 = r.get(4)?;
    Ok(User {
        id: r.get(0)?,
        username: r.get(1)?,
        display_name: r.get(2)?,
        role: Role::from_i64(role),
        role_name: Role::from_i64(role).as_str().to_string(),
        student_id: r.get(5)?,
        note: r.get(6)?,
        disabled: r.get::<_, i64>(7)? != 0,
        avatar: r.get(8)?,
        created_by: r.get(9)?,
        lineage: r.get(10)?,
        created_at: r.get(11)?,
        last_login: r.get(12)?,
        quota_bytes: r.get(13)?,
        class_id: r.get(14)?,
    })
}

fn map_class(r: &rusqlite::Row<'_>) -> rusqlite::Result<Class> {
    Ok(Class {
        id: r.get(0)?,
        owner_id: r.get(1)?,
        name: r.get(2)?,
        unmanaged: r.get::<_, i64>(3)? != 0,
        created_at: r.get(4)?,
        members: r.get(5).unwrap_or(0),
        teachers: r.get(6).unwrap_or(0),
    })
}

const CLASS_COLS: &str =
    "id,owner_id,name,unmanaged,created_at,(SELECT COUNT(*) FROM users u WHERE u.class_id=classes.id),(SELECT COUNT(*) FROM class_teachers ct WHERE ct.class_id=classes.id)";

const USER_COLS: &str =
    "id,username,display_name,pass_hash,role,student_id,note,disabled,avatar,created_by,lineage,created_at,last_login,quota_bytes,class_id";

const TEACHER_STUDENT_SCOPE: &str =
    "role=? AND (lineage LIKE ? OR class_id IN (SELECT c.id FROM classes c WHERE c.owner_id=? OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=c.id AND ct.teacher_id=?)))";

const PROJECT_COLS: &str = "id,owner_id,name,display_name,dir,folder_id,created_at,last_activity,pinned,template,status,submitted_at,reviewed_by,submit_allowed,submission_export_path,final_state,final_at,final_export_path,final_reviewed_by";

const FOREIGN_PROJECT_COLS: &str = "p.id,p.owner_id,p.name,p.display_name,p.dir,p.folder_id,p.created_at,p.last_activity,p.pinned,p.template,p.status,p.submitted_at,p.reviewed_by,p.submit_allowed,p.submission_export_path,p.final_state,p.final_at,p.final_export_path,p.final_reviewed_by";

fn map_project(r: &rusqlite::Row<'_>) -> rusqlite::Result<Project> {
    Ok(Project {
        id: r.get(0)?,
        owner_id: r.get(1)?,
        name: r.get(2)?,
        display_name: r.get(3)?,
        dir: r.get(4)?,
        folder_id: r.get(5)?,
        created_at: r.get(6)?,
        last_activity: r.get(7)?,
        pinned: r.get::<_, i64>(8)? != 0,
        template: r.get::<_, i64>(9)? != 0,
        status: r.get(10)?,
        submitted_at: r.get(11)?,
        reviewed_by: r.get(12)?,
        submit_allowed: r.get::<_, i64>(13)? != 0,
        submission_export_path: r.get(14)?,
        final_state: r.get(15)?,
        final_at: r.get(16)?,
        final_export_path: r.get(17)?,
        final_reviewed_by: r.get(18)?,
    })
}

fn map_project_file(r: &rusqlite::Row<'_>) -> rusqlite::Result<ProjectFile> {
    Ok(ProjectFile {
        project_id: r.get(0)?,
        path: r.get(1)?,
        hash: r.get(2)?,
        size: r.get::<_, i64>(3)? as u64,
        modified: r.get(4)?,
        rev: r.get(5)?,
    })
}

fn map_cas_object(r: &rusqlite::Row<'_>) -> rusqlite::Result<CasObject> {
    Ok(CasObject {
        hash: r.get(0)?,
        size: r.get::<_, i64>(1)? as u64,
        refs: r.get(2)?,
        pins: r.get(3)?,
        state: r.get(4)?,
        created_at: r.get(5)?,
        updated_at: r.get(6)?,
    })
}

fn map_cas_proxy(r: &rusqlite::Row<'_>) -> rusqlite::Result<CasProxy> {
    Ok(CasProxy {
        original_hash: r.get(0)?,
        proxy_hash: r.get(1)?,
        size: r.get::<_, i64>(2)? as u64,
        created_at: r.get(3)?,
    })
}

fn sqlite_conflict() -> rusqlite::Error {
    rusqlite::Error::SqliteFailure(
        rusqlite::ffi::Error::new(rusqlite::ffi::SQLITE_CONSTRAINT),
        Some("conflict".into()),
    )
}

fn cas_inc(tx: &rusqlite::Transaction<'_>, hash: &str, size: u64, ts: i64) -> rusqlite::Result<()> {
    tx.execute(
        "INSERT INTO cas_objects(hash,size,refs,pins,state,created_at,updated_at) VALUES(?,?,1,0,'ready',?,?)
         ON CONFLICT(hash) DO UPDATE SET refs=refs+1,state='ready',updated_at=excluded.updated_at",
        params![hash, size as i64, ts, ts],
    )?;
    Ok(())
}

fn cas_dec(tx: &rusqlite::Transaction<'_>, hash: &str, ts: i64) -> rusqlite::Result<()> {
    tx.execute(
        "UPDATE cas_objects SET refs=MAX(refs-1,0),updated_at=? WHERE hash=?",
        params![ts, hash],
    )?;
    Ok(())
}

fn map_foreign_project(r: &rusqlite::Row<'_>) -> rusqlite::Result<ForeignProject> {
    Ok(ForeignProject {
        project: map_project(r)?,
        owner_username: r.get(19)?,
        owner_name: r.get(20)?,
        relationship: r.get(21)?,
        in_subtree: r.get::<_, i64>(22)? != 0,
        share_level: r.get(23)?,
    })
}

fn map_folder(r: &rusqlite::Row<'_>) -> rusqlite::Result<Folder> {
    Ok(Folder {
        id: r.get(0)?,
        owner_id: r.get(1)?,
        name: r.get(2)?,
        created_at: r.get(3)?,
        parent_id: r.get(4)?,
    })
}

fn map_job(r: &rusqlite::Row<'_>) -> rusqlite::Result<RenderJob> {
    Ok(RenderJob {
        id: r.get(0)?,
        project_id: r.get(1)?,
        user_id: r.get(2)?,
        status: r.get(3)?,
        mode: r.get(4)?,
        spec: r.get(5)?,
        output_name: r.get(6)?,
        output_path: r.get(7)?,
        output_id: r.get(8)?,
        progress: r.get(9)?,
        error: r.get(10)?,
        worker: r.get(11)?,
        attempts: r.get(12)?,
        created_at: r.get(13)?,
        finished_at: r.get(14)?,
        status_text: r.get(15)?,
    })
}

const JOB_COLS: &str = "id,project_id,user_id,status,mode,spec,output_name,output_path,output_id,progress,error,worker,attempts,created_at,finished_at,status_text";

fn map_provider_account(r: &rusqlite::Row<'_>) -> rusqlite::Result<ProviderAccount> {
    Ok(ProviderAccount {
        id: r.get(0)?,
        user_id: r.get(1)?,
        provider: r.get(2)?,
        access_token_enc: r.get(3)?,
        refresh_token_enc: r.get(4)?,
        expires_at: r.get(5)?,
        scope: r.get(6)?,
        external_id: r.get(7)?,
        external_title: r.get(8)?,
        avatar_url: r.get(9)?,
        connected_at: r.get(10)?,
        updated_at: r.get(11)?,
    })
}

const PROVIDER_ACCOUNT_COLS: &str = "id,user_id,provider,access_token_enc,refresh_token_enc,expires_at,scope,external_id,external_title,avatar_url,connected_at,updated_at";

fn map_youtube_upload(r: &rusqlite::Row<'_>) -> rusqlite::Result<YouTubeUpload> {
    Ok(YouTubeUpload {
        id: r.get(0)?,
        user_id: r.get(1)?,
        project_id: r.get(2)?,
        render_id: r.get(3)?,
        account_id: r.get(4)?,
        parent_id: r.get(22)?,
        source_path: r.get(5)?,
        title: r.get(6)?,
        description: r.get(7)?,
        privacy: r.get(8)?,
        show_on_wfm: r.get::<_, i64>(18)? != 0,
        status: r.get(9)?,
        progress: r.get(10)?,
        error: r.get(11)?,
        upload_url_enc: r.get(12)?,
        video_id: r.get(13)?,
        thumbnail_mime: r.get(19)?,
        thumbnail_size: r.get(20)?,
        thumbnail_hash: r.get(21)?,
        attempts: r.get(14)?,
        created_at: r.get(15)?,
        updated_at: r.get(16)?,
        finished_at: r.get(17)?,
    })
}

const YOUTUBE_UPLOAD_COLS: &str = "id,user_id,project_id,render_id,account_id,source_path,title,description,privacy,status,progress,error,upload_url_enc,video_id,attempts,created_at,updated_at,finished_at,show_on_wfm,thumbnail_mime,thumbnail_size,thumbnail_hash,parent_id";
const YOUTUBE_UPLOAD_COLS_PREFIXED: &str = "y.id,y.user_id,y.project_id,y.render_id,y.account_id,y.source_path,y.title,y.description,y.privacy,y.status,y.progress,y.error,y.upload_url_enc,y.video_id,y.attempts,y.created_at,y.updated_at,y.finished_at,y.show_on_wfm,y.thumbnail_mime,y.thumbnail_size,y.thumbnail_hash,y.parent_id";

fn map_video_view(r: &rusqlite::Row<'_>) -> rusqlite::Result<VideoView> {
    Ok(VideoView {
        upload: map_youtube_upload(r)?,
        owner_username: r.get(23)?,
        owner_name: r.get(24)?,
        owner_avatar: r.get(25)?,
        project_name: r.get(26)?,
    })
}

fn map_node(r: &rusqlite::Row<'_>) -> rusqlite::Result<RenderNode> {
    Ok(RenderNode {
        id: r.get(0)?,
        name: r.get(1)?,
        disabled: r.get::<_, i64>(2)? != 0,
        created_at: r.get(3)?,
        last_seen: r.get(4)?,
        internal: r.get::<_, i64>(5)? != 0,
        disabled_at: r.get(6)?,
        formats: decode_render_formats(&r.get::<_, String>(7)?),
        formats_error: r.get(8)?,
        formats_at: r.get(9)?,
    })
}

fn map_invite(r: &rusqlite::Row) -> rusqlite::Result<InviteCode> {
    Ok(InviteCode {
        id: r.get(0)?,
        code_hash: r.get(1)?,
        created_by: r.get(2)?,
        role: r.get(3)?,
        preset_username: r.get(4)?,
        preset_name: r.get(5)?,
        used_by: r.get(6)?,
        used_at: r.get(7)?,
        expires_at: r.get(8)?,
        revoked: r.get::<_, i64>(9)? != 0,
        created_at: r.get(10)?,
    })
}

fn map_share(r: &rusqlite::Row) -> rusqlite::Result<ProjectShare> {
    Ok(ProjectShare {
        id: r.get(0)?,
        project_id: r.get(1)?,
        inviter_id: r.get(2)?,
        invitee_id: r.get(3)?,
        level: r.get(4)?,
        status: r.get(5)?,
        created_at: r.get(6)?,
        responded_at: r.get(7)?,
    })
}

fn map_link(r: &rusqlite::Row) -> rusqlite::Result<ProjectLink> {
    Ok(ProjectLink {
        id: r.get(0)?,
        token_hash: r.get(1)?,
        project_id: r.get(2)?,
        scope: r.get(3)?,
        created_by: r.get(4)?,
        created_at: r.get(5)?,
        expires_at: r.get(6)?,
        revoked: r.get::<_, i64>(7)? != 0,
    })
}

fn map_notification(r: &rusqlite::Row) -> rusqlite::Result<Notification> {
    let payload: String = r.get(2)?;
    Ok(Notification {
        id: r.get(0)?,
        kind: r.get(1)?,
        payload: serde_json::from_str(&payload).unwrap_or(serde_json::Value::Null),
        read_at: r.get(3)?,
        created_at: r.get(4)?,
    })
}

fn map_auto_share(r: &rusqlite::Row) -> rusqlite::Result<AutoShare> {
    Ok(AutoShare {
        id: r.get(0)?,
        owner_id: r.get(1)?,
        invitee_id: r.get(2)?,
        level: r.get(3)?,
        status: r.get(4)?,
        created_at: r.get(5)?,
    })
}

fn map_auto_share_view(r: &rusqlite::Row) -> rusqlite::Result<AutoShareView> {
    Ok(AutoShareView {
        id: r.get(0)?,
        invitee_id: r.get(1)?,
        invitee_username: r.get(2)?,
        invitee_name: r.get(3)?,
        owner_username: r.get(4)?,
        owner_name: r.get(5)?,
        level: r.get(6)?,
        status: r.get(7)?,
        created_at: r.get(8)?,
    })
}

fn map_announcement(r: &rusqlite::Row) -> rusqlite::Result<Announcement> {
    Ok(Announcement {
        id: r.get(0)?,
        author_id: r.get(1)?,
        title: r.get(2)?,
        body: r.get(3)?,
        comments_enabled: r.get::<_, i64>(4)? != 0,
        reactions_enabled: r.get::<_, i64>(5)? != 0,
        created_at: r.get(6)?,
        edited_at: r.get(7)?,
    })
}

fn map_share_view(r: &rusqlite::Row) -> rusqlite::Result<ShareView> {
    Ok(ShareView {
        id: r.get(0)?,
        project_id: r.get(1)?,
        inviter_id: r.get(2)?,
        invitee_id: r.get(3)?,
        level: r.get(4)?,
        status: r.get(5)?,
        created_at: r.get(6)?,
        responded_at: r.get(7)?,
        project_name: r.get(8)?,
        inviter_username: r.get(9)?,
        invitee_username: r.get(10)?,
        invitee_name: r.get(11)?,
        template: r.get::<_, i64>(12)? != 0,
    })
}

fn map_assignment(r: &rusqlite::Row) -> rusqlite::Result<Assignment> {
    Ok(Assignment {
        id: r.get(0)?,
        project_id: r.get(1)?,
        teacher_id: r.get(2)?,
        allow_withdraw: r.get::<_, i64>(3)? != 0,
        max_submissions: r.get(4)?,
        due_at: r.get(5)?,
        hidden: r.get::<_, i64>(6)? != 0,
        locked: r.get::<_, i64>(7)? != 0,
        created_at: r.get(8)?,
    })
}

const ASSIGNMENT_COLS: &str =
    "id,project_id,teacher_id,allow_withdraw,max_submissions,due_at,hidden,locked,created_at";

fn map_comment(r: &rusqlite::Row) -> rusqlite::Result<CommentView> {
    Ok(CommentView {
        id: r.get(0)?,
        project_id: r.get(1)?,
        user_id: r.get(2)?,
        username: r.get(3)?,
        display_name: r.get(4)?,
        avatar: r.get(8)?,
        body: r.get(5)?,
        parent_id: r.get(9)?,
        created_at: r.get(6)?,
        edited_at: r.get(7)?,
    })
}

const SHARE_VIEW_COLS: &str = "s.id,s.project_id,s.inviter_id,s.invitee_id,s.level,s.status,s.created_at,s.responded_at,p.name,iv.username,ie.username,ie.display_name,p.template";
const SHARE_VIEW_JOINS: &str = "JOIN projects p ON p.id=s.project_id JOIN users iv ON iv.id=s.inviter_id JOIN users ie ON ie.id=s.invitee_id";

fn map_audit(r: &rusqlite::Row<'_>) -> rusqlite::Result<AuditEntry> {
    Ok(AuditEntry {
        id: r.get(0)?,
        ts: r.get(1)?,
        scope: r.get(2)?,
        actor_id: r.get(3)?,
        actor_name: r.get(4)?,
        action: r.get(5)?,
        target: r.get(6)?,
        detail: r.get(7)?,
    })
}

#[async_trait]
impl Db for SqliteDb {
    async fn user_by_id(&self, id: &str) -> DbResult<User> {
        let id = id.to_string();
        self.q(move |c| {
            c.query_row(
                &format!("SELECT {USER_COLS} FROM users WHERE id=?"),
                [id],
                map_user,
            )
        })
        .await
        .map_err(dberr)
    }

    async fn user_by_name(&self, name: &str) -> DbResult<(User, String)> {
        let name = name.to_string();
        self.q(move |c| {
            c.query_row(
                &format!("SELECT {USER_COLS} FROM users WHERE username=?"),
                [name],
                |r| Ok((map_user(r)?, r.get::<_, String>(3)?)),
            )
        })
        .await
        .map_err(dberr)
    }

    async fn create_user(&self, u: &User, pass_hash: &str) -> DbResult<()> {
        let (u, h) = (u.clone(), pass_hash.to_string());
        self.q(move |c| {
            c.execute(
                &format!("INSERT INTO users({USER_COLS}) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)"),
                params![
                    u.id,
                    u.username,
                    u.display_name,
                    h,
                    u.role as i64,
                    u.student_id,
                    u.note,
                    u.disabled as i64,
                    u.avatar,
                    u.created_by,
                    u.lineage,
                    u.created_at,
                    u.last_login,
                    u.quota_bytes,
                    u.class_id
                ],
            )
            .map(|_| ())
        })
        .await
        .map_err(dberr)
    }

    async fn create_owner(&self, u: &User, pass_hash: &str) -> DbResult<bool> {
        let (u, h) = (u.clone(), pass_hash.to_string());
        self.q(move |c| {
                c.execute(
                    &format!("INSERT INTO users({USER_COLS}) SELECT ?,?,?,?,?,?,?,?,?,?,?,?,?,?,? WHERE NOT EXISTS(SELECT 1 FROM users WHERE role=?)"),
                    params![
                        u.id, u.username, u.display_name, h, u.role as i64, u.student_id,
                        u.note, u.disabled as i64, u.avatar, u.created_by, u.lineage, u.created_at,
                        u.last_login, u.quota_bytes, u.class_id, Role::Owner as i64
                    ],
                )
            })
            .await
            .map(|n| n > 0)
            .map_err(dberr)
    }

    async fn set_password(&self, id: &str, pass_hash: &str) -> DbResult<()> {
        let (id, h) = (id.to_string(), pass_hash.to_string());
        self.q(move |c| c.execute("UPDATE users SET pass_hash=? WHERE id=?", params![h, id]))
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn update_user(&self, u: &User) -> DbResult<()> {
        let u = u.clone();
        self.q(move |c| {
                c.execute(
                    "UPDATE users SET username=?, display_name=?, role=?, student_id=?, note=?, quota_bytes=?, class_id=? WHERE id=?",
                    params![
                        u.username,
                        u.display_name,
                        u.role as i64,
                        u.student_id,
                        u.note,
                        u.quota_bytes,
                        u.class_id,
                        u.id
                    ],
                )
            })
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn set_user_avatar(&self, id: &str, key: &str) -> DbResult<()> {
        let (id, key) = (id.to_string(), key.to_string());
        self.q(move |c| {
            c.execute("UPDATE users SET avatar=? WHERE id=?", params![key, id])
                .map(|_| ())
        })
        .await
        .map_err(dberr)
    }

    async fn set_user_disabled(&self, id: &str, disabled: bool) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE users SET disabled=?, cascade_disabled_by='' WHERE id=?",
                params![disabled as i64, id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn teacher_cascade_count(&self, teacher_id: &str, disabled: bool) -> DbResult<i64> {
        let id = teacher_id.to_string();
        self.q(move |c| {
            if disabled {
                let like = format!("%/{id}/%");
                c.query_row(
                    &format!("SELECT COUNT(*) FROM users WHERE disabled=0 AND {TEACHER_STUDENT_SCOPE}"),
                    params![Role::Student as i64, like, id, id],
                    |r| r.get(0),
                )
            } else {
                c.query_row(
                    "SELECT COUNT(*) FROM users WHERE role=? AND disabled=1 AND cascade_disabled_by=?",
                    params![Role::Student as i64, id],
                    |r| r.get(0),
                )
            }
        })
        .await
        .map_err(dberr)
    }

    async fn set_teacher_disabled(
        &self,
        teacher_id: &str,
        disabled: bool,
        cascade: bool,
    ) -> DbResult<Vec<User>> {
        let id = teacher_id.to_string();
        self.q(move |c| {
            let tx = c.transaction()?;
            tx.execute(
                "UPDATE users SET disabled=? WHERE id=?",
                params![disabled as i64, &id],
            )?;
            if disabled {
                tx.execute("DELETE FROM sessions WHERE user_id=?", [&id])?;
            }
            let mut changed = Vec::new();
            if cascade {
                if disabled {
                    let like = format!("%/{id}/%");
                    let mut st = tx.prepare(&format!(
                        "SELECT {USER_COLS} FROM users WHERE disabled=0 AND {TEACHER_STUDENT_SCOPE}"
                    ))?;
                    changed = st
                        .query_map(params![Role::Student as i64, like, &id, &id], map_user)?
                        .collect::<rusqlite::Result<Vec<_>>>()?;
                    drop(st);
                    for u in &changed {
                        tx.execute(
                            "UPDATE users SET disabled=1, cascade_disabled_by=? WHERE id=?",
                            params![&id, &u.id],
                        )?;
                        tx.execute("DELETE FROM sessions WHERE user_id=?", [&u.id])?;
                    }
                } else {
                    let mut st = tx.prepare(&format!(
                        "SELECT {USER_COLS} FROM users WHERE role=? AND disabled=1 AND cascade_disabled_by=?"
                    ))?;
                    changed = st
                        .query_map(params![Role::Student as i64, &id], map_user)?
                        .collect::<rusqlite::Result<Vec<_>>>()?;
                    drop(st);
                    for u in &changed {
                        tx.execute(
                            "UPDATE users SET disabled=0, cascade_disabled_by='' WHERE id=?",
                            [&u.id],
                        )?;
                    }
                }
            }
            tx.commit()?;
            Ok(changed)
        })
        .await
        .map_err(dberr)
    }

    async fn delete_user(&self, id: &str) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            let tx = c.transaction()?;
            tx.execute("DELETE FROM sessions WHERE user_id=?", [&id])?;
            tx.execute(
                "UPDATE users SET class_id='' WHERE class_id IN (SELECT id FROM classes WHERE owner_id=?)",
                [&id],
            )?;
            tx.execute(
                "DELETE FROM class_teachers WHERE teacher_id=? OR class_id IN (SELECT id FROM classes WHERE owner_id=?)",
                params![id, id],
            )?;
            tx.execute("DELETE FROM classes WHERE owner_id=?", [&id])?;
            tx.execute("DELETE FROM progress_templates WHERE user_id=?", [&id])?;
            tx.execute("DELETE FROM provider_accounts WHERE user_id=?", [&id])?;
            tx.execute("DELETE FROM youtube_uploads WHERE user_id=?", [&id])?;
            tx.execute("DELETE FROM users WHERE id=?", [&id])?;
            tx.commit()
        })
        .await
        .map_err(dberr)
    }

    async fn touch_login(&self, id: &str, ts: i64) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| c.execute("UPDATE users SET last_login=? WHERE id=?", params![ts, id]))
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn owner_count(&self) -> DbResult<i64> {
        self.q(|c| {
            c.query_row(
                "SELECT COUNT(*) FROM users WHERE role=?",
                [Role::Owner as i64],
                |r| r.get(0),
            )
        })
        .await
        .map_err(dberr)
    }

    async fn managed_users(&self, actor: &User) -> DbResult<Vec<User>> {
        let (role, id, aid) = (
            actor.role as i64,
            format!("%/{}/%", actor.id),
            actor.id.clone(),
        );
        self.q(move |c| {
                let mut st = c.prepare(&format!(
                    "SELECT {USER_COLS} FROM users WHERE role < ? AND (lineage LIKE ? OR id=? OR (? >= ? AND class_id IN (SELECT c.id FROM classes c WHERE c.owner_id=? OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=c.id AND ct.teacher_id=?)))) ORDER BY created_at"
                ))?;
                let rows = st.query_map(
                    params![role, id, aid, role, Role::Teacher as i64, aid, aid],
                    map_user,
                )?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn visible_users(&self, actor: &User) -> DbResult<Vec<User>> {
        // Classmates only exist for students: a sentinel class matches nothing for
        // anyone else (the class_id<>'' guard rejects empty matches).
        let (role, sub, lin, sib, sid, scls) = (
            actor.role as i64,
            format!("%/{}/%", actor.id),
            format!("/{}/", actor.lineage.trim_matches('/')),
            if actor.role == crate::model::Role::Student {
                actor.class_id.clone()
            } else {
                String::new()
            },
            actor.id.clone(),
            actor.class_id.clone(),
        );
        self.q(move |c| {
                let mut st = c.prepare(&format!(
                    "SELECT {USER_COLS} FROM users WHERE id<>? AND ((role<? AND lineage LIKE ?) OR ? LIKE '%/'||id||'/%' OR (role=? AND class_id=? AND class_id<>'') OR ((role>=? OR ?>=?) AND EXISTS(SELECT 1 FROM classes k WHERE (k.owner_id=users.id OR users.class_id=k.id OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=k.id AND ct.teacher_id=users.id)) AND (k.owner_id=? OR k.id=? OR EXISTS(SELECT 1 FROM class_teachers ca WHERE ca.class_id=k.id AND ca.teacher_id=?))))) ORDER BY created_at"
                ))?;
                let rows = st.query_map(
                    params![
                        sid,
                        role,
                        sub,
                        lin,
                        Role::Student as i64,
                        sib,
                        Role::Teacher as i64,
                        role,
                        Role::Teacher as i64,
                        sid,
                        scls,
                        sid
                    ],
                    map_user,
                )?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn classes_for(&self, actor: &User) -> DbResult<Vec<Class>> {
        let (id, cid, sub) = (
            actor.id.clone(),
            actor.class_id.clone(),
            format!("%/{}/%", actor.id),
        );
        self.q(move |c| {
                let mut st = c.prepare(&format!(
                    "SELECT {CLASS_COLS} FROM classes WHERE owner_id=? OR id=? OR owner_id IN (SELECT id FROM users WHERE lineage LIKE ?) OR id IN (SELECT class_id FROM class_teachers WHERE teacher_id=?) ORDER BY unmanaged DESC, created_at"
                ))?;
                let rows = st.query_map(params![id, cid, sub, id], map_class)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn class_by_id(&self, id: &str) -> DbResult<Class> {
        let id = id.to_string();
        self.q(move |c| {
            c.query_row(
                &format!("SELECT {CLASS_COLS} FROM classes WHERE id=?"),
                [id],
                map_class,
            )
        })
        .await
        .map_err(dberr)
    }

    async fn create_class(&self, c: &Class) -> DbResult<()> {
        let c = c.clone();
        self.q(move |conn| {
            conn.execute(
                "INSERT INTO classes(id,owner_id,name,unmanaged,created_at) VALUES(?,?,?,?,?)",
                params![c.id, c.owner_id, c.name, c.unmanaged as i64, c.created_at],
            )
            .map(|_| ())
        })
        .await
        .map_err(dberr)
    }

    async fn rename_class(&self, id: &str, name: &str) -> DbResult<bool> {
        let (id, name) = (id.to_string(), name.to_string());
        self.q(move |c| c.execute("UPDATE classes SET name=? WHERE id=?", params![name, id]))
            .await
            .map(|n| n > 0)
            .map_err(dberr)
    }

    async fn delete_class(&self, id: &str, fallback: &str) -> DbResult<()> {
        let (id, fallback) = (id.to_string(), fallback.to_string());
        self.q(move |c| {
            let tx = c.transaction()?;
            tx.execute(
                "UPDATE users SET class_id=? WHERE class_id=?",
                params![fallback, id],
            )?;
            tx.execute("DELETE FROM class_teachers WHERE class_id=?", [&id])?;
            let n = tx.execute("DELETE FROM classes WHERE id=? AND unmanaged=0", [&id])?;
            if n == 0 {
                return Err(rusqlite::Error::QueryReturnedNoRows);
            }
            tx.commit()
        })
        .await
        .map_err(dberr)
    }

    async fn unmanaged_class(&self, owner: &User) -> DbResult<Class> {
        let owner = owner.clone();
        self.q(move |c| {
            c.execute(
                "INSERT OR IGNORE INTO classes(id,owner_id,name,unmanaged,created_at) VALUES(?,?,'unmanaged',1,strftime('%s','now'))",
                params![crate::model::new_id(), owner.id],
            )?;
            let by_flag = format!("SELECT {CLASS_COLS} FROM classes WHERE owner_id=? AND unmanaged=1");
            match c.query_row(&by_flag, [&owner.id], map_class) {
                Ok(cls) => Ok(cls),
                Err(rusqlite::Error::QueryReturnedNoRows) => {
                    // A regular class named "unmanaged" blocked the insert; promote it.
                    c.execute(
                        "UPDATE classes SET unmanaged=1 WHERE owner_id=? AND name='unmanaged'",
                        [&owner.id],
                    )?;
                    c.query_row(&by_flag, [&owner.id], map_class)
                }
                Err(e) => Err(e),
            }
        })
        .await
        .map_err(dberr)
    }

    async fn class_teachers(&self, class_id: &str) -> DbResult<Vec<User>> {
        let class_id = class_id.to_string();
        self.q(move |c| {
                let mut st = c.prepare(&format!(
                    "SELECT {USER_COLS} FROM users WHERE id IN (SELECT teacher_id FROM class_teachers WHERE class_id=?) ORDER BY created_at"
                ))?;
                let rows = st.query_map([&class_id], map_user)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn class_teacher_add(&self, class_id: &str, teacher_id: &str, ts: i64) -> DbResult<()> {
        let (class_id, teacher_id) = (class_id.to_string(), teacher_id.to_string());
        self.q(move |c| {
            c.execute(
                "INSERT OR IGNORE INTO class_teachers(class_id,teacher_id,created_at) VALUES(?,?,?)",
                params![class_id, teacher_id, ts],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn class_teacher_remove(&self, class_id: &str, teacher_id: &str) -> DbResult<bool> {
        let (class_id, teacher_id) = (class_id.to_string(), teacher_id.to_string());
        self.q(move |c| {
            c.execute(
                "DELETE FROM class_teachers WHERE class_id=? AND teacher_id=?",
                params![class_id, teacher_id],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn class_teacher_purge(&self, teacher_id: &str) -> DbResult<()> {
        let teacher_id = teacher_id.to_string();
        self.q(move |c| {
            c.execute(
                "DELETE FROM class_teachers WHERE teacher_id=?",
                [&teacher_id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn co_teaches(&self, class_id: &str, teacher_id: &str) -> DbResult<bool> {
        let (class_id, teacher_id) = (class_id.to_string(), teacher_id.to_string());
        self.q(move |c| {
            c.query_row(
                "SELECT EXISTS(SELECT 1 FROM class_teachers WHERE class_id=? AND teacher_id=?)",
                params![class_id, teacher_id],
                |r| r.get(0),
            )
        })
        .await
        .map_err(dberr)
    }

    async fn teaches_member(&self, actor: &User, target: &User) -> DbResult<bool> {
        if actor.role < Role::Teacher || target.class_id.is_empty() {
            return Ok(false);
        }
        let (cid, aid) = (target.class_id.clone(), actor.id.clone());
        self.q(move |c| {
            c.query_row(
                "SELECT EXISTS(SELECT 1 FROM classes WHERE id=? AND (owner_id=? OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=classes.id AND ct.teacher_id=?)))",
                params![cid, aid, aid],
                |r| r.get(0),
            )
        })
        .await
        .map_err(dberr)
    }

    async fn shares_taught_class(&self, a: &User, b: &User) -> DbResult<bool> {
        if a.role < Role::Teacher && b.role < Role::Teacher {
            return Ok(false);
        }
        let (aid, acid, bid, bcid) = (
            a.id.clone(),
            a.class_id.clone(),
            b.id.clone(),
            b.class_id.clone(),
        );
        self.q(move |c| {
            c.query_row(
                "SELECT EXISTS(SELECT 1 FROM classes k WHERE (k.owner_id=? OR k.id=? OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=k.id AND ct.teacher_id=?)) AND (k.owner_id=? OR k.id=? OR EXISTS(SELECT 1 FROM class_teachers cb WHERE cb.class_id=k.id AND cb.teacher_id=?)))",
                params![aid, acid, aid, bid, bcid, bid],
                |r| r.get(0),
            )
        })
        .await
        .map_err(dberr)
    }

    async fn create_session(
        &self,
        token_hash: &str,
        user_id: &str,
        csrf: &str,
        expires: i64,
        ip: &str,
        ua: &str,
    ) -> DbResult<()> {
        let v: Vec<String> = [token_hash, user_id, csrf, ip, ua]
            .iter()
            .map(|s| s.to_string())
            .collect();
        self.q(move |c| {
                c.execute(
                    "INSERT INTO sessions(token_hash,user_id,csrf,created_at,expires_at,ip,ua) VALUES(?,?,?,strftime('%s','now'),?,?,?)",
                    params![v[0], v[1], v[2], expires, v[3], v[4]],
                )
            })
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn session_user(&self, token_hash: &str, now: i64) -> DbResult<(String, String)> {
        let th = token_hash.to_string();
        self.q(move |c| {
            let row = c
                .query_row(
                    "SELECT user_id,csrf,expires_at FROM sessions WHERE token_hash=?",
                    [&th],
                    |r| {
                        Ok((
                            r.get::<_, String>(0)?,
                            r.get::<_, String>(1)?,
                            r.get::<_, i64>(2)?,
                        ))
                    },
                )
                .optional()?;
            match row {
                Some((uid, csrf, exp)) if exp > now => {
                    c.execute(
                        "UPDATE sessions SET last_seen=? WHERE token_hash=?",
                        params![now, th],
                    )?;
                    Ok(Some((uid, csrf)))
                }
                Some(_) => {
                    c.execute("DELETE FROM sessions WHERE token_hash=?", [&th])?;
                    Ok(None)
                }
                None => Ok(None),
            }
        })
        .await
        .map_err(dberr)?
        .ok_or(DbError::NotFound)
    }

    async fn create_media_token(
        &self,
        token_hash: &str,
        user_id: &str,
        project_id: &str,
        expires: i64,
    ) -> DbResult<()> {
        let v: Vec<String> = [token_hash, user_id, project_id]
            .iter()
            .map(|s| s.to_string())
            .collect();
        self.q(move |c| {
            c.execute(
                "INSERT INTO media_tokens(token_hash,user_id,project_id,created_at,expires_at) VALUES(?,?,?,strftime('%s','now'),?)",
                params![v[0], v[1], v[2], expires],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn media_token_project(&self, token_hash: &str, now: i64) -> DbResult<(String, String)> {
        let th = token_hash.to_string();
        self.q(move |c| {
            let row = c
                .query_row(
                    "SELECT user_id,project_id,expires_at FROM media_tokens WHERE token_hash=?",
                    [&th],
                    |r| {
                        Ok((
                            r.get::<_, String>(0)?,
                            r.get::<_, String>(1)?,
                            r.get::<_, i64>(2)?,
                        ))
                    },
                )
                .optional()?;
            match row {
                Some((uid, pid, exp)) if exp > now => Ok(Some((uid, pid))),
                Some(_) => {
                    c.execute("DELETE FROM media_tokens WHERE token_hash=?", [&th])?;
                    Ok(None)
                }
                None => {
                    c.execute("DELETE FROM media_tokens WHERE expires_at<=?", [now])?;
                    Ok(None)
                }
            }
        })
        .await
        .map_err(dberr)?
        .ok_or(DbError::NotFound)
    }

    async fn delete_session(&self, token_hash: &str) -> DbResult<()> {
        let th = token_hash.to_string();
        self.q(move |c| c.execute("DELETE FROM sessions WHERE token_hash=?", [th]))
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn delete_user_sessions(&self, user_id: &str) -> DbResult<()> {
        let uid = user_id.to_string();
        self.q(move |c| c.execute("DELETE FROM sessions WHERE user_id=?", [uid]))
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn list_sessions(&self, user_id: &str) -> DbResult<Vec<SessionInfo>> {
        let uid = user_id.to_string();
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT token_hash,ip,ua,created_at,expires_at,last_seen FROM sessions WHERE user_id=? ORDER BY created_at DESC",
                )?;
                let rows = st
                    .query_map([&uid], |r| {
                        Ok(SessionInfo {
                            id: r.get(0)?,
                            ip: r.get(1)?,
                            ua: r.get(2)?,
                            created_at: r.get(3)?,
                            expires_at: r.get(4)?,
                            last_seen: r.get(5)?,
                        })
                    })?
                    .collect::<rusqlite::Result<Vec<_>>>()?;
                Ok(rows)
            })
            .await
            .map_err(dberr)
    }

    async fn delete_user_session(&self, user_id: &str, token_hash: &str) -> DbResult<()> {
        let (uid, th) = (user_id.to_string(), token_hash.to_string());
        self.q(move |c| {
            c.execute(
                "DELETE FROM sessions WHERE user_id=? AND token_hash=?",
                params![uid, th],
            )
        })
        .await
        .map_err(dberr)?;
        Ok(())
    }

    async fn delete_user_sessions_except(&self, user_id: &str, token_hash: &str) -> DbResult<()> {
        let uid = user_id.to_string();
        let th = token_hash.to_string();
        self.q(move |c| {
            c.execute(
                "DELETE FROM sessions WHERE user_id=? AND token_hash<>?",
                [uid, th],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn clean_sessions(&self, now: i64) -> DbResult<()> {
        self.q(move |c| c.execute("DELETE FROM sessions WHERE expires_at<?", [now]))
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn create_project(&self, p: &Project) -> DbResult<()> {
        let p = p.clone();
        self.q(move |c| {
                c.execute(
                    "INSERT INTO projects(id,owner_id,name,display_name,dir,folder_id,created_at,last_activity,pinned,template,status,submitted_at,reviewed_by) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)",
                    params![p.id, p.owner_id, p.name, p.display_name, p.dir, p.folder_id, p.created_at, p.last_activity, p.pinned, p.template, p.status, p.submitted_at, p.reviewed_by],
                )
            })
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn project_by_id(&self, id: &str) -> DbResult<Project> {
        let id = id.to_string();
        self.q(move |c| {
            c.query_row(
                &format!("SELECT {PROJECT_COLS} FROM projects WHERE id=?"),
                [id],
                map_project,
            )
        })
        .await
        .map_err(dberr)
    }

    async fn projects_by_owner(&self, owner_id: &str) -> DbResult<Vec<Project>> {
        let oid = owner_id.to_string();
        self.q(move |c| {
            let mut st = c.prepare(&format!(
                "SELECT {PROJECT_COLS} FROM projects WHERE owner_id=? ORDER BY created_at DESC"
            ))?;
            let rows = st.query_map([oid], map_project)?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn foreign_projects_visible(&self, actor: &User) -> DbResult<Vec<ForeignProject>> {
        let (aid, role, sub) = (
            actor.id.clone(),
            actor.role as i64,
            format!("%/{}/%", actor.id),
        );
        self.q(move |c| {
            let mut st = c.prepare(&format!(
                "SELECT * FROM (SELECT {FOREIGN_PROJECT_COLS},u.username AS owner_username,u.display_name AS owner_name,CASE WHEN (u.role=? AND ((?<>? AND u.role<? AND u.lineage LIKE ?) OR (?>=? AND u.class_id IN (SELECT c.id FROM classes c WHERE c.owner_id=? OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=c.id AND ct.teacher_id=?))))) THEN 'student' ELSE 'shared' END AS relationship,CASE WHEN u.role<? AND u.lineage LIKE ? THEN 1 ELSE 0 END AS in_subtree,COALESCE(sh.level,'') AS share_level FROM projects p JOIN users u ON u.id=p.owner_id LEFT JOIN project_shares sh ON sh.project_id=p.id AND sh.invitee_id=? AND sh.status='accepted') WHERE relationship='student' OR share_level<>'' ORDER BY created_at DESC"
            ))?;
            let rows = st.query_map(
                params![
                    Role::Student as i64,
                    role,
                    Role::Owner as i64,
                    role,
                    &sub,
                    role,
                    Role::Teacher as i64,
                    &aid,
                    &aid,
                    role,
                    &sub,
                    &aid
                ],
                map_foreign_project,
            )?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn user_in_subtree(&self, actor: &User, user_id: &str) -> DbResult<bool> {
        let (role, pat, uid) = (
            actor.role as i64,
            format!("%/{}/%", actor.id),
            user_id.to_string(),
        );
        self.q(move |c| {
            c.query_row(
                "SELECT 1 FROM users WHERE id=? AND role < ? AND lineage LIKE ?",
                params![uid, role, pat],
                |_| Ok(()),
            )
            .map(|_| true)
            .or_else(|e| match e {
                rusqlite::Error::QueryReturnedNoRows => Ok(false),
                e => Err(e),
            })
        })
        .await
        .map_err(dberr)
    }

    async fn set_project_owner(&self, id: &str, owner_id: &str) -> DbResult<()> {
        let (id, oid) = (id.to_string(), owner_id.to_string());
        self.q(move |c| {
            c.execute(
                "UPDATE projects SET owner_id=? WHERE id=?",
                params![oid, id],
            )?;
            Ok(())
        })
        .await
        .map_err(dberr)
    }

    async fn update_project(&self, id: &str, display_name: &str, folder_id: &str) -> DbResult<()> {
        let (id, name, fid) = (
            id.to_string(),
            display_name.to_string(),
            folder_id.to_string(),
        );
        self.q(move |c| {
            c.execute(
                "UPDATE projects SET display_name=?, folder_id=? WHERE id=?",
                params![name, fid, id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn touch_project(&self, id: &str, ts: i64) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE projects SET last_activity=? WHERE id=? AND last_activity<?",
                params![ts, id, ts - 300],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn set_project_pinned(&self, id: &str, pinned: bool) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE projects SET pinned=? WHERE id=?",
                params![pinned as i64, id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn set_project_template(&self, id: &str, template: bool) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE projects SET template=? WHERE id=?",
                params![template as i64, id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn set_project_status(
        &self,
        id: &str,
        status: &str,
        submitted_at: i64,
        reviewed_by: &str,
    ) -> DbResult<()> {
        let id = id.to_string();
        let status = status.to_string();
        let reviewed_by = reviewed_by.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE projects SET status=?,submitted_at=?,reviewed_by=? WHERE id=?",
                params![status, submitted_at, reviewed_by, id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn set_project_submit_allowed(&self, id: &str, allowed: bool) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE projects SET submit_allowed=? WHERE id=?",
                params![allowed as i64, id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn set_project_submission_export(&self, id: &str, path: &str) -> DbResult<()> {
        let (id, path) = (id.to_string(), path.to_string());
        self.q(move |c| {
            c.execute(
                "UPDATE projects SET submission_export_path=? WHERE id=?",
                params![path, id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn set_project_final(
        &self,
        id: &str,
        state: &str,
        at: i64,
        export_path: &str,
        reviewed_by: &str,
    ) -> DbResult<()> {
        let (id, state, export_path, reviewed_by) = (
            id.to_string(),
            state.to_string(),
            export_path.to_string(),
            reviewed_by.to_string(),
        );
        self.q(move |c| {
            c.execute(
                "UPDATE projects SET final_state=?,final_at=?,final_export_path=?,final_reviewed_by=? WHERE id=?",
                params![state, at, export_path, reviewed_by, id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn turned_in_review(&self, actor: &User) -> DbResult<Vec<TurnedInReview>> {
        let (aid, sub) = (actor.id.clone(), format!("%/{}/%", actor.id));
        self.q(move |c| {
            let mut st = c.prepare(
                "SELECT a.id,sp.display_name,c.project_id,p.display_name,st.id,st.username,COALESCE(NULLIF(st.display_name,''),st.username),COALESCE(cl.id,''),COALESCE(cl.name,''),COALESCE(cl.unmanaged,0),COALESCE(cl.owner_id,a.teacher_id),COALESCE(NULLIF(ct.display_name,''),ct.username,NULLIF(au.display_name,''),au.username),p.status,p.submitted_at,c.submissions,a.due_at,p.submission_export_path FROM assignment_copies c JOIN assignments a ON a.id=c.assignment_id JOIN projects sp ON sp.id=a.project_id JOIN projects p ON p.id=c.project_id JOIN users st ON st.id=c.student_id JOIN users au ON au.id=a.teacher_id LEFT JOIN classes cl ON cl.id=st.class_id LEFT JOIN users ct ON ct.id=cl.owner_id WHERE p.status IN ('submitted','reviewed') AND (a.teacher_id=? OR st.lineage LIKE ? OR st.class_id IN (SELECT x.id FROM classes x WHERE x.owner_id=? OR EXISTS(SELECT 1 FROM class_teachers ct2 WHERE ct2.class_id=x.id AND ct2.teacher_id=?))) ORDER BY cl.name,st.username,p.display_name",
            )?;
            let rows = st.query_map(params![aid, sub, aid, aid], |r| {
                let submitted_at: i64 = r.get(13)?;
                let due_at: i64 = r.get(15)?;
                Ok(TurnedInReview {
                    assignment_id: r.get(0)?,
                    assignment_name: r.get(1)?,
                    project_id: r.get(2)?,
                    project_name: r.get(3)?,
                    student_id: r.get(4)?,
                    student_username: r.get(5)?,
                    student_name: r.get(6)?,
                    class_id: r.get(7)?,
                    class_name: r.get(8)?,
                    class_unmanaged: r.get::<_, i64>(9)? != 0,
                    teacher_id: r.get(10)?,
                    teacher_name: r.get(11)?,
                    status: r.get(12)?,
                    submitted_at,
                    submissions: r.get(14)?,
                    late: due_at > 0 && submitted_at > due_at,
                    export_path: r.get(16)?,
                })
            })?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn final_cut_review(&self, actor: &User) -> DbResult<Vec<FinalCutReview>> {
        let (aid, sub) = (actor.id.clone(), format!("%/{}/%", actor.id));
        self.q(move |c| {
            let mut st = c.prepare(
                "SELECT p.id,p.display_name,st.id,st.username,COALESCE(NULLIF(st.display_name,''),st.username),COALESCE(cl.id,''),COALESCE(cl.name,''),COALESCE(cl.unmanaged,0),COALESCE(cl.owner_id,''),COALESCE(NULLIF(ct.display_name,''),ct.username,''),p.final_state,p.final_at,p.final_export_path FROM projects p JOIN users st ON st.id=p.owner_id LEFT JOIN classes cl ON cl.id=st.class_id LEFT JOIN users ct ON ct.id=cl.owner_id WHERE p.final_state<>'' AND st.role=? AND (st.lineage LIKE ? OR st.class_id IN (SELECT x.id FROM classes x WHERE x.owner_id=? OR EXISTS(SELECT 1 FROM class_teachers ct2 WHERE ct2.class_id=x.id AND ct2.teacher_id=?))) ORDER BY cl.name,st.username,p.display_name",
            )?;
            let rows = st.query_map(params![Role::Student as i64, sub, aid, aid], |r| {
                Ok(FinalCutReview {
                    project_id: r.get(0)?,
                    project_name: r.get(1)?,
                    student_id: r.get(2)?,
                    student_username: r.get(3)?,
                    student_name: r.get(4)?,
                    class_id: r.get(5)?,
                    class_name: r.get(6)?,
                    class_unmanaged: r.get::<_, i64>(7)? != 0,
                    teacher_id: r.get(8)?,
                    teacher_name: r.get(9)?,
                    final_state: r.get(10)?,
                    final_at: r.get(11)?,
                    export_path: r.get(12)?,
                })
            })?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn file_ref(&self, project: &str, path: &str) -> DbResult<Option<ProjectFile>> {
        let (project, path) = (project.to_string(), path.to_string());
        self.q(move |c| {
            c.query_row(
                "SELECT project_id,path,hash,size,modified,rev FROM project_files WHERE project_id=? AND path=?",
                params![project, path],
                map_project_file,
            )
            .optional()
        })
        .await
        .map_err(dberr)
    }

    async fn file_refs_project(&self, project: &str) -> DbResult<Vec<ProjectFile>> {
        let project = project.to_string();
        self.q(move |c| {
            let mut st = c.prepare(
                "SELECT project_id,path,hash,size,modified,rev FROM project_files WHERE project_id=? ORDER BY path",
            )?;
            let rows = st.query_map([project], map_project_file)?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn file_refs_hash_owner(&self, owner: &str, hash: &str) -> DbResult<i64> {
        let (owner, hash) = (owner.to_string(), hash.to_string());
        self.q(move |c| {
            c.query_row(
                "SELECT COUNT(*) FROM project_files f JOIN projects p ON p.id=f.project_id WHERE p.owner_id=? AND f.hash=?",
                params![owner, hash],
                |r| r.get(0),
            )
        })
        .await
        .map_err(dberr)
    }

    async fn file_ref_put(
        &self,
        project: &str,
        path: &str,
        hash: &str,
        size: u64,
        modified: i64,
        rev: &str,
        unpin: bool,
    ) -> DbResult<()> {
        let (project, path, hash, rev) = (
            project.to_string(),
            path.to_string(),
            hash.to_string(),
            rev.to_string(),
        );
        self.q(move |c| {
            let tx = c.transaction()?;
            let old = tx
                .query_row(
                    "SELECT hash FROM project_files WHERE project_id=? AND path=?",
                    params![&project, &path],
                    |r| r.get::<_, String>(0),
                )
                .optional()?;
            let changed = old.as_deref() != Some(hash.as_str());
            tx.execute(
                "INSERT INTO project_files(project_id,path,hash,size,modified,rev) VALUES(?,?,?,?,?,?)
                 ON CONFLICT(project_id,path) DO UPDATE SET hash=excluded.hash,size=excluded.size,modified=excluded.modified,rev=excluded.rev",
                params![&project, &path, &hash, size as i64, modified, &rev],
            )?;
            if changed {
                cas_inc(&tx, &hash, size, modified)?;
                if let Some(old) = old {
                    cas_dec(&tx, &old, modified)?;
                }
            }
            if unpin {
                tx.execute(
                    "UPDATE cas_objects SET pins=MAX(pins-1,0),state='ready',updated_at=? WHERE hash=?",
                    params![modified, &hash],
                )?;
            } else {
                tx.execute(
                    "UPDATE cas_objects SET state='ready',updated_at=? WHERE hash=?",
                    params![modified, &hash],
                )?;
            }
            tx.commit()
        })
        .await
        .map_err(dberr)
    }

    async fn file_ref_insert_missing(
        &self,
        project: &str,
        path: &str,
        hash: &str,
        size: u64,
        modified: i64,
        rev: &str,
    ) -> DbResult<bool> {
        let (project, path, hash, rev) = (
            project.to_string(),
            path.to_string(),
            hash.to_string(),
            rev.to_string(),
        );
        self.q(move |c| {
            let tx = c.transaction()?;
            let n = tx.execute(
                "INSERT OR IGNORE INTO project_files(project_id,path,hash,size,modified,rev) VALUES(?,?,?,?,?,?)",
                params![&project, &path, &hash, size as i64, modified, &rev],
            )?;
            if n > 0 {
                cas_inc(&tx, &hash, size, modified)?;
            }
            tx.commit()?;
            Ok(n > 0)
        })
        .await
        .map_err(dberr)
    }

    async fn file_ref_delete(&self, project: &str, path: &str) -> DbResult<Option<ProjectFile>> {
        let (project, path) = (project.to_string(), path.to_string());
        self.q(move |c| {
            let tx = c.transaction()?;
            let old = tx
                .query_row(
                    "SELECT project_id,path,hash,size,modified,rev FROM project_files WHERE project_id=? AND path=?",
                    params![&project, &path],
                    map_project_file,
                )
                .optional()?;
            if let Some(f) = &old {
                tx.execute(
                    "DELETE FROM project_files WHERE project_id=? AND path=?",
                    params![&project, &path],
                )?;
                cas_dec(&tx, &f.hash, std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs() as i64).unwrap_or(0))?;
            }
            tx.commit()?;
            Ok(old)
        })
        .await
        .map_err(dberr)
    }

    async fn file_ref_delete_prefix(
        &self,
        project: &str,
        path: &str,
    ) -> DbResult<Vec<ProjectFile>> {
        let (project, path) = (project.to_string(), path.to_string());
        self.q(move |c| {
            let tx = c.transaction()?;
            let like = crate::store::like_prefix_pattern(&path);
            let mut st = tx.prepare(
                "SELECT project_id,path,hash,size,modified,rev FROM project_files WHERE project_id=? AND (path=? OR path LIKE ? ESCAPE '\\') ORDER BY path",
            )?;
            let rows = st
                .query_map(params![&project, &path, &like], map_project_file)?
                .collect::<rusqlite::Result<Vec<_>>>()?;
            drop(st);
            tx.execute(
                "DELETE FROM project_files WHERE project_id=? AND (path=? OR path LIKE ? ESCAPE '\\')",
                params![&project, &path, &like],
            )?;
            let now = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map(|d| d.as_secs() as i64)
                .unwrap_or(0);
            for f in &rows {
                cas_dec(&tx, &f.hash, now)?;
            }
            tx.commit()?;
            Ok(rows)
        })
        .await
        .map_err(dberr)
    }

    async fn file_ref_move_prefix(&self, project: &str, from: &str, to: &str) -> DbResult<u64> {
        let (project, from, to) = (project.to_string(), from.to_string(), to.to_string());
        self.q(move |c| {
            let tx = c.transaction()?;
            let like = crate::store::like_prefix_pattern(&from);
            let mut st = tx.prepare(
                "SELECT path FROM project_files WHERE project_id=? AND (path=? OR path LIKE ? ESCAPE '\\') ORDER BY path",
            )?;
            let sources: Vec<String> = st
                .query_map(params![&project, &from, &like], |r| r.get(0))?
                .collect::<rusqlite::Result<Vec<_>>>()?;
            drop(st);
            if sources.is_empty() {
                return Ok(0);
            }
            let mut st = tx.prepare("SELECT path FROM project_files WHERE project_id=?")?;
            let existing: std::collections::HashSet<String> = st
                .query_map([&project], |r| r.get::<_, String>(0))?
                .collect::<rusqlite::Result<_>>()?;
            drop(st);
            let moving: std::collections::HashSet<String> = sources.iter().cloned().collect();
            let mut moves = Vec::new();
            for src in &sources {
                let dst = if src == &from {
                    to.clone()
                } else {
                    format!("{}{}", to, &src[from.len()..])
                };
                if existing.contains(&dst) && !moving.contains(&dst) {
                    return Err(sqlite_conflict());
                }
                moves.push((src.clone(), dst));
            }
            for (src, dst) in &moves {
                tx.execute(
                    "UPDATE project_files SET path=? WHERE project_id=? AND path=?",
                    params![dst, &project, src],
                )?;
            }
            tx.commit()?;
            Ok(moves.len() as u64)
        })
        .await
        .map_err(dberr)
    }

    async fn file_refs_copy(&self, src_project: &str, dst_project: &str) -> DbResult<()> {
        let (src, dst) = (src_project.to_string(), dst_project.to_string());
        self.q(move |c| {
            let tx = c.transaction()?;
            let mut st = tx.prepare(
                "SELECT project_id,path,hash,size,modified,rev FROM project_files WHERE project_id=? ORDER BY path",
            )?;
            let rows = st
                .query_map([&src], map_project_file)?
                .collect::<rusqlite::Result<Vec<_>>>()?;
            drop(st);
            for f in rows {
                tx.execute(
                    "INSERT INTO project_files(project_id,path,hash,size,modified,rev) VALUES(?,?,?,?,?,?)",
                    params![&dst, f.path, &f.hash, f.size as i64, f.modified, f.rev],
                )?;
                cas_inc(&tx, &f.hash, f.size, f.modified)?;
            }
            tx.commit()
        })
        .await
        .map_err(dberr)
    }

    async fn file_refs_delete_project(&self, project: &str) -> DbResult<()> {
        let project = project.to_string();
        self.q(move |c| {
            let tx = c.transaction()?;
            let mut st = tx.prepare("SELECT hash FROM project_files WHERE project_id=?")?;
            let hashes = st
                .query_map([&project], |r| r.get::<_, String>(0))?
                .collect::<rusqlite::Result<Vec<_>>>()?;
            drop(st);
            tx.execute("DELETE FROM project_files WHERE project_id=?", [&project])?;
            let now = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map(|d| d.as_secs() as i64)
                .unwrap_or(0);
            for h in hashes {
                cas_dec(&tx, &h, now)?;
            }
            tx.execute("DELETE FROM cas_migrated WHERE project_id=?", [&project])?;
            tx.commit()
        })
        .await
        .map_err(dberr)
    }

    async fn project_file_bytes(&self, project: &str) -> DbResult<u64> {
        let project = project.to_string();
        self.q(move |c| {
            c.query_row(
                "SELECT COALESCE(SUM(size),0) FROM project_files WHERE project_id=?",
                [project],
                |r| r.get::<_, i64>(0),
            )
        })
        .await
        .map(|v| v as u64)
        .map_err(dberr)
    }

    async fn cas_object(&self, hash: &str) -> DbResult<Option<CasObject>> {
        let hash = hash.to_string();
        self.q(move |c| {
            c.query_row(
                "SELECT hash,size,refs,pins,state,created_at,updated_at FROM cas_objects WHERE hash=?",
                [hash],
                map_cas_object,
            )
            .optional()
        })
        .await
        .map_err(dberr)
    }

    async fn cas_pin_upload(&self, hash: &str, size: u64, ts: i64) -> DbResult<()> {
        let hash = hash.to_string();
        self.q(move |c| {
            let tx = c.transaction()?;
            let row = tx
                .query_row(
                    "SELECT size,state FROM cas_objects WHERE hash=?",
                    [&hash],
                    |r| Ok((r.get::<_, i64>(0)? as u64, r.get::<_, String>(1)?)),
                )
                .optional()?;
            match row {
                None => {
                    tx.execute(
                        "INSERT INTO cas_objects(hash,size,refs,pins,state,created_at,updated_at) VALUES(?,?,0,1,'missing',?,?)",
                        params![&hash, size as i64, ts, ts],
                    )?;
                }
                Some((sz, state)) if sz == size && state != "collecting" => {
                    tx.execute(
                        "UPDATE cas_objects SET pins=pins+1,updated_at=? WHERE hash=?",
                        params![ts, &hash],
                    )?;
                }
                _ => return Err(sqlite_conflict()),
            }
            tx.commit()
        })
        .await
        .map_err(dberr)
    }

    async fn cas_pin_existing(&self, hash: &str, size: u64, ts: i64) -> DbResult<bool> {
        let hash = hash.to_string();
        self.q(move |c| {
            let tx = c.transaction()?;
            let row = tx
                .query_row(
                    "SELECT size,state FROM cas_objects WHERE hash=?",
                    [&hash],
                    |r| Ok((r.get::<_, i64>(0)? as u64, r.get::<_, String>(1)?)),
                )
                .optional()?;
            let hit = match row {
                Some((sz, state)) if sz == size && state == "ready" => true,
                Some((_, state)) if state == "collecting" => return Err(sqlite_conflict()),
                _ => false,
            };
            if hit {
                tx.execute(
                    "UPDATE cas_objects SET pins=pins+1,updated_at=? WHERE hash=?",
                    params![ts, &hash],
                )?;
            }
            tx.commit()?;
            Ok(hit)
        })
        .await
        .map_err(dberr)
    }

    async fn cas_unpin(&self, hash: &str, ready: bool, ts: i64) -> DbResult<()> {
        let hash = hash.to_string();
        self.q(move |c| {
            if ready {
                c.execute(
                    "UPDATE cas_objects SET pins=MAX(pins-1,0),state='ready',updated_at=? WHERE hash=?",
                    params![ts, hash],
                )
            } else {
                c.execute(
                    "UPDATE cas_objects SET pins=MAX(pins-1,0),updated_at=? WHERE hash=?",
                    params![ts, hash],
                )
            }
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn cas_collect_candidates(&self, before: i64, limit: i64) -> DbResult<Vec<CasObject>> {
        self.q(move |c| {
            let mut st = c.prepare(
                "SELECT hash,size,refs,pins,state,created_at,updated_at FROM cas_objects WHERE refs=0 AND pins=0 AND state IN('ready','collecting') AND updated_at<? ORDER BY updated_at LIMIT ?",
            )?;
            let rows = st.query_map(params![before, limit], map_cas_object)?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn cas_mark_collecting(&self, hash: &str, ts: i64) -> DbResult<bool> {
        let hash = hash.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE cas_objects SET state='collecting',updated_at=? WHERE hash=? AND refs=0 AND pins=0 AND state='ready'",
                params![ts, hash],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn cas_finish_collecting(&self, hash: &str, ts: i64) -> DbResult<()> {
        let hash = hash.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE cas_objects SET state=CASE WHEN refs=0 AND pins=0 THEN 'missing' ELSE 'ready' END,updated_at=? WHERE hash=? AND state='collecting'",
                params![ts, hash],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn cas_reset_pins(&self, before: i64) -> DbResult<u64> {
        self.q(move |c| {
            c.execute(
                "UPDATE cas_objects SET pins=0,updated_at=? WHERE pins>0 AND updated_at<?",
                params![before, before],
            )
        })
        .await
        .map(|n| n as u64)
        .map_err(dberr)
    }

    async fn cas_proxy_get(&self, original_hash: &str) -> DbResult<Option<CasProxy>> {
        let hash = original_hash.to_string();
        self.q(move |c| {
            c.query_row(
                "SELECT original_hash,proxy_hash,size,created_at FROM cas_proxies WHERE original_hash=?",
                [hash],
                map_cas_proxy,
            )
            .optional()
        })
        .await
        .map_err(dberr)
    }

    async fn cas_proxy_put(
        &self,
        original_hash: &str,
        proxy_hash: &str,
        size: u64,
        ts: i64,
    ) -> DbResult<()> {
        let (original_hash, proxy_hash) = (original_hash.to_string(), proxy_hash.to_string());
        self.q(move |c| {
            c.execute(
                "INSERT INTO cas_proxies(original_hash,proxy_hash,size,created_at) VALUES(?,?,?,?) ON CONFLICT(original_hash) DO UPDATE SET proxy_hash=excluded.proxy_hash,size=excluded.size,created_at=excluded.created_at",
                params![original_hash, proxy_hash, size as i64, ts],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn cas_migration_done(&self, project: &str) -> DbResult<bool> {
        let project = project.to_string();
        self.q(move |c| {
            c.query_row(
                "SELECT 1 FROM cas_migrated WHERE project_id=?",
                [project],
                |_| Ok(()),
            )
            .optional()
            .map(|v| v.is_some())
        })
        .await
        .map_err(dberr)
    }

    async fn cas_migration_mark(&self, project: &str, ts: i64) -> DbResult<()> {
        let project = project.to_string();
        self.q(move |c| {
            c.execute(
                "INSERT INTO cas_migrated(project_id,done_at) VALUES(?,?) ON CONFLICT(project_id) DO UPDATE SET done_at=excluded.done_at",
                params![project, ts],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn progress_template_get(&self, user_id: &str) -> DbResult<Option<String>> {
        let user_id = user_id.to_string();
        self.q(move |c| {
            c.query_row(
                "SELECT body FROM progress_templates WHERE user_id=?",
                [&user_id],
                |r| r.get(0),
            )
            .optional()
        })
        .await
        .map_err(dberr)
    }

    async fn progress_template_set(&self, user_id: &str, body: &str, ts: i64) -> DbResult<()> {
        let (user_id, body) = (user_id.to_string(), body.to_string());
        self.q(move |c| {
            c.execute(
                "INSERT INTO progress_templates(user_id,body,updated_at) VALUES(?,?,?) ON CONFLICT(user_id) DO UPDATE SET body=excluded.body,updated_at=excluded.updated_at",
                params![user_id, body, ts],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn project_progress_get(&self, project_id: &str) -> DbResult<Option<String>> {
        let project_id = project_id.to_string();
        self.q(move |c| {
            c.query_row(
                "SELECT body FROM project_progress WHERE project_id=?",
                [&project_id],
                |r| r.get(0),
            )
            .optional()
        })
        .await
        .map_err(dberr)
    }

    async fn project_progress_set(&self, project_id: &str, body: &str, ts: i64) -> DbResult<()> {
        let (project_id, body) = (project_id.to_string(), body.to_string());
        self.q(move |c| {
            c.execute(
                "INSERT INTO project_progress(project_id,body,updated_at) VALUES(?,?,?) ON CONFLICT(project_id) DO UPDATE SET body=excluded.body,updated_at=excluded.updated_at",
                params![project_id, body, ts],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn comment_add(
        &self,
        id: &str,
        project: &str,
        user: &str,
        body: &str,
        parent: &str,
        ts: i64,
    ) -> DbResult<()> {
        let (id, project, user, body, parent) = (
            id.to_string(),
            project.to_string(),
            user.to_string(),
            body.to_string(),
            parent.to_string(),
        );
        self.q(move |c| {
            c.execute(
                "INSERT INTO project_comments(id,project_id,user_id,body,parent_id,created_at) VALUES(?,?,?,?,?,?)",
                params![id, project, user, body, parent, ts],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn comments_for(&self, project: &str) -> DbResult<Vec<CommentView>> {
        let project = project.to_string();
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT c.id,c.project_id,c.user_id,u.username,u.display_name,c.body,c.created_at,c.edited_at,u.avatar,c.parent_id FROM project_comments c JOIN users u ON u.id=c.user_id WHERE c.project_id=? ORDER BY c.created_at"
                )?;
                let rows = st.query_map(params![project], map_comment)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn comment_by_id(&self, id: &str) -> DbResult<CommentView> {
        let id = id.to_string();
        self.q(move |c| {
                c.query_row(
                    "SELECT c.id,c.project_id,c.user_id,u.username,u.display_name,c.body,c.created_at,c.edited_at,u.avatar,c.parent_id FROM project_comments c JOIN users u ON u.id=c.user_id WHERE c.id=?",
                    params![id],
                    map_comment,
                )
            })
            .await
            .map_err(dberr)
    }

    async fn comment_edit(&self, id: &str, body: &str, ts: i64) -> DbResult<bool> {
        let (id, body) = (id.to_string(), body.to_string());
        self.q(move |c| {
            c.execute(
                "UPDATE project_comments SET body=?,edited_at=? WHERE id=?",
                params![body, ts, id],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn comment_delete(&self, id: &str) -> DbResult<bool> {
        let id = id.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE project_comments SET parent_id=(SELECT parent_id FROM project_comments WHERE id=?) WHERE parent_id=?",
                params![id, id],
            )?;
            c.execute("DELETE FROM project_comments WHERE id=?", params![id])
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn comments_delete_project(&self, project: &str) -> DbResult<()> {
        let project = project.to_string();
        self.q(move |c| {
            c.execute(
                "DELETE FROM project_comments WHERE project_id=?",
                params![project],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn delete_project(&self, id: &str) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            let tx = c.transaction()?;
            let mut st = tx.prepare("SELECT hash FROM project_files WHERE project_id=?")?;
            let hashes = st
                .query_map([&id], |r| r.get::<_, String>(0))?
                .collect::<rusqlite::Result<Vec<_>>>()?;
            drop(st);
            tx.execute("DELETE FROM project_files WHERE project_id=?", [&id])?;
            let now = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map(|d| d.as_secs() as i64)
                .unwrap_or(0);
            for hash in hashes {
                cas_dec(&tx, &hash, now)?;
            }
            tx.execute("DELETE FROM cas_migrated WHERE project_id=?", [&id])?;
            tx.execute("DELETE FROM projects WHERE id=?", [&id])?;
            tx.execute("DELETE FROM locks WHERE project_id=?", [&id])?;
            tx.execute("DELETE FROM render_jobs WHERE project_id=?", [&id])?;
            tx.execute("DELETE FROM project_progress WHERE project_id=?", [&id])?;
            tx.commit()
        })
        .await
        .map_err(dberr)
    }

    async fn create_folder(&self, f: &Folder) -> DbResult<()> {
        let f = f.clone();
        self.q(move |c| {
            c.execute(
                "INSERT INTO folders(id,owner_id,name,created_at,parent_id,pos) VALUES(?,?,?,?,?,COALESCE((SELECT MAX(pos) FROM folders WHERE owner_id=?), -1) + 1)",
                params![f.id, f.owner_id, f.name, f.created_at, f.parent_id, f.owner_id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn folder_by_id(&self, id: &str) -> DbResult<Folder> {
        let id = id.to_string();
        self.q(move |c| {
            c.query_row(
                "SELECT id,owner_id,name,created_at,parent_id FROM folders WHERE id=?",
                [id],
                map_folder,
            )
        })
        .await
        .map_err(dberr)
    }

    async fn folders_by_owner(&self, owner_id: &str) -> DbResult<Vec<Folder>> {
        let oid = owner_id.to_string();
        self.q(move |c| {
            let mut st = c.prepare(
                "SELECT id,owner_id,name,created_at,parent_id FROM folders WHERE owner_id=? ORDER BY pos, name COLLATE NOCASE",
            )?;
            let rows = st.query_map([oid], map_folder)?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn rename_folder(&self, id: &str, name: &str) -> DbResult<()> {
        let (id, name) = (id.to_string(), name.to_string());
        self.q(move |c| c.execute("UPDATE folders SET name=? WHERE id=?", params![name, id]))
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn move_folder(&self, id: &str, parent_id: &str) -> DbResult<()> {
        let (id, parent_id) = (id.to_string(), parent_id.to_string());
        self.q(move |c| {
            let owner: String = c.query_row(
                "SELECT owner_id FROM folders WHERE id=?",
                [&id],
                |r| r.get(0),
            )?;
            c.execute(
                "UPDATE folders SET parent_id=?, pos=COALESCE((SELECT MAX(pos) FROM folders WHERE owner_id=?), -1) + 1 WHERE id=?",
                params![parent_id, owner, id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn delete_folder(&self, id: &str) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            let tx = c.transaction()?;
            let parent: String = tx
                .query_row("SELECT parent_id FROM folders WHERE id=?", [&id], |r| {
                    r.get(0)
                })
                .optional()?
                .unwrap_or_default();
            tx.execute("DELETE FROM folders WHERE id=?", [&id])?;
            tx.execute(
                "UPDATE projects SET folder_id=? WHERE folder_id=?",
                params![parent, id],
            )?;
            tx.execute(
                "UPDATE folders SET parent_id=? WHERE parent_id=?",
                params![parent, id],
            )?;
            tx.commit()
        })
        .await
        .map_err(dberr)
    }

    async fn reorder_folders(&self, owner_id: &str, ids: &[String]) -> DbResult<()> {
        let owner = owner_id.to_string();
        let ids = ids.to_vec();
        self.q(move |c| {
            let tx = c.transaction()?;
            tx.execute(
                "UPDATE folders SET pos = pos + ? WHERE owner_id = ?",
                params![ids.len() as i64 + 1, &owner],
            )?;
            let mut pos = 0i64;
            for id in &ids {
                let n = tx.execute(
                    "UPDATE folders SET pos = ? WHERE id = ? AND owner_id = ?",
                    params![pos, id, &owner],
                )?;
                if n == 1 {
                    pos += 1;
                }
            }
            tx.commit()
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn lock_get(&self, project_id: &str, kind: &str) -> DbResult<LockInfo> {
        let (p, k) = (project_id.to_string(), kind.to_string());
        self.q(move |c| {
            c.query_row(
                "SELECT holder,label,expires_at FROM locks WHERE project_id=? AND kind=?",
                params![p, k],
                |r| {
                    Ok(LockInfo {
                        holder: r.get(0)?,
                        label: r.get(1)?,
                        expires_at: r.get(2)?,
                    })
                },
            )
        })
        .await
        .map_err(dberr)
    }

    async fn lock_acquire(
        &self,
        project_id: &str,
        kind: &str,
        holder: &str,
        label: &str,
        expires: i64,
        now: i64,
        force: bool,
    ) -> DbResult<LockOutcome> {
        let (p, k, h, l) = (
            project_id.to_string(),
            kind.to_string(),
            holder.to_string(),
            label.to_string(),
        );
        self.q(move |c| {
                let cur = c
                    .query_row(
                        "SELECT holder,label,expires_at FROM locks WHERE project_id=? AND kind=?",
                        params![p, k],
                        |r| {
                            Ok((
                                r.get::<_, String>(0)?,
                                r.get::<_, String>(1)?,
                                r.get::<_, i64>(2)?,
                            ))
                        },
                    )
                    .optional()?;
                if let Some((ch, cl, ce)) = &cur {
                    if ch != &h && *ce > now && !force {
                        return Ok(LockOutcome::Held(LockInfo {
                            holder: ch.clone(),
                            label: cl.clone(),
                            expires_at: *ce,
                        }));
                    }
                }
                c.execute(
                    "INSERT INTO locks(project_id,kind,holder,label,expires_at) VALUES(?,?,?,?,?)
                     ON CONFLICT(project_id,kind) DO UPDATE SET holder=excluded.holder,label=excluded.label,expires_at=excluded.expires_at",
                    params![p, k, h, l, expires],
                )?;
                Ok(LockOutcome::Acquired(LockInfo {
                    holder: h,
                    label: l,
                    expires_at: expires,
                }))
            })
            .await
            .map_err(dberr)
    }

    async fn lock_heartbeat(
        &self,
        project_id: &str,
        kind: &str,
        holder: &str,
        expires: i64,
    ) -> DbResult<bool> {
        let (p, k, h) = (project_id.to_string(), kind.to_string(), holder.to_string());
        self.q(move |c| {
            c.execute(
                "UPDATE locks SET expires_at=? WHERE project_id=? AND kind=? AND holder=?",
                params![expires, p, k, h],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn lock_release(&self, project_id: &str, kind: &str, holder: &str) -> DbResult<()> {
        let (p, k, h) = (project_id.to_string(), kind.to_string(), holder.to_string());
        self.q(move |c| {
            c.execute(
                "DELETE FROM locks WHERE project_id=? AND kind=? AND holder=?",
                params![p, k, h],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn clean_locks(&self, now: i64) -> DbResult<()> {
        self.q(move |c| c.execute("DELETE FROM locks WHERE expires_at<?", [now]))
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn job_create(&self, j: &RenderJob) -> DbResult<()> {
        let j = j.clone();
        self.q(move |c| {
                c.execute(
                    "INSERT INTO render_jobs(id,project_id,user_id,status,mode,spec,output_name,progress,error,worker,attempts,lease_until,created_at,finished_at)
                     SELECT ?,?,?,?,?,?,?,0,'','',0,0,?,0
                     WHERE NOT EXISTS(
                       SELECT 1 FROM render_jobs
                       WHERE project_id=? AND status IN('queued','running'))",
                    params![
                        j.id, j.project_id, j.user_id, j.status, j.mode, j.spec,
                        j.output_name, j.created_at, j.project_id
                    ],
                )
            })
            .await
            .map_err(dberr)
            .and_then(|rows| {
                if rows == 0 {
                    Err(DbError::Conflict)
                } else {
                    Ok(())
                }
            })
    }

    async fn job_by_id(&self, id: &str) -> DbResult<RenderJob> {
        let id = id.to_string();
        self.q(move |c| {
            c.query_row(
                &format!("SELECT {JOB_COLS} FROM render_jobs WHERE id=?"),
                [id],
                map_job,
            )
        })
        .await
        .map_err(dberr)
    }

    async fn jobs_by_project(
        &self,
        project_id: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<RenderJob>> {
        let pid = project_id.to_string();
        self.q(move |c| {
                let mut st = c.prepare(&format!(
                    "SELECT {JOB_COLS} FROM render_jobs WHERE project_id=? ORDER BY created_at DESC LIMIT ? OFFSET ?"
                ))?;
                let rows = st.query_map(params![pid, limit, offset], map_job)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn jobs_by_user(
        &self,
        user_id: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<RenderJob>> {
        let uid = user_id.to_string();
        self.q(move |c| {
                let mut st = c.prepare(&format!(
                    "SELECT {JOB_COLS} FROM render_jobs WHERE user_id=? ORDER BY created_at DESC LIMIT ? OFFSET ?"
                ))?;
                let rows = st.query_map(params![uid, limit, offset], map_job)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn job_delete(&self, id: &str) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| c.execute("DELETE FROM render_jobs WHERE id=?", [id]))
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn job_running(&self) -> DbResult<bool> {
        self.q(|c| {
            c.query_row(
                "SELECT EXISTS(SELECT 1 FROM render_jobs WHERE status='running')",
                [],
                |r| r.get::<_, i64>(0),
            )
        })
        .await
        .map(|v| v != 0)
        .map_err(dberr)
    }

    async fn job_next_queued(&self) -> DbResult<Option<RenderJob>> {
        self.q(|c| {
                c.query_row(
                    &format!("SELECT {JOB_COLS} FROM render_jobs WHERE status='queued' ORDER BY created_at LIMIT 1"),
                    [],
                    map_job,
                )
                .optional()
            })
            .await
            .map_err(dberr)
    }

    async fn job_claim(&self, id: &str, worker: &str, lease_until: i64) -> DbResult<bool> {
        let (id, w) = (id.to_string(), worker.to_string());
        self.q(move |c| {
                c.execute(
                    "UPDATE render_jobs SET status='running', worker=?, lease_until=?, attempts=attempts+1 WHERE id=? AND status='queued'",
                    params![w, lease_until, id],
                )
            })
            .await
            .map(|n| n > 0)
            .map_err(dberr)
    }

    async fn job_progress(
        &self,
        id: &str,
        worker: &str,
        progress: f64,
        lease_until: i64,
        status_text: &str,
    ) -> DbResult<bool> {
        let (id, w, st) = (id.to_string(), worker.to_string(), status_text.to_string());
        self.q(move |c| {
                c.execute(
                    "UPDATE render_jobs SET progress=?, lease_until=?, status_text=? WHERE id=? AND worker=? AND status='running'",
                    params![progress, lease_until, st, id, w],
                )
            })
            .await
            .map(|n| n > 0)
            .map_err(dberr)
    }

    async fn job_finish(
        &self,
        id: &str,
        worker: &str,
        status: &str,
        error: &str,
        finished_at: i64,
        output_path: &str,
        output_id: &str,
    ) -> DbResult<()> {
        let (id, w, st, e, op, oi) = (
            id.to_string(),
            worker.to_string(),
            status.to_string(),
            error.to_string(),
            output_path.to_string(),
            output_id.to_string(),
        );
        self.q(move |c| {
                c.execute(
                    "UPDATE render_jobs SET status=?, error=?, finished_at=?, output_path=?, output_id=?, progress=CASE WHEN ?='done' THEN 1 ELSE progress END WHERE id=? AND worker=? AND status IN ('queued','running')",
                    params![st, e, finished_at, op, oi, st, id, w],
                )
            })
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn job_requeue_stale(&self, now: i64) -> DbResult<u64> {
        self.q(move |c| {
                c.execute(
                    // lease_until=0 means the owner never checked in (e.g. a client
                    // render still checking out and starting FilmCraft), not stale.
                    "UPDATE render_jobs SET status='queued', worker='' WHERE status='running' AND lease_until>0 AND lease_until<? AND attempts<3",
                    [now],
                )
            })
            .await
            .map(|n| n as u64)
            .map_err(dberr)
    }

    async fn job_fail_stale(&self, now: i64) -> DbResult<u64> {
        self.q(move |c| {
                c.execute(
                    "UPDATE render_jobs SET status='failed', error='worker lost', finished_at=? WHERE status='running' AND lease_until>0 AND lease_until<? AND attempts>=3",
                    params![now, now],
                )
            })
            .await
            .map(|n| n as u64)
            .map_err(dberr)
    }

    async fn provider_account_by_id(&self, id: &str) -> DbResult<ProviderAccount> {
        let id = id.to_string();
        self.q(move |c| {
            c.query_row(
                &format!("SELECT {PROVIDER_ACCOUNT_COLS} FROM provider_accounts WHERE id=?"),
                [id],
                map_provider_account,
            )
        })
        .await
        .map_err(dberr)
    }

    async fn provider_accounts_for(
        &self,
        user_id: &str,
        provider: &str,
    ) -> DbResult<Vec<ProviderAccount>> {
        let (uid, provider) = (user_id.to_string(), provider.to_string());
        self.q(move |c| {
            let mut st = c.prepare(&format!(
                "SELECT {PROVIDER_ACCOUNT_COLS} FROM provider_accounts WHERE user_id=? AND provider=? ORDER BY connected_at,id"
            ))?;
            let rows = st.query_map(params![uid, provider], map_provider_account)?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn provider_account_put(&self, account: &ProviderAccount) -> DbResult<()> {
        let account = account.clone();
        self.q(move |c| {
            c.execute(
                "INSERT INTO provider_accounts(id,user_id,provider,access_token_enc,refresh_token_enc,expires_at,scope,external_id,external_title,avatar_url,connected_at,updated_at)
                 VALUES(?,?,?,?,?,?,?,?,?,?,?,?)
                 ON CONFLICT(id) DO UPDATE SET access_token_enc=excluded.access_token_enc,refresh_token_enc=excluded.refresh_token_enc,
                   expires_at=excluded.expires_at,scope=excluded.scope,external_id=excluded.external_id,external_title=excluded.external_title,avatar_url=excluded.avatar_url,updated_at=excluded.updated_at",
                params![
                    account.id,
                    account.user_id,
                    account.provider,
                    account.access_token_enc,
                    account.refresh_token_enc,
                    account.expires_at,
                    account.scope,
                    account.external_id,
                    account.external_title,
                    account.avatar_url,
                    account.connected_at,
                    account.updated_at
                ],
            )
            .map(|_| ())
        })
        .await
        .map_err(dberr)
    }

    async fn provider_account_delete(&self, id: &str) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| c.execute("DELETE FROM provider_accounts WHERE id=?", [id]))
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn youtube_upload_create(&self, upload: &YouTubeUpload) -> DbResult<()> {
        let u = upload.clone();
        self.q(move |c| {
            c.execute(
                "INSERT INTO youtube_uploads(id,user_id,project_id,render_id,account_id,source_path,title,description,privacy,status,progress,error,upload_url_enc,video_id,attempts,created_at,updated_at,finished_at,show_on_wfm,thumbnail_mime,thumbnail_size,thumbnail_hash,parent_id)
                 VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                params![
                    u.id,
                    u.user_id,
                    u.project_id,
                    u.render_id,
                    u.account_id,
                    u.source_path,
                    u.title,
                    u.description,
                    u.privacy,
                    u.status,
                    u.progress,
                    u.error,
                    u.upload_url_enc,
                    u.video_id,
                    u.attempts,
                    u.created_at,
                    u.updated_at,
                    u.finished_at,
                    u.show_on_wfm as i64,
                    u.thumbnail_mime,
                    u.thumbnail_size,
                    u.thumbnail_hash,
                    u.parent_id
                ],
            )
            .map(|_| ())
        })
        .await
        .map_err(dberr)
    }

    async fn youtube_upload_by_id(&self, id: &str) -> DbResult<YouTubeUpload> {
        let id = id.to_string();
        self.q(move |c| {
            c.query_row(
                &format!("SELECT {YOUTUBE_UPLOAD_COLS} FROM youtube_uploads WHERE id=?"),
                [id],
                map_youtube_upload,
            )
        })
        .await
        .map_err(dberr)
    }

    async fn youtube_upload_by_video(
        &self,
        account_id: &str,
        video_id: &str,
    ) -> DbResult<YouTubeUpload> {
        let (account_id, video_id) = (account_id.to_string(), video_id.to_string());
        self.q(move |c| {
            c.query_row(
                &format!(
                    "SELECT {YOUTUBE_UPLOAD_COLS} FROM youtube_uploads WHERE account_id=? AND video_id=?"
                ),
                params![account_id, video_id],
                map_youtube_upload,
            )
        })
        .await
        .map_err(dberr)
    }

    async fn youtube_uploads_by_user(
        &self,
        user_id: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<YouTubeUpload>> {
        let uid = user_id.to_string();
        self.q(move |c| {
            let mut st = c.prepare(&format!(
                "SELECT {YOUTUBE_UPLOAD_COLS} FROM youtube_uploads WHERE user_id=? ORDER BY created_at DESC LIMIT ? OFFSET ?"
            ))?;
            let rows = st.query_map(params![uid, limit, offset], map_youtube_upload)?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn youtube_uploads_active(&self) -> DbResult<Vec<YouTubeUpload>> {
        self.q(|c| {
            let mut st = c.prepare(&format!(
                "SELECT {YOUTUBE_UPLOAD_COLS} FROM youtube_uploads WHERE status IN ('queued','uploading','processing') ORDER BY created_at"
            ))?;
            let rows = st.query_map([], map_youtube_upload)?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn youtube_videos_public(
        &self,
        search: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<VideoView>> {
        let needle = crate::store::like_contains_pattern(&search.to_lowercase());
        self.q(move |c| {
            let mut st = c.prepare(&format!(
                "SELECT {YOUTUBE_UPLOAD_COLS_PREFIXED},u.username,u.display_name,u.avatar,COALESCE(p.display_name,'')
                 FROM youtube_uploads y
                 JOIN users u ON u.id=y.user_id
                 LEFT JOIN projects p ON p.id=y.project_id
                 WHERE y.show_on_wfm<>0 AND y.status='published' AND y.video_id<>'' AND y.privacy<>'private'
                   AND (lower(y.title) LIKE ? ESCAPE '!' OR lower(y.description) LIKE ? ESCAPE '!'
                     OR lower(u.username) LIKE ? ESCAPE '!' OR lower(u.display_name) LIKE ? ESCAPE '!'
                     OR lower(p.display_name) LIKE ? ESCAPE '!')
                 ORDER BY y.finished_at DESC,y.created_at DESC LIMIT ? OFFSET ?"
            ))?;
            let rows = st.query_map(
                params![
                    needle.clone(),
                    needle.clone(),
                    needle.clone(),
                    needle.clone(),
                    needle,
                    limit,
                    offset
                ],
                map_video_view,
            )?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn youtube_upload_save(&self, upload: &YouTubeUpload) -> DbResult<()> {
        let u = upload.clone();
        self.q(move |c| {
            c.execute(
                "UPDATE youtube_uploads SET account_id=?,title=?,description=?,privacy=?,status=?,progress=?,error=?,upload_url_enc=?,video_id=?,attempts=?,updated_at=?,finished_at=?,show_on_wfm=?,thumbnail_mime=?,thumbnail_size=?,thumbnail_hash=? WHERE id=?",
                params![
                    u.account_id,
                    u.title,
                    u.description,
                    u.privacy,
                    u.status,
                    u.progress,
                    u.error,
                    u.upload_url_enc,
                    u.video_id,
                    u.attempts,
                    u.updated_at,
                    u.finished_at,
                    u.show_on_wfm as i64,
                    u.thumbnail_mime,
                    u.thumbnail_size,
                    u.thumbnail_hash,
                    u.id
                ],
            )
            .map(|_| ())
        })
        .await
        .map_err(dberr)
    }

    async fn youtube_upload_progress(&self, id: &str, progress: f64, ts: i64) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE youtube_uploads SET progress=?,updated_at=? WHERE id=? AND status='uploading'",
                params![progress, ts, id],
            )
            .map(|_| ())
        })
        .await
        .map_err(dberr)
    }

    async fn node_create(&self, n: &RenderNode, token_hash: &str) -> DbResult<()> {
        let (n, th) = (n.clone(), token_hash.to_string());
        self.q(move |c| {
            c.execute(
                "INSERT INTO render_nodes(id,name,token_hash,disabled,created_at,last_seen)
                     SELECT ?,?,?,0,?,0 WHERE NOT EXISTS(
                       SELECT 1 FROM render_nodes WHERE name=? COLLATE NOCASE)",
                params![n.id, n.name, th, n.created_at, n.name],
            )
        })
        .await
        .map_err(dberr)
        .and_then(|rows| {
            if rows == 0 {
                Err(DbError::Conflict)
            } else {
                Ok(())
            }
        })
    }

    async fn node_by_token(&self, token_hash: &str) -> DbResult<RenderNode> {
        let th = token_hash.to_string();
        self.q(move |c| {
                c.query_row(
                    "SELECT id,name,disabled,created_at,last_seen,internal,disabled_at,formats,formats_error,formats_at FROM render_nodes WHERE token_hash=? AND disabled=0 AND internal=0",
                    [th],
                    map_node,
                )
            })
            .await
            .map_err(dberr)
    }

    async fn node_by_id(&self, id: &str) -> DbResult<RenderNode> {
        let id = id.to_string();
        self.q(move |c| {
                c.query_row(
                    "SELECT id,name,disabled,created_at,last_seen,internal,disabled_at,formats,formats_error,formats_at FROM render_nodes WHERE id=?",
                    [id],
                    map_node,
                )
            })
            .await
            .map_err(dberr)
    }

    async fn node_list(&self) -> DbResult<Vec<RenderNode>> {
        self.q(|c| {
                let mut st = c.prepare(
                    "SELECT id,name,disabled,created_at,last_seen,internal,disabled_at,formats,formats_error,formats_at FROM render_nodes ORDER BY created_at",
                )?;
                let rows = st.query_map([], map_node)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn node_touch(&self, id: &str, ts: i64) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE render_nodes SET last_seen=?, offline_notified=0 WHERE id=?",
                params![ts, id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn node_set_formats(
        &self,
        id: &str,
        formats: &str,
        error: &str,
        ts: i64,
    ) -> DbResult<()> {
        let (id, formats, error) = (id.to_string(), formats.to_string(), error.to_string());
        self.q(move |c| {
            c.execute(
                "UPDATE render_nodes SET formats=?, formats_error=?, formats_at=? WHERE id=?",
                params![formats, error, ts, id],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn node_set_disabled(&self, id: &str, disabled: bool) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE render_nodes SET disabled=?, disabled_at=CASE WHEN ?=1 THEN strftime('%s','now') ELSE 0 END WHERE id=?",
                params![disabled as i64, disabled as i64, id],
            )
        })
        .await
        .map_err(dberr)
        .and_then(|rows| {
            if rows == 0 {
                Err(DbError::NotFound)
            } else {
                Ok(())
            }
        })
    }

    async fn node_delete(&self, id: &str) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| c.execute("DELETE FROM render_nodes WHERE id=? AND internal=0", [id]))
            .await
            .map_err(dberr)
            .and_then(|rows| {
                if rows == 0 {
                    Err(DbError::NotFound)
                } else {
                    Ok(())
                }
            })
    }

    async fn audit(
        &self,
        scope: &str,
        actor_id: &str,
        actor_name: &str,
        action: &str,
        target: &str,
        detail: &str,
        lineage: &str,
        ts: i64,
    ) -> DbResult<()> {
        let v: Vec<String> = [scope, actor_id, actor_name, action, target, detail, lineage]
            .iter()
            .map(|s| s.to_string())
            .collect();
        self.q(move |c| {
                c.execute(
                    "INSERT INTO audit(ts,scope,actor_id,actor_name,action,target,detail,lineage) VALUES(?,?,?,?,?,?,?,?)",
                    params![ts, v[0], v[1], v[2], v[3], v[4], v[5], v[6]],
                )
            })
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn audit_list(
        &self,
        scope: &str,
        subtree_user_id: Option<&str>,
        f: &AuditFilter,
    ) -> DbResult<Vec<AuditEntry>> {
        let scope = scope.to_string();
        let uid = subtree_user_id.map(|u| u.to_string());
        let f = AuditFilter {
            action: f.action.clone(),
            actor: f.actor.clone(),
            from: f.from,
            to: f.to,
            limit: f.limit,
            offset: f.offset,
        };
        self.q(move |c| {
                let mut sql =
                    "SELECT id,ts,scope,actor_id,actor_name,action,target,detail FROM audit WHERE scope=?"
                        .to_string();
                let mut v: Vec<rusqlite::types::Value> = vec![scope.into()];
                if let Some(u) = &uid {
                    sql.push_str(" AND (lineage LIKE ? OR actor_id=?)");
                    v.push(format!("%/{u}/%").into());
                    v.push(u.clone().into());
                }
                if !f.action.is_empty() {
                    sql.push_str(" AND action=?");
                    v.push(f.action.clone().into());
                }
                if !f.actor.is_empty() {
                    sql.push_str(" AND actor_name LIKE ?");
                    v.push(format!("%{}%", f.actor).into());
                }
                if f.from > 0 {
                    sql.push_str(" AND ts>=?");
                    v.push(f.from.into());
                }
                if f.to > 0 {
                    sql.push_str(" AND ts<=?");
                    v.push(f.to.into());
                }
                sql.push_str(" ORDER BY id DESC LIMIT ? OFFSET ?");
                v.push(f.limit.into());
                v.push(f.offset.into());
                let mut st = c.prepare(&sql)?;
                let rows = st.query_map(rusqlite::params_from_iter(v), map_audit)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn audit_purge(&self, before: i64) -> DbResult<()> {
        self.q(move |c| {
            c.execute("DELETE FROM audit WHERE ts<?", params![before])
                .map(|_| ())
        })
        .await
        .map_err(dberr)
    }

    async fn audit_wipe(&self, scope: &str) -> DbResult<()> {
        let scope = scope.to_string();
        self.q(move |c| {
            c.execute("DELETE FROM audit WHERE scope=?", params![scope])
                .map(|_| ())
        })
        .await
        .map_err(dberr)
    }

    async fn db_size(&self) -> DbResult<Option<u64>> {
        self.q(|c| {
            let pages: i64 = c.query_row("PRAGMA page_count", [], |r| r.get(0))?;
            let page: i64 = c.query_row("PRAGMA page_size", [], |r| r.get(0))?;
            Ok(Some((pages * page) as u64))
        })
        .await
        .map_err(dberr)
    }

    async fn invite_create(&self, i: &InviteCode) -> DbResult<()> {
        let v: Vec<String> = [
            &i.id,
            &i.code_hash,
            &i.created_by,
            &i.role,
            &i.preset_username,
            &i.preset_name,
            &i.used_by,
        ]
        .iter()
        .map(|s| s.to_string())
        .collect();
        let (used_at, expires_at, revoked, created_at) =
            (i.used_at, i.expires_at, i.revoked, i.created_at);
        self.q(move |c| {
                c.execute(
                    "INSERT INTO invite_codes(id,code_hash,created_by,role,preset_username,preset_name,used_by,used_at,expires_at,revoked,created_at) VALUES(?,?,?,?,?,?,?,?,?,?,?)",
                    params![v[0], v[1], v[2], v[3], v[4], v[5], v[6], used_at, expires_at, revoked as i64, created_at],
                )
            })
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn invite_by_hash(&self, hash: &str) -> DbResult<InviteCode> {
        let hash = hash.to_string();
        self.q(move |c| {
                c.query_row(
                    "SELECT id,code_hash,created_by,role,preset_username,preset_name,used_by,used_at,expires_at,revoked,created_at FROM invite_codes WHERE code_hash=?",
                    params![hash],
                    map_invite,
                )
            })
            .await
            .map_err(dberr)
    }

    async fn invites_by_creator(&self, uid: &str) -> DbResult<Vec<InviteCode>> {
        let uid = uid.to_string();
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT id,code_hash,created_by,role,preset_username,preset_name,used_by,used_at,expires_at,revoked,created_at FROM invite_codes WHERE created_by=? AND revoked=0 ORDER BY created_at DESC",
                )?;
                let rows = st.query_map(params![uid], map_invite)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn invite_use(&self, hash: &str, uid: &str, ts: i64) -> DbResult<bool> {
        let hash = hash.to_string();
        let uid = uid.to_string();
        self.q(move |c| {
                c.execute(
                    "UPDATE invite_codes SET used_by=?, used_at=? WHERE code_hash=? AND used_by='' AND revoked=0 AND expires_at>?",
                    params![uid, ts, hash, ts],
                )
            })
            .await
            .map(|n| n > 0)
            .map_err(dberr)
    }

    async fn invite_unuse(&self, hash: &str) -> DbResult<()> {
        let hash = hash.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE invite_codes SET used_by='', used_at=0 WHERE code_hash=?",
                params![hash],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn invite_revoke(&self, id: &str, creator: &str) -> DbResult<bool> {
        let id = id.to_string();
        let creator = creator.to_string();
        self.q(move |c| {
            c.execute(
                "DELETE FROM invite_codes WHERE id=? AND created_by=? AND used_by=''",
                params![id, creator],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn setting_get(&self, k: &str) -> DbResult<Option<String>> {
        let k = k.to_string();
        self.q(move |c| {
            c.query_row("SELECT v FROM wfm_settings WHERE k=?", [&k], |r| r.get(0))
                .optional()
        })
        .await
        .map_err(dberr)
    }

    async fn setting_set(&self, k: &str, v: &str) -> DbResult<()> {
        let k = k.to_string();
        let v = v.to_string();
        self.q(move |c| {
            c.execute(
                "INSERT INTO wfm_settings(k,v) VALUES(?,?) ON CONFLICT(k) DO UPDATE SET v=excluded.v",
                [&k, &v],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn share_by(&self, project: &str, invitee: &str) -> DbResult<ProjectShare> {
        let project = project.to_string();
        let invitee = invitee.to_string();
        self.q(move |c| {
                c.query_row(
                    "SELECT id,project_id,inviter_id,invitee_id,level,status,created_at,responded_at FROM project_shares WHERE project_id=? AND invitee_id=?",
                    params![project, invitee],
                    map_share,
                )
            })
            .await
            .map_err(dberr)
    }

    async fn share_upsert(&self, sh: &ProjectShare) -> DbResult<()> {
        let v: Vec<String> = [
            &sh.id,
            &sh.project_id,
            &sh.inviter_id,
            &sh.invitee_id,
            &sh.level,
            &sh.status,
        ]
        .iter()
        .map(|s| s.to_string())
        .collect();
        let (created_at, responded_at) = (sh.created_at, sh.responded_at);
        self.q(move |c| {
                c.execute(
                    "INSERT INTO project_shares(id,project_id,inviter_id,invitee_id,level,status,created_at,responded_at) VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(project_id,invitee_id) DO UPDATE SET inviter_id=excluded.inviter_id,level=excluded.level,status=excluded.status,created_at=excluded.created_at,responded_at=excluded.responded_at",
                    params![v[0], v[1], v[2], v[3], v[4], v[5], created_at, responded_at],
                )
            })
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn shares_by_project(&self, project: &str) -> DbResult<Vec<ShareView>> {
        let project = project.to_string();
        self.q(move |c| {
                let mut st = c.prepare(&format!(
                    "SELECT {SHARE_VIEW_COLS} FROM project_shares s {SHARE_VIEW_JOINS} WHERE s.project_id=? ORDER BY s.created_at DESC"
                ))?;
                let rows = st.query_map(params![project], map_share_view)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn shares_for_user(&self, invitee: &str) -> DbResult<Vec<ShareView>> {
        let invitee = invitee.to_string();
        self.q(move |c| {
                let mut st = c.prepare(&format!(
                    "SELECT {SHARE_VIEW_COLS} FROM project_shares s {SHARE_VIEW_JOINS} WHERE s.invitee_id=? AND s.status!='declined' ORDER BY s.created_at DESC"
                ))?;
                let rows = st.query_map(params![invitee], map_share_view)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn share_respond(
        &self,
        id: &str,
        invitee: &str,
        status: &str,
        ts: i64,
    ) -> DbResult<bool> {
        let id = id.to_string();
        let invitee = invitee.to_string();
        let status = status.to_string();
        self.q(move |c| {
                c.execute(
                    "UPDATE project_shares SET status=?, responded_at=? WHERE id=? AND invitee_id=? AND status='pending'",
                    params![status, ts, id, invitee],
                )
            })
            .await
            .map(|n| n > 0)
            .map_err(dberr)
    }

    async fn share_set_level(&self, id: &str, project: &str, level: &str) -> DbResult<bool> {
        let id = id.to_string();
        let project = project.to_string();
        let level = level.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE project_shares SET level=? WHERE id=? AND project_id=?",
                params![level, id, project],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn share_delete(&self, id: &str, project: &str) -> DbResult<bool> {
        let id = id.to_string();
        let project = project.to_string();
        self.q(move |c| {
            c.execute(
                "DELETE FROM project_shares WHERE id=? AND project_id=?",
                params![id, project],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn shares_delete_project(&self, project: &str) -> DbResult<()> {
        let project = project.to_string();
        self.q(move |c| {
            c.execute(
                "DELETE FROM project_shares WHERE project_id=?",
                params![project],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn auto_shares_list(&self, owner: &str) -> DbResult<Vec<AutoShareView>> {
        let owner = owner.to_string();
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT a.id,a.invitee_id,u.username,u.display_name,o.username,o.display_name,a.level,a.status,a.created_at FROM auto_shares a JOIN users u ON u.id=a.invitee_id JOIN users o ON o.id=a.owner_id WHERE a.owner_id=? ORDER BY a.created_at DESC"
                )?;
                let rows = st.query_map(params![owner], map_auto_share_view)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn auto_shares_for_invitee(&self, invitee: &str) -> DbResult<Vec<AutoShareView>> {
        let invitee = invitee.to_string();
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT a.id,a.invitee_id,u.username,u.display_name,o.username,o.display_name,a.level,a.status,a.created_at FROM auto_shares a JOIN users u ON u.id=a.invitee_id JOIN users o ON o.id=a.owner_id WHERE a.invitee_id=? ORDER BY a.created_at DESC"
                )?;
                let rows = st.query_map(params![invitee], map_auto_share_view)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn auto_share_upsert(&self, owner: &str, invitee: &str, level: &str) -> DbResult<()> {
        let owner = owner.to_string();
        let invitee = invitee.to_string();
        let level = level.to_string();
        self.q(move |c| {
                c.execute(
                    "INSERT INTO auto_shares(id,owner_id,invitee_id,level,status,created_at) VALUES(?,?,?,?,'pending',?) ON CONFLICT(owner_id,invitee_id) DO UPDATE SET level=excluded.level,status='pending'",
                    params![crate::model::new_id(), owner, invitee, level, crate::auth::AppState::now()],
                )
            })
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn auto_share_by_id(&self, id: &str) -> DbResult<AutoShare> {
        let id = id.to_string();
        self.q(move |c| {
            c.query_row(
                "SELECT id,owner_id,invitee_id,level,status,created_at FROM auto_shares WHERE id=?",
                params![id],
                map_auto_share,
            )
        })
        .await
        .map_err(dberr)
    }

    async fn auto_share_respond(&self, id: &str, invitee: &str, status: &str) -> DbResult<bool> {
        let id = id.to_string();
        let invitee = invitee.to_string();
        let status = status.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE auto_shares SET status=? WHERE id=? AND invitee_id=? AND status='pending'",
                params![status, id, invitee],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn auto_share_delete_any(&self, id: &str, user: &str) -> DbResult<bool> {
        let id = id.to_string();
        let user = user.to_string();
        self.q(move |c| {
            c.execute(
                "DELETE FROM auto_shares WHERE id=? AND (owner_id=? OR invitee_id=?)",
                params![id, user, user],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn auto_shares_all(&self) -> DbResult<Vec<AutoShare>> {
        self.q(move |c| {
            let mut st = c.prepare(
                "SELECT id,owner_id,invitee_id,level,status,created_at FROM auto_shares",
            )?;
            let rows = st.query_map([], map_auto_share)?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn share_leave(&self, id: &str, invitee: &str) -> DbResult<bool> {
        let id = id.to_string();
        let invitee = invitee.to_string();
        self.q(move |c| {
            c.execute(
                "DELETE FROM project_shares WHERE id=? AND invitee_id=? AND status!='declined'",
                params![id, invitee],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn announcement_create(&self, a: &Announcement) -> DbResult<()> {
        let a = a.clone();
        self.q(move |c| {
            c.execute(
                "INSERT INTO announcements(id,author_id,title,body,comments_enabled,reactions_enabled,created_at,edited_at) VALUES(?,?,?,?,?,?,?,?)",
                params![
                    a.id,
                    a.author_id,
                    a.title,
                    a.body,
                    a.comments_enabled as i64,
                    a.reactions_enabled as i64,
                    a.created_at,
                    a.edited_at
                ],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn announcement_by_id(&self, id: &str) -> DbResult<Announcement> {
        let id = id.to_string();
        self.q(move |c| {
                c.query_row(
                    "SELECT id,author_id,title,body,comments_enabled,reactions_enabled,created_at,edited_at FROM announcements WHERE id=?",
                    params![id],
                    map_announcement,
                )
            })
            .await
            .map_err(dberr)
    }

    async fn announcement_update(
        &self,
        id: &str,
        title: &str,
        body: &str,
        comments: bool,
        reactions: bool,
        ts: i64,
    ) -> DbResult<bool> {
        let id = id.to_string();
        let title = title.to_string();
        let body = body.to_string();
        self.q(move |c| {
                c.execute(
                    "UPDATE announcements SET title=?,body=?,comments_enabled=?,reactions_enabled=?,edited_at=? WHERE id=?",
                    params![title, body, comments as i64, reactions as i64, ts, id],
                )
            })
            .await
            .map(|n| n > 0)
            .map_err(dberr)
    }

    async fn announcement_delete(&self, id: &str) -> DbResult<bool> {
        let id = id.to_string();
        let id2 = id.clone();
        let id3 = id.clone();
        self.q(move |c| {
            c.execute(
                "DELETE FROM announcement_reactions WHERE announcement_id=?",
                params![id2],
            )?;
            c.execute(
                "DELETE FROM announcement_comments WHERE announcement_id=?",
                params![id3],
            )?;
            c.execute("DELETE FROM announcements WHERE id=?", params![id])
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn announcements_list(
        &self,
        viewer: &str,
        before: i64,
        limit: i64,
    ) -> DbResult<Vec<AnnouncementView>> {
        let (viewer, before) = (
            viewer.to_string(),
            if before <= 0 { i64::MAX } else { before },
        );
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT a.id,a.author_id,u.username,u.display_name,a.title,a.body,a.comments_enabled,a.reactions_enabled,a.created_at,a.edited_at,(SELECT COUNT(*) FROM announcement_comments c WHERE c.announcement_id=a.id) FROM announcements a JOIN users u ON u.id=a.author_id WHERE a.created_at<? ORDER BY a.created_at DESC LIMIT ?"
                )?;
                let mut rst = c.prepare(
                    "SELECT emoji,COUNT(*),SUM(user_id=?) FROM announcement_reactions WHERE announcement_id=? GROUP BY emoji ORDER BY MIN(created_at)"
                )?;
                let rows = st.query_map(params![before, limit], |r| {
                    let aid: String = r.get(0)?;
                    let mut rrows = rst.query_map(params![viewer, aid], |rr| {
                        Ok(ReactionCount {
                            emoji: rr.get(0)?,
                            count: rr.get(1)?,
                            mine: rr.get::<_, i64>(2)? != 0,
                        })
                    })?;
                    let mut reactions = Vec::new();
                    for rc in rrows.by_ref() {
                        reactions.push(rc?);
                    }
                    Ok(AnnouncementView {
                        id: aid,
                        author_id: r.get(1)?,
                        author_username: r.get(2)?,
                        author_name: r.get(3)?,
                        title: r.get(4)?,
                        body: r.get(5)?,
                        comments_enabled: r.get::<_, i64>(6)? != 0,
                        reactions_enabled: r.get::<_, i64>(7)? != 0,
                        created_at: r.get(8)?,
                        edited_at: r.get(9)?,
                        comment_count: r.get(10)?,
                        reactions,
                    })
                })?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn announcement_react(
        &self,
        aid: &str,
        user: &str,
        emoji: &str,
        ts: i64,
    ) -> DbResult<bool> {
        let aid = aid.to_string();
        let user = user.to_string();
        let emoji = emoji.to_string();
        self.q(move |c| {
                let n = c.execute(
                    "DELETE FROM announcement_reactions WHERE announcement_id=? AND user_id=? AND emoji=?",
                    params![aid, user, emoji],
                )?;
                if n > 0 {
                    return Ok(false);
                }
                c.execute(
                    "INSERT INTO announcement_reactions(announcement_id,user_id,emoji,created_at) VALUES(?,?,?,?)",
                    params![aid, user, emoji, ts],
                )?;
                Ok(true)
            })
            .await
            .map_err(dberr)
    }

    async fn ann_comments(
        &self,
        aid: &str,
        before: i64,
        limit: i64,
    ) -> DbResult<Vec<AnnouncementComment>> {
        let (aid, before) = (aid.to_string(), if before <= 0 { i64::MAX } else { before });
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT c.id,c.announcement_id,c.author_id,u.username,u.display_name,c.body,c.created_at,c.edited_at FROM announcement_comments c JOIN users u ON u.id=c.author_id WHERE c.announcement_id=? AND c.created_at<? ORDER BY c.created_at DESC LIMIT ?"
                )?;
                let rows = st.query_map(params![aid, before, limit], |r| {
                    Ok(AnnouncementComment {
                        id: r.get(0)?,
                        announcement_id: r.get(1)?,
                        author_id: r.get(2)?,
                        author_username: r.get(3)?,
                        author_name: r.get(4)?,
                        body: r.get(5)?,
                        created_at: r.get(6)?,
                        edited_at: r.get(7)?,
                    })
                })?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn ann_comment_by_id(&self, id: &str) -> DbResult<AnnouncementComment> {
        let id = id.to_string();
        self.q(move |c| {
                c.query_row(
                    "SELECT c.id,c.announcement_id,c.author_id,u.username,u.display_name,c.body,c.created_at,c.edited_at FROM announcement_comments c JOIN users u ON u.id=c.author_id WHERE c.id=?",
                    params![id],
                    |r| {
                        Ok(AnnouncementComment {
                            id: r.get(0)?,
                            announcement_id: r.get(1)?,
                            author_id: r.get(2)?,
                            author_username: r.get(3)?,
                            author_name: r.get(4)?,
                            body: r.get(5)?,
                            created_at: r.get(6)?,
                            edited_at: r.get(7)?,
                        })
                    },
                )
            })
            .await
            .map_err(dberr)
    }

    async fn ann_comment_add(&self, cm: &AnnouncementComment) -> DbResult<()> {
        let cm = cm.clone();
        self.q(move |c| {
            c.execute(
                "INSERT INTO announcement_comments(id,announcement_id,author_id,body,created_at,edited_at) VALUES(?,?,?,?,?,?)",
                params![cm.id, cm.announcement_id, cm.author_id, cm.body, cm.created_at, cm.edited_at],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn ann_comment_update(
        &self,
        id: &str,
        author: &str,
        body: &str,
        ts: i64,
    ) -> DbResult<bool> {
        let id = id.to_string();
        let author = author.to_string();
        let body = body.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE announcement_comments SET body=?,edited_at=? WHERE id=? AND author_id=?",
                params![body, ts, id, author],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn ann_comment_delete(&self, id: &str) -> DbResult<bool> {
        let id = id.to_string();
        self.q(move |c| c.execute("DELETE FROM announcement_comments WHERE id=?", params![id]))
            .await
            .map(|n| n > 0)
            .map_err(dberr)
    }

    async fn user_ids_all(&self) -> DbResult<Vec<String>> {
        self.q(move |c| {
            let mut st = c.prepare("SELECT id FROM users WHERE disabled=0")?;
            let rows = st.query_map([], |r| r.get::<_, String>(0))?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn share_by_id(&self, id: &str) -> DbResult<ProjectShare> {
        let id = id.to_string();
        self.q(move |c| {
                c.query_row(
                    "SELECT id,project_id,inviter_id,invitee_id,level,status,created_at,responded_at FROM project_shares WHERE id=?",
                    params![id],
                    map_share,
                )
            })
            .await
            .map_err(dberr)
    }

    async fn create_assignment(&self, a: &Assignment, copies: &[AssignmentCopy]) -> DbResult<()> {
        let a = a.clone();
        let copies = copies.to_vec();
        self.q(move |c| {
                let tx = c.transaction()?;
                tx.execute(
                    "INSERT INTO assignments(id,project_id,teacher_id,allow_withdraw,max_submissions,due_at,hidden,locked,created_at) VALUES(?,?,?,?,?,?,?,?,?)",
                    params![a.id, a.project_id, a.teacher_id, a.allow_withdraw as i64, a.max_submissions, a.due_at, a.hidden as i64, a.locked as i64, a.created_at],
                )?;
                for cp in &copies {
                    tx.execute(
                        "INSERT INTO assignment_copies(project_id,assignment_id,student_id,submissions) VALUES(?,?,?,0)",
                        params![cp.project_id, cp.assignment_id, cp.student_id],
                    )?;
                }
                tx.commit()
            })
            .await
            .map_err(dberr)
    }

    async fn assignment(&self, id: &str) -> DbResult<Assignment> {
        let id = id.to_string();
        self.q(move |c| {
            c.query_row(
                &format!("SELECT {ASSIGNMENT_COLS} FROM assignments WHERE id=?"),
                params![id],
                map_assignment,
            )
        })
        .await
        .map_err(dberr)
    }

    async fn assignment_for_source(&self, project: &str) -> DbResult<Assignment> {
        let project = project.to_string();
        self.q(move |c| {
                c.query_row(
                    &format!("SELECT {ASSIGNMENT_COLS} FROM assignments WHERE project_id=? ORDER BY created_at DESC"),
                    params![project],
                    map_assignment,
                )
            })
            .await
            .map_err(dberr)
    }

    async fn assignment_for_project(
        &self,
        project: &str,
    ) -> DbResult<Option<(Assignment, AssignmentCopy)>> {
        let project = project.to_string();
        self.q(move |c| {
                c.query_row(
                    "SELECT a.id,a.project_id,a.teacher_id,a.allow_withdraw,a.max_submissions,a.due_at,a.hidden,a.locked,a.created_at,c.project_id,c.assignment_id,c.student_id,c.submissions FROM assignment_copies c JOIN assignments a ON a.id=c.assignment_id WHERE c.project_id=?",
                    params![project],
                    |r| Ok((map_assignment(r)?, AssignmentCopy {
                        project_id: r.get(9)?,
                        assignment_id: r.get(10)?,
                        student_id: r.get(11)?,
                        submissions: r.get(12)?,
                    })),
                )
                .optional()
            })
            .await
            .map_err(dberr)
    }

    async fn submissions(&self, assignment: &str) -> DbResult<Vec<SubmissionView>> {
        let assignment = assignment.to_string();
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT c.project_id,p.display_name AS proj_name,c.student_id,u.username,u.display_name AS student_name,p.status,p.submitted_at,c.submissions,a.due_at FROM assignment_copies c JOIN projects p ON p.id=c.project_id JOIN users u ON u.id=c.student_id JOIN assignments a ON a.id=c.assignment_id WHERE c.assignment_id=? ORDER BY u.username",
                )?;
                let rows = st.query_map(params![assignment], |r| {
                    let submitted_at: i64 = r.get(6)?;
                    let due_at: i64 = r.get(8)?;
                    Ok(SubmissionView {
                        project_id: r.get(0)?,
                        project_name: r.get(1)?,
                        student_id: r.get(2)?,
                        student_username: r.get(3)?,
                        student_name: r.get(4)?,
                        status: r.get(5)?,
                        submitted_at,
                        submissions: r.get(7)?,
                        late: due_at > 0 && submitted_at > due_at,
                    })
                })?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn assignments_for_student(&self, student: &str) -> DbResult<Vec<MyAssignment>> {
        let student = student.to_string();
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT a.id,a.project_id,a.teacher_id,a.allow_withdraw,a.max_submissions,a.due_at,a.hidden,a.locked,a.created_at,c.project_id,c.assignment_id,c.student_id,c.submissions,p.display_name,p.status,COALESCE(NULLIF(u.display_name,''),u.username) FROM assignment_copies c JOIN assignments a ON a.id=c.assignment_id JOIN projects p ON p.id=c.project_id JOIN users u ON u.id=a.teacher_id WHERE c.student_id=? AND a.hidden=0 ORDER BY a.created_at DESC",
                )?;
                let rows = st.query_map(params![student], |r| {
                    Ok(MyAssignment {
                        assignment: map_assignment(r)?,
                        copy: AssignmentCopy {
                            project_id: r.get(9)?,
                            assignment_id: r.get(10)?,
                            student_id: r.get(11)?,
                            submissions: r.get(12)?,
                        },
                        project_name: r.get(13)?,
                        status: r.get(14)?,
                        teacher_name: r.get(15)?,
                    })
                })?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn hidden_assignment_projects(&self, student: &str) -> DbResult<Vec<String>> {
        let student = student.to_string();
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT c.project_id FROM assignment_copies c JOIN assignments a ON a.id=c.assignment_id WHERE c.student_id=? AND a.hidden<>0",
                )?;
                let rows = st.query_map(params![student], |r| r.get(0))?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn update_assignment(&self, a: &Assignment) -> DbResult<()> {
        let a = a.clone();
        self.q(move |c| {
                c.execute(
                    "UPDATE assignments SET allow_withdraw=?,max_submissions=?,due_at=?,hidden=?,locked=? WHERE id=?",
                    params![a.allow_withdraw as i64, a.max_submissions, a.due_at, a.hidden as i64, a.locked as i64, a.id],
                )
            })
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn delete_assignment(&self, id: &str) -> DbResult<()> {
        let id = id.to_string();
        self.q(move |c| {
            let tx = c.transaction()?;
            tx.execute(
                "DELETE FROM assignment_copies WHERE assignment_id=?",
                params![id],
            )?;
            tx.execute("DELETE FROM assignments WHERE id=?", params![id])?;
            tx.commit()
        })
        .await
        .map_err(dberr)
    }

    async fn bump_submissions(&self, project: &str) -> DbResult<()> {
        let project = project.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE assignment_copies SET submissions=submissions+1 WHERE project_id=?",
                params![project],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn notify(&self, user: &str, kind: &str, payload: &str, ts: i64) -> DbResult<()> {
        let (id, user, kind, payload) = (
            crate::model::new_id(),
            user.to_string(),
            kind.to_string(),
            payload.to_string(),
        );
        self.q(move |c| {
                c.execute(
                    "INSERT INTO notifications(id,user_id,kind,payload,read_at,created_at) VALUES(?,?,?,?,0,?)",
                    params![id, user, kind, payload, ts],
                )
            })
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn notifications_for(
        &self,
        user: &str,
        before: i64,
        limit: i64,
    ) -> DbResult<Vec<Notification>> {
        let (user, before) = (
            user.to_string(),
            if before <= 0 { i64::MAX } else { before },
        );
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT id,kind,payload,read_at,created_at FROM notifications WHERE user_id=? AND created_at<? ORDER BY created_at DESC, id DESC LIMIT ?"
                )?;
                let rows = st.query_map(params![user, before, limit], map_notification)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn notifications_unread(&self, user: &str) -> DbResult<i64> {
        let user = user.to_string();
        self.q(move |c| {
            c.query_row(
                "SELECT COUNT(*) FROM notifications WHERE user_id=? AND read_at=0",
                params![user],
                |r| r.get(0),
            )
        })
        .await
        .map_err(dberr)
    }

    async fn notification_read(&self, user: &str, id: &str, ts: i64) -> DbResult<bool> {
        let (user, id) = (user.to_string(), id.to_string());
        self.q(move |c| {
            c.execute(
                "UPDATE notifications SET read_at=? WHERE id=? AND user_id=? AND read_at=0",
                params![ts, id, user],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn notification_unread(&self, user: &str, id: &str) -> DbResult<bool> {
        let (user, id) = (user.to_string(), id.to_string());
        self.q(move |c| {
            c.execute(
                "UPDATE notifications SET read_at=0 WHERE id=? AND user_id=? AND read_at>0",
                params![id, user],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn notifications_read_all(&self, user: &str, ts: i64) -> DbResult<()> {
        let user = user.to_string();
        self.q(move |c| {
            c.execute(
                "UPDATE notifications SET read_at=? WHERE user_id=? AND read_at=0",
                params![ts, user],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn notification_delete(&self, user: &str, id: &str) -> DbResult<bool> {
        let (user, id) = (user.to_string(), id.to_string());
        self.q(move |c| {
            c.execute(
                "DELETE FROM notifications WHERE id=? AND user_id=?",
                params![id, user],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn notifications_delete_all(&self, user: &str) -> DbResult<()> {
        let user = user.to_string();
        self.q(move |c| c.execute("DELETE FROM notifications WHERE user_id=?", params![user]))
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn notifications_purge(&self, read_before: i64, drop_before: i64) -> DbResult<()> {
        self.q(move |c| {
            c.execute(
                "DELETE FROM notifications WHERE (read_at>0 AND read_at<?) OR created_at<?",
                params![read_before, drop_before],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }

    async fn staff_ids(&self) -> DbResult<Vec<String>> {
        self.q(move |c| {
            let mut st = c.prepare("SELECT id FROM users WHERE role>=3 AND disabled=0")?;
            let rows = st.query_map([], |r| r.get(0))?;
            rows.collect::<rusqlite::Result<Vec<_>>>()
        })
        .await
        .map_err(dberr)
    }

    async fn nodes_newly_offline(&self, stale_before: i64) -> DbResult<Vec<RenderNode>> {
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT id,name,disabled,created_at,last_seen,internal,disabled_at,formats,formats_error,formats_at FROM render_nodes WHERE disabled=0 AND internal=0 AND last_seen>0 AND last_seen<? AND offline_notified=0"
                )?;
                let nodes = st
                    .query_map(params![stale_before], map_node)?
                    .collect::<rusqlite::Result<Vec<_>>>()?;
                for n in &nodes {
                    c.execute(
                        "UPDATE render_nodes SET offline_notified=1 WHERE id=?",
                        params![n.id],
                    )?;
                }
                Ok(nodes)
            })
            .await
            .map_err(dberr)
    }

    async fn link_create(&self, l: &ProjectLink) -> DbResult<()> {
        let v: Vec<String> = [&l.id, &l.token_hash, &l.project_id, &l.scope, &l.created_by]
            .iter()
            .map(|s| s.to_string())
            .collect();
        let (created_at, expires_at, revoked) = (l.created_at, l.expires_at, l.revoked as i64);
        self.q(move |c| {
                c.execute(
                    "INSERT INTO project_links(id,token_hash,project_id,scope,created_by,created_at,expires_at,revoked) VALUES(?,?,?,?,?,?,?,?)",
                    params![v[0], v[1], v[2], v[3], v[4], created_at, expires_at, revoked],
                )
            })
            .await
            .map(|_| ())
            .map_err(dberr)
    }

    async fn link_by_hash(&self, hash: &str) -> DbResult<ProjectLink> {
        let hash = hash.to_string();
        self.q(move |c| {
                c.query_row(
                    "SELECT id,token_hash,project_id,scope,created_by,created_at,expires_at,revoked FROM project_links WHERE token_hash=?",
                    params![hash],
                    map_link,
                )
            })
            .await
            .map_err(dberr)
    }

    async fn links_by_project(&self, project: &str) -> DbResult<Vec<ProjectLink>> {
        let project = project.to_string();
        self.q(move |c| {
                let mut st = c.prepare(
                    "SELECT id,token_hash,project_id,scope,created_by,created_at,expires_at,revoked FROM project_links WHERE project_id=? ORDER BY created_at DESC"
                )?;
                let rows = st.query_map(params![project], map_link)?;
                rows.collect::<rusqlite::Result<Vec<_>>>()
            })
            .await
            .map_err(dberr)
    }

    async fn link_revoke(&self, id: &str, project: &str) -> DbResult<bool> {
        let (id, project) = (id.to_string(), project.to_string());
        self.q(move |c| {
            c.execute(
                "UPDATE project_links SET revoked=1 WHERE id=? AND project_id=? AND revoked=0",
                params![id, project],
            )
        })
        .await
        .map(|n| n > 0)
        .map_err(dberr)
    }

    async fn links_delete_project(&self, project: &str) -> DbResult<()> {
        let project = project.to_string();
        self.q(move |c| {
            c.execute(
                "DELETE FROM project_links WHERE project_id=?",
                params![project],
            )
        })
        .await
        .map(|_| ())
        .map_err(dberr)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::User;

    #[tokio::test]
    async fn create_owner_only_succeeds_once() {
        let db = connect(":memory:").await.unwrap();
        let u = |id: &str| User {
            id: id.into(),
            username: format!("u{id}"),
            display_name: "n".into(),
            role: Role::Owner,
            role_name: "owner".into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: "/".into(),
            created_at: 1,
            last_login: 0,
        };
        assert!(db.create_owner(&u("a"), "h").await.unwrap());
        assert!(!db.create_owner(&u("b"), "h").await.unwrap());
        assert_eq!(db.owner_count().await.unwrap(), 1);
    }

    fn job(id: &str) -> RenderJob {
        RenderJob {
            id: id.into(),
            project_id: "p".into(),
            user_id: "u".into(),
            status: "queued".into(),
            status_text: String::new(),
            mode: "server".into(),
            spec: "{}".into(),
            output_name: "out".into(),
            output_path: String::new(),
            output_id: String::new(),
            progress: 0.0,
            error: String::new(),
            worker: String::new(),
            attempts: 0,
            created_at: 1,
            finished_at: 0,
        }
    }

    #[tokio::test]
    async fn job_progress_and_finish_require_the_claiming_worker() {
        let db = connect(":memory:").await.unwrap();
        db.job_create(&job("j")).await.unwrap();
        assert!(db.job_claim("j", "w1", 200).await.unwrap());

        assert!(db.job_progress("j", "w1", 0.5, 300, "half").await.unwrap());
        // A foreign or stale worker can neither report nor finish.
        assert!(!db.job_progress("j", "w2", 0.6, 300, "half").await.unwrap());
        db.job_finish("j", "w2", "failed", "oops", 400, "", "")
            .await
            .unwrap();
        let j = db.job_by_id("j").await.unwrap();
        assert_eq!(j.status, "running");
        assert_eq!(j.progress, 0.5);

        db.job_finish("j", "w1", "done", "", 400, "Exports/out.mp4", "rev1")
            .await
            .unwrap();
        let j = db.job_by_id("j").await.unwrap();
        assert_eq!(j.status, "done");
        assert_eq!(j.output_path, "Exports/out.mp4");
        assert_eq!(j.output_id, "rev1");
        // Terminal jobs ignore late completions even from the claimant.
        db.job_finish("j", "w1", "failed", "oops", 500, "", "")
            .await
            .unwrap();
        assert_eq!(db.job_by_id("j").await.unwrap().status, "done");
    }

    #[tokio::test]
    async fn jobs_by_project_paginates_and_delete_removes() {
        let db = connect(":memory:").await.unwrap();
        for i in 0..3 {
            let mut j = job(&format!("j{i}"));
            j.status = "done".into();
            j.created_at = i;
            db.job_create(&j).await.unwrap();
        }
        let ids = |v: Vec<RenderJob>| v.iter().map(|j| j.id.clone()).collect::<Vec<_>>();
        assert_eq!(
            ids(db.jobs_by_project("p", 0, 2).await.unwrap()),
            ["j2", "j1"]
        );
        assert_eq!(ids(db.jobs_by_project("p", 2, 2).await.unwrap()), ["j0"]);
        let mut other = job("j3");
        other.user_id = "other".into();
        other.status = "done".into();
        other.created_at = 3;
        db.job_create(&other).await.unwrap();
        assert_eq!(ids(db.jobs_by_user("u", 0, 2).await.unwrap()), ["j2", "j1"]);
        assert_eq!(ids(db.jobs_by_user("u", 2, 2).await.unwrap()), ["j0"]);
        assert_eq!(ids(db.jobs_by_user("other", 0, 50).await.unwrap()), ["j3"]);
        db.job_delete("j0").await.unwrap();
        assert!(db.job_by_id("j0").await.is_err());
        assert_eq!(db.jobs_by_project("p", 0, 50).await.unwrap().len(), 3);
    }

    #[tokio::test]
    async fn only_one_active_render_per_project() {
        let db = connect(":memory:").await.unwrap();
        db.job_create(&job("j1")).await.unwrap();
        assert!(matches!(
            db.job_create(&job("j2")).await,
            Err(DbError::Conflict)
        ));
        let mut running = job("j3");
        running.status = "running".into();
        assert!(matches!(
            db.job_create(&running).await,
            Err(DbError::Conflict)
        ));
        db.job_finish("j1", "", "done", "", 100, "", "").await.unwrap();
        db.job_create(&job("j2")).await.unwrap();
        let mut other = job("j4");
        other.project_id = "p2".into();
        db.job_create(&other).await.unwrap();
    }

    #[tokio::test]
    async fn job_running_only_reports_running_renders() {
        let db = connect(":memory:").await.unwrap();
        assert!(!db.job_running().await.unwrap());
        db.job_create(&job("j")).await.unwrap();
        assert!(!db.job_running().await.unwrap());
        assert!(db.job_claim("j", "w1", 200).await.unwrap());
        assert!(db.job_running().await.unwrap());
        db.job_finish("j", "w1", "done", "", 300, "", "").await.unwrap();
        assert!(!db.job_running().await.unwrap());
    }

    #[tokio::test]
    async fn stale_sweep_ignores_a_render_that_never_checked_in() {
        let db = connect(":memory:").await.unwrap();
        let mut j = job("j");
        j.status = "running".into();
        db.job_create(&j).await.unwrap();

        assert_eq!(db.job_requeue_stale(100).await.unwrap(), 0);
        assert_eq!(db.job_fail_stale(100).await.unwrap(), 0);
        assert_eq!(db.job_by_id("j").await.unwrap().status, "running");

        assert!(db
            .job_progress("j", "", 0.1, 50, "rendering")
            .await
            .unwrap());
        assert_eq!(db.job_requeue_stale(100).await.unwrap(), 1);
        assert_eq!(db.job_by_id("j").await.unwrap().status, "queued");
    }

    #[tokio::test]
    async fn cancel_of_queued_job_still_lands() {
        let db = connect(":memory:").await.unwrap();
        db.job_create(&job("j")).await.unwrap();
        db.job_finish("j", "", "canceled", "", 100, "", "").await.unwrap();
        assert_eq!(db.job_by_id("j").await.unwrap().status, "canceled");
        assert!(!db.job_claim("j", "w1", 200).await.unwrap());
    }

    fn node(name: &str) -> crate::model::RenderNode {
        crate::model::RenderNode {
            id: crate::model::new_id(),
            name: name.into(),
            disabled: false,
            disabled_at: 0,
            created_at: 1,
            last_seen: 0,
            internal: false,
            formats: vec![],
            formats_error: String::new(),
            formats_at: 0,
        }
    }

    #[tokio::test]
    async fn node_names_are_unique_case_insensitive() {
        let db = connect(":memory:").await.unwrap();
        db.node_create(&node("Farm-1"), "h1").await.unwrap();
        let dup = db.node_create(&node("farm-1"), "h2").await;
        assert!(matches!(dup, Err(DbError::Conflict)));
        db.node_create(&node("farm-2"), "h3").await.unwrap();
        assert_eq!(db.node_list().await.unwrap().len(), 3);
    }

    #[tokio::test]
    async fn node_formats_roundtrip() {
        let db = connect(":memory:").await.unwrap();
        let n = node("Farm-formats");
        db.node_create(&n, "h").await.unwrap();
        let fresh = db.node_by_id(&n.id).await.unwrap();
        assert!(fresh.formats.is_empty());
        assert!(fresh.formats_error.is_empty());
        assert_eq!(fresh.formats_at, 0);

        db.node_set_formats(
            &n.id,
            r#"[{"id":"h264","label":"H.264","extension":"mp4","video":true,"audio":true,"imageSequence":false,"available":true}]"#,
            "probe failed",
            123,
        )
        .await
        .unwrap();
        let saved = db.node_by_id(&n.id).await.unwrap();
        assert_eq!(saved.formats.len(), 1);
        assert_eq!(saved.formats[0].id, "h264");
        assert!(saved.formats[0].video);
        assert!(saved.formats[0].audio);
        assert!(saved.formats[0].available);
        assert_eq!(saved.formats_error, "probe failed");
        assert_eq!(saved.formats_at, 123);
    }

    #[tokio::test]
    async fn internal_node_is_seeded_disabled_and_never_offline() {
        let db = connect(":memory:").await.unwrap();
        let n = db.node_by_id(crate::model::INTERNAL_NODE_ID).await.unwrap();
        assert!(n.internal);
        assert!(n.disabled);
        assert!(matches!(
            db.node_delete(crate::model::INTERNAL_NODE_ID).await,
            Err(DbError::NotFound)
        ));

        db.node_set_disabled(crate::model::INTERNAL_NODE_ID, false)
            .await
            .unwrap();
        db.node_touch(crate::model::INTERNAL_NODE_ID, 10)
            .await
            .unwrap();
        assert!(db.nodes_newly_offline(100).await.unwrap().is_empty());
    }

    #[tokio::test]
    async fn progress_bodies_roundtrip_and_clean_up() {
        let db = connect(":memory:").await.unwrap();
        assert_eq!(db.progress_template_get("u").await.unwrap(), None);
        db.progress_template_set("u", "{\"items\":[]}", 1)
            .await
            .unwrap();
        assert_eq!(
            db.progress_template_get("u").await.unwrap().as_deref(),
            Some("{\"items\":[]}")
        );
        db.progress_template_set("u", "{\"items\":[1]}", 2)
            .await
            .unwrap();
        assert_eq!(
            db.progress_template_get("u").await.unwrap().as_deref(),
            Some("{\"items\":[1]}")
        );

        let p = Project {
            id: "progress-p".into(),
            owner_id: "u".into(),
            name: "p".into(),
            display_name: "p".into(),
            dir: "d".into(),
            folder_id: String::new(),
            created_at: 1,
            last_activity: 1,
            pinned: false,
            template: false,
            status: "draft".into(),
            submitted_at: 0,
            reviewed_by: String::new(),
            submit_allowed: false,
            submission_export_path: String::new(),
            final_state: String::new(),
            final_at: 0,
            final_export_path: String::new(),
            final_reviewed_by: String::new(),
        };
        db.create_project(&p).await.unwrap();
        db.project_progress_set(&p.id, "{\"items\":[]}", 3)
            .await
            .unwrap();
        assert!(db.project_progress_get(&p.id).await.unwrap().is_some());
        db.delete_project(&p.id).await.unwrap();
        assert!(db.project_progress_get(&p.id).await.unwrap().is_none());

        let u = User {
            id: "progress-u".into(),
            username: "progress-u".into(),
            display_name: "u".into(),
            role: Role::Student,
            role_name: "student".into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: "/".into(),
            created_at: 1,
            last_login: 0,
        };
        db.create_user(&u, "h").await.unwrap();
        db.progress_template_set(&u.id, "{\"items\":[]}", 4)
            .await
            .unwrap();
        db.delete_user(&u.id).await.unwrap();
        assert!(db.progress_template_get(&u.id).await.unwrap().is_none());
    }

    #[tokio::test]
    async fn touch_project_throttles_updates() {
        let db = connect(":memory:").await.unwrap();
        db.create_project(&Project {
            id: "p".into(),
            owner_id: "u".into(),
            name: "p".into(),
            display_name: "p".into(),
            dir: "d".into(),
            folder_id: String::new(),
            created_at: 1,
            last_activity: 1,
            pinned: false,
            template: false,
            status: "draft".into(),
            submitted_at: 0,
            reviewed_by: String::new(),
            submit_allowed: false,
            submission_export_path: String::new(),
            final_state: String::new(),
            final_at: 0,
            final_export_path: String::new(),
            final_reviewed_by: String::new(),
        })
        .await
        .unwrap();
        db.touch_project("p", 100).await.unwrap();
        assert_eq!(db.project_by_id("p").await.unwrap().last_activity, 1);
        db.touch_project("p", 400).await.unwrap();
        assert_eq!(db.project_by_id("p").await.unwrap().last_activity, 400);
        db.set_project_pinned("p", true).await.unwrap();
        assert!(db.project_by_id("p").await.unwrap().pinned);
        db.set_project_pinned("p", false).await.unwrap();
        assert!(!db.project_by_id("p").await.unwrap().pinned);
    }

    #[tokio::test]
    async fn media_tokens_survive_outside_process_memory() {
        let db = connect(":memory:").await.unwrap();
        db.create_media_token("media-hash", "user", "project", 20)
            .await
            .unwrap();
        assert_eq!(
            db.media_token_project("media-hash", 10).await.unwrap(),
            ("user".into(), "project".into())
        );
        assert!(db.media_token_project("media-hash", 21).await.is_err());
    }

    #[tokio::test]
    async fn subtree_and_take_over() {
        let db = connect(":memory:").await.unwrap();
        let u = |id: &str, role: Role, lineage: &str| User {
            id: id.into(),
            username: format!("u{id}"),
            display_name: String::new(),
            role,
            role_name: role.as_str().into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: lineage.into(),
            created_at: 1,
            last_login: 0,
        };
        let teacher = u("t", Role::Teacher, "/o/");
        let student = u("s", Role::Student, "/o/t/");
        let other = u("x", Role::Student, "/o/");
        db.create_user(&teacher, "h").await.unwrap();
        db.create_user(&student, "h").await.unwrap();
        db.create_user(&other, "h").await.unwrap();
        let p = |id: &str, owner: &str| Project {
            id: id.into(),
            owner_id: owner.into(),
            name: id.into(),
            display_name: id.into(),
            dir: "d".into(),
            folder_id: String::new(),
            created_at: 1,
            last_activity: 1,
            pinned: false,
            template: false,
            status: "draft".into(),
            submitted_at: 0,
            reviewed_by: String::new(),
            submit_allowed: false,
            submission_export_path: String::new(),
            final_state: String::new(),
            final_at: 0,
            final_export_path: String::new(),
            final_reviewed_by: String::new(),
        };
        db.create_project(&p("sp", "s")).await.unwrap();
        db.create_project(&p("xp", "x")).await.unwrap();
        db.create_project(&p("tp", "t")).await.unwrap();
        let own = db.projects_by_owner("s").await.unwrap();
        assert_eq!(own.len(), 1);
        assert_eq!(own[0].id, "sp");
        assert!(db.user_in_subtree(&teacher, "s").await.unwrap());
        assert!(!db.user_in_subtree(&teacher, "x").await.unwrap());
        assert!(!db.user_in_subtree(&student, "x").await.unwrap());
        db.set_project_owner("sp", "t").await.unwrap();
        assert_eq!(db.project_by_id("sp").await.unwrap().owner_id, "t");
    }

    #[tokio::test]
    async fn delete_user_drops_sessions() {
        let db = connect(":memory:").await.unwrap();
        let u = User {
            id: "u".into(),
            username: "u".into(),
            display_name: "n".into(),
            role: Role::Student,
            role_name: "student".into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: "/".into(),
            created_at: 1,
            last_login: 0,
        };
        db.create_user(&u, "h").await.unwrap();
        db.create_session("t", "u", "c", 9, "", "").await.unwrap();
        assert!(db.session_user("t", 1).await.is_ok());
        db.delete_user("u").await.unwrap();
        assert!(db.user_by_id("u").await.is_err());
        assert!(db.session_user("t", 1).await.is_err());
    }

    #[tokio::test]
    async fn file_prefix_operations_do_not_treat_names_as_like_patterns() {
        let db = connect(":memory:").await.unwrap();
        db.file_ref_put("p", "Raw/a%/one.mp4", "h1", 10, 1, "r1", false)
            .await
            .unwrap();
        db.file_ref_put("p", "Raw/aX/two.mp4", "h2", 10, 1, "r2", false)
            .await
            .unwrap();
        let removed = db.file_ref_delete_prefix("p", "Raw/a%").await.unwrap();
        assert_eq!(removed.len(), 1);
        assert_eq!(removed[0].path, "Raw/a%/one.mp4");
        assert!(db.file_ref("p", "Raw/aX/two.mp4").await.unwrap().is_some());
    }

    #[tokio::test]
    async fn teacher_cascade_tracks_provenance_and_sessions() {
        let db = connect(":memory:").await.unwrap();
        let user = |id: &str, role: Role, lineage: &str, class_id: &str| User {
            id: id.into(),
            username: format!("u{id}"),
            display_name: String::new(),
            role,
            role_name: role.as_str().into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: class_id.into(),
            lineage: lineage.into(),
            created_at: 1,
            last_login: 0,
        };
        let class = |id: &str, owner: &str| Class {
            id: id.into(),
            owner_id: owner.into(),
            name: id.into(),
            unmanaged: false,
            members: 0,
            teachers: 0,
            created_at: 1,
        };
        db.create_user(&user("t", Role::Teacher, "/o/", ""), "h")
            .await
            .unwrap();
        db.create_user(&user("ot", Role::Teacher, "/o/", ""), "h")
            .await
            .unwrap();
        db.create_class(&class("c1", "t")).await.unwrap();
        db.create_class(&class("c2", "ot")).await.unwrap();
        db.class_teacher_add("c2", "t", 1).await.unwrap();
        db.create_user(&user("tree", Role::Student, "/o/t/", ""), "h")
            .await
            .unwrap();
        db.create_user(&user("class", Role::Student, "/o/ot/", "c1"), "h")
            .await
            .unwrap();
        db.create_user(&user("co", Role::Student, "/o/ot/", "c2"), "h")
            .await
            .unwrap();
        db.create_user(&user("ind", Role::Student, "/o/t/", ""), "h")
            .await
            .unwrap();
        db.create_user(&user("peer", Role::Teacher, "/o/t/", ""), "h")
            .await
            .unwrap();
        db.create_user(&user("out", Role::Student, "/o/ot/", ""), "h")
            .await
            .unwrap();
        db.set_user_disabled("ind", true).await.unwrap();
        for (token, uid) in [("ts", "tree"), ("cs", "class"), ("is", "ind"), ("tt", "t")] {
            db.create_session(token, uid, "c", 99, "", "")
                .await
                .unwrap();
        }

        assert_eq!(db.teacher_cascade_count("t", true).await.unwrap(), 3);
        let changed = db.set_teacher_disabled("t", true, false).await.unwrap();
        assert!(changed.is_empty());
        assert!(db.user_by_id("t").await.unwrap().disabled);
        assert!(!db.user_by_id("tree").await.unwrap().disabled);
        assert!(!db.user_by_id("class").await.unwrap().disabled);
        assert!(db.session_user("tt", 1).await.is_err());
        assert!(db.session_user("ts", 1).await.is_ok());
        db.set_teacher_disabled("t", false, false).await.unwrap();

        db.create_session("tt", "t", "c", 99, "", "").await.unwrap();
        let changed = db.set_teacher_disabled("t", true, true).await.unwrap();
        assert_eq!(changed.len(), 3);
        for id in ["tree", "class", "co"] {
            assert!(db.user_by_id(id).await.unwrap().disabled);
        }
        for id in ["peer", "out"] {
            assert!(!db.user_by_id(id).await.unwrap().disabled);
        }
        assert!(db.user_by_id("ind").await.unwrap().disabled);
        assert!(db.session_user("tt", 1).await.is_err());
        assert!(db.session_user("ts", 1).await.is_err());
        assert!(db.session_user("cs", 1).await.is_err());
        assert_eq!(db.teacher_cascade_count("t", false).await.unwrap(), 3);

        db.set_teacher_disabled("t", false, false).await.unwrap();
        assert!(db.user_by_id("tree").await.unwrap().disabled);
        let changed = db.set_teacher_disabled("t", false, true).await.unwrap();
        assert_eq!(changed.len(), 3);
        for id in ["tree", "class", "co"] {
            assert!(!db.user_by_id(id).await.unwrap().disabled);
        }
        assert!(db.user_by_id("ind").await.unwrap().disabled);
        assert!(!db.user_by_id("peer").await.unwrap().disabled);
        assert!(!db.user_by_id("out").await.unwrap().disabled);
        assert_eq!(db.teacher_cascade_count("t", false).await.unwrap(), 0);
    }

    #[tokio::test]
    async fn set_user_avatar_round_trips() {
        let db = connect(":memory:").await.unwrap();
        let u = User {
            id: "u".into(),
            username: "u".into(),
            display_name: "n".into(),
            role: Role::Student,
            role_name: "student".into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: "/".into(),
            created_at: 1,
            last_login: 0,
        };
        db.create_user(&u, "h").await.unwrap();
        assert!(db.user_by_id("u").await.unwrap().avatar.is_empty());
        db.set_user_avatar("u", "avatars/u/x.png").await.unwrap();
        assert_eq!(db.user_by_id("u").await.unwrap().avatar, "avatars/u/x.png");
    }

    #[tokio::test]
    async fn list_and_delete_own_sessions() {
        let db = connect(":memory:").await.unwrap();
        let u = User {
            id: "u".into(),
            username: "u".into(),
            display_name: "n".into(),
            role: Role::Student,
            role_name: "student".into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: "/".into(),
            created_at: 1,
            last_login: 0,
        };
        db.create_user(&u, "h").await.unwrap();
        db.create_session("t1", "u", "c", 9, "1.2.3.4", "ua")
            .await
            .unwrap();
        db.create_session("t2", "u", "c", 9, "", "").await.unwrap();
        let rows = db.list_sessions("u").await.unwrap();
        assert_eq!(rows.len(), 2);
        assert_eq!(rows[0].ip, "1.2.3.4");
        db.session_user("t1", 1).await.unwrap();
        assert_eq!(db.list_sessions("u").await.unwrap()[0].last_seen, 1);
        db.delete_user_session("u", "t1").await.unwrap();
        let rows = db.list_sessions("u").await.unwrap();
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0].id, "t2");
    }

    #[tokio::test]
    async fn invite_lifecycle() {
        let db = connect(":memory:").await.unwrap();
        let inv = InviteCode {
            id: "i1".into(),
            code_hash: "h1".into(),
            created_by: "t1".into(),
            role: "student".into(),
            preset_username: "".into(),
            preset_name: "".into(),
            used_by: "".into(),
            used_at: 0,
            expires_at: 1000,
            revoked: false,
            created_at: 1,
        };
        db.invite_create(&inv).await.unwrap();
        assert_eq!(db.invite_by_hash("h1").await.unwrap().id, "i1");
        assert_eq!(db.invites_by_creator("t1").await.unwrap().len(), 1);
        assert!(!db.invite_use("h1", "u1", 2000).await.unwrap());
        assert!(db.invite_use("h1", "u1", 500).await.unwrap());
        assert!(!db.invite_use("h1", "u2", 600).await.unwrap());
        assert!(!db.invite_revoke("i1", "t1").await.unwrap());
        db.invite_unuse("h1").await.unwrap();
        assert!(db.invite_by_hash("h1").await.unwrap().used_by.is_empty());
        assert!(!db.invite_revoke("i1", "other").await.unwrap());
        assert!(db.invite_revoke("i1", "t1").await.unwrap());
        assert!(!db.invite_use("h1", "u1", 500).await.unwrap());
    }

    #[tokio::test]
    async fn share_lifecycle() {
        let db = connect(":memory:").await.unwrap();
        let u = |id: &str, role: Role| User {
            id: id.into(),
            username: format!("u{id}"),
            display_name: "n".into(),
            role,
            role_name: String::new(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: "/".into(),
            created_at: 1,
            last_login: 0,
        };
        db.create_user(&u("o1", Role::Teacher), "h").await.unwrap();
        db.create_user(&u("v1", Role::Student), "h").await.unwrap();
        db.create_project(&Project {
            id: "p1".into(),
            owner_id: "o1".into(),
            name: "p1".into(),
            display_name: "P1".into(),
            dir: "d".into(),
            folder_id: String::new(),
            created_at: 1,
            last_activity: 1,
            pinned: false,
            template: false,
            status: "draft".into(),
            submitted_at: 0,
            reviewed_by: String::new(),
            submit_allowed: false,
            submission_export_path: String::new(),
            final_state: String::new(),
            final_at: 0,
            final_export_path: String::new(),
            final_reviewed_by: String::new(),
        })
        .await
        .unwrap();
        let sh = ProjectShare {
            id: "s1".into(),
            project_id: "p1".into(),
            inviter_id: "o1".into(),
            invitee_id: "v1".into(),
            level: "view".into(),
            status: "pending".into(),
            created_at: 1,
            responded_at: 0,
        };
        db.share_upsert(&sh).await.unwrap();
        assert_eq!(db.share_by("p1", "v1").await.unwrap().status, "pending");
        assert_eq!(db.shares_by_project("p1").await.unwrap().len(), 1);
        assert_eq!(db.shares_for_user("v1").await.unwrap().len(), 1);
        assert!(!db
            .share_respond("s1", "other", "accepted", 2)
            .await
            .unwrap());
        assert!(db.share_respond("s1", "v1", "accepted", 2).await.unwrap());
        assert!(!db.share_respond("s1", "v1", "declined", 3).await.unwrap());
        assert_eq!(db.share_by("p1", "v1").await.unwrap().status, "accepted");
        assert!(db.share_set_level("s1", "p1", "edit").await.unwrap());
        assert_eq!(db.share_by("p1", "v1").await.unwrap().level, "edit");
        db.share_upsert(&ProjectShare {
            status: "pending".into(),
            responded_at: 0,
            ..sh.clone()
        })
        .await
        .unwrap();
        assert_eq!(db.share_by("p1", "v1").await.unwrap().status, "pending");
        db.set_project_template("p1", true).await.unwrap();
        assert!(db.project_by_id("p1").await.unwrap().template);
        assert!(db.shares_for_user("v1").await.unwrap()[0].template);
        db.set_project_template("p1", false).await.unwrap();
        assert!(!db.project_by_id("p1").await.unwrap().template);
        assert!(db.share_delete("s1", "p1").await.unwrap());
        assert!(!db.share_delete("s1", "p1").await.unwrap());
        db.share_upsert(&sh).await.unwrap();
        assert!(!db.share_leave("s1", "other").await.unwrap());
        assert!(db.share_leave("s1", "v1").await.unwrap());
        assert!(!db.share_leave("s1", "v1").await.unwrap());
        db.share_upsert(&sh).await.unwrap();
        db.shares_delete_project("p1").await.unwrap();
        assert!(db.shares_by_project("p1").await.unwrap().is_empty());
    }

    #[tokio::test]
    async fn comments_and_status() {
        let db = connect(":memory:").await.unwrap();
        db.create_user(
            &User {
                id: "u1".into(),
                username: "ada".into(),
                display_name: "Ada".into(),
                role: Role::Student,
                role_name: String::new(),
                student_id: String::new(),
                note: String::new(),
                disabled: false,
                avatar: String::new(),
                quota_bytes: 0,
                created_by: String::new(),
                class_id: String::new(),
                lineage: "/".into(),
                created_at: 1,
                last_login: 0,
            },
            "h",
        )
        .await
        .unwrap();
        db.create_project(&Project {
            id: "p1".into(),
            owner_id: "u1".into(),
            name: "p1".into(),
            display_name: "P1".into(),
            dir: "d".into(),
            folder_id: String::new(),
            created_at: 1,
            last_activity: 1,
            pinned: false,
            template: false,
            status: "draft".into(),
            submitted_at: 0,
            reviewed_by: String::new(),
            submit_allowed: false,
            submission_export_path: String::new(),
            final_state: String::new(),
            final_at: 0,
            final_export_path: String::new(),
            final_reviewed_by: String::new(),
        })
        .await
        .unwrap();
        db.comment_add("c1", "p1", "u1", "hi", "", 10)
            .await
            .unwrap();
        db.comment_add("c2", "p1", "u1", "again", "", 20)
            .await
            .unwrap();
        let list = db.comments_for("p1").await.unwrap();
        assert_eq!(list.len(), 2);
        assert_eq!(list[0].username, "ada");
        assert_eq!(list[0].body, "hi");
        assert!(db.comment_edit("c1", "edited", 30).await.unwrap());
        let c = db.comment_by_id("c1").await.unwrap();
        assert_eq!(c.body, "edited");
        assert_eq!(c.edited_at, 30);
        assert!(!db.comment_edit("nope", "x", 1).await.unwrap());
        assert!(db.comment_delete("c1").await.unwrap());
        assert!(!db.comment_delete("c1").await.unwrap());
        db.set_project_status("p1", "submitted", 40, "")
            .await
            .unwrap();
        let p = db.project_by_id("p1").await.unwrap();
        assert_eq!(p.status, "submitted");
        assert_eq!(p.submitted_at, 40);
        db.set_project_status("p1", "reviewed", 40, "t1")
            .await
            .unwrap();
        assert_eq!(db.project_by_id("p1").await.unwrap().reviewed_by, "t1");
        db.comments_delete_project("p1").await.unwrap();
        assert!(db.comments_for("p1").await.unwrap().is_empty());
    }

    #[tokio::test]
    async fn auto_share_lifecycle() {
        let db = connect(":memory:").await.unwrap();
        let u = |id: &str| User {
            id: id.into(),
            username: format!("u{id}"),
            display_name: format!("N{id}"),
            role: Role::Student,
            role_name: String::new(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: "/".into(),
            created_at: 1,
            last_login: 0,
        };
        db.create_user(&u("t1"), "h").await.unwrap();
        db.create_user(&u("t2"), "h").await.unwrap();
        db.create_user(&u("a1"), "h").await.unwrap();
        db.create_user(&u("a2"), "h").await.unwrap();
        db.auto_share_upsert("t1", "a1", "edit").await.unwrap();
        db.auto_share_upsert("t1", "a2", "view").await.unwrap();
        db.auto_share_upsert("t2", "a2", "edit").await.unwrap();
        let l = db.auto_shares_list("t1").await.unwrap();
        assert_eq!(l.len(), 2);
        let e = l.iter().find(|e| e.invitee_id == "a2").unwrap();
        assert_eq!(e.invitee_username, "ua2");
        assert_eq!(e.invitee_name, "Na2");
        assert_eq!(e.status, "pending");
        let inc = db.auto_shares_for_invitee("a2").await.unwrap();
        assert_eq!(inc.len(), 2);
        assert!(inc.iter().any(|e| e.owner_username == "ut2"));
        let a2t1 = inc.iter().find(|e| e.owner_username == "ut1").unwrap();
        assert!(!db
            .auto_share_respond(&a2t1.id, "a1", "accepted")
            .await
            .unwrap());
        assert!(db
            .auto_share_respond(&a2t1.id, "a2", "accepted")
            .await
            .unwrap());
        assert!(!db
            .auto_share_respond(&a2t1.id, "a2", "declined")
            .await
            .unwrap());
        let l = db.auto_shares_list("t1").await.unwrap();
        assert!(l
            .iter()
            .any(|e| e.invitee_id == "a2" && e.status == "accepted"));
        assert_eq!(
            db.auto_share_by_id(&a2t1.id).await.unwrap().status,
            "accepted"
        );
        db.auto_share_upsert("t1", "a1", "view").await.unwrap();
        let l = db.auto_shares_list("t1").await.unwrap();
        assert_eq!(l.len(), 2);
        assert!(l.iter().any(|e| e.invitee_id == "a1" && e.level == "view"));
        assert_eq!(db.auto_shares_all().await.unwrap().len(), 3);
        let id = l.iter().find(|e| e.invitee_id == "a1").unwrap().id.clone();
        assert!(!db.auto_share_delete_any(&id, "t2").await.unwrap());
        assert!(db.auto_share_delete_any(&id, "t1").await.unwrap());
        let id = l.iter().find(|e| e.invitee_id == "a2").unwrap().id.clone();
        assert!(db.auto_share_delete_any(&id, "a2").await.unwrap());
        assert_eq!(db.auto_shares_list("t1").await.unwrap().len(), 0);
    }

    #[tokio::test]
    async fn announcements_lifecycle() {
        let db = connect(":memory:").await.unwrap();
        let u = |id: &str| User {
            id: id.into(),
            username: format!("u{id}"),
            display_name: format!("N{id}"),
            role: Role::Student,
            role_name: String::new(),
            student_id: String::new(),
            note: String::new(),
            disabled: id == "off",
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: "/".into(),
            created_at: 1,
            last_login: 0,
        };
        db.create_user(&u("t1"), "h").await.unwrap();
        db.create_user(&u("v1"), "h").await.unwrap();
        db.create_user(&u("off"), "h").await.unwrap();
        let a = Announcement {
            id: "a1".into(),
            author_id: "t1".into(),
            title: "Hello".into(),
            body: "**bold**".into(),
            comments_enabled: true,
            reactions_enabled: true,
            created_at: 5,
            edited_at: 0,
        };
        db.announcement_create(&a).await.unwrap();
        assert_eq!(db.announcement_by_id("a1").await.unwrap().title, "Hello");
        assert!(db
            .announcement_update("a1", "Hi", "body2", false, true, 9)
            .await
            .unwrap());
        let a2 = db.announcement_by_id("a1").await.unwrap();
        assert_eq!(a2.title, "Hi");
        assert!(!a2.comments_enabled);
        assert_eq!(a2.edited_at, 9);
        assert!(db.user_ids_all().await.unwrap().iter().all(|i| i != "off"));
        assert!(db.announcement_react("a1", "v1", "👍", 10).await.unwrap());
        assert!(db.announcement_react("a1", "t1", "👍", 11).await.unwrap());
        let l = db.announcements_list("v1", 0, 10).await.unwrap();
        assert_eq!(l.len(), 1);
        assert_eq!(l[0].reactions.len(), 1);
        assert_eq!(l[0].reactions[0].count, 2);
        assert!(l[0].reactions[0].mine);
        assert_eq!(l[0].author_username, "ut1");
        assert!(db.announcements_list("t1", 5, 10).await.unwrap().is_empty());
        assert!(!db.announcement_react("a1", "v1", "👍", 12).await.unwrap());
        let l = db.announcements_list("v1", 0, 10).await.unwrap();
        assert_eq!(l[0].reactions[0].count, 1);
        assert!(!l[0].reactions[0].mine);
        let c = AnnouncementComment {
            id: "c1".into(),
            announcement_id: "a1".into(),
            author_id: "v1".into(),
            author_username: String::new(),
            author_name: String::new(),
            body: "nice".into(),
            created_at: 6,
            edited_at: 0,
        };
        db.ann_comment_add(&c).await.unwrap();
        let cs = db.ann_comments("a1", 0, 10).await.unwrap();
        assert_eq!(cs.len(), 1);
        assert_eq!(cs[0].author_name, "Nv1");
        assert!(db.ann_comment_update("c1", "v1", "nicer", 7).await.unwrap());
        assert!(!db.ann_comment_update("c1", "t1", "x", 7).await.unwrap());
        assert_eq!(db.ann_comment_by_id("c1").await.unwrap().body, "nicer");
        assert_eq!(
            db.announcements_list("v1", 0, 10).await.unwrap()[0].comment_count,
            1
        );
        assert!(!db.ann_comment_delete("zz").await.unwrap());
        assert!(db.ann_comment_delete("c1").await.unwrap());
        assert!(db.ann_comments("a1", 0, 10).await.unwrap().is_empty());
        assert!(db.announcement_delete("a1").await.unwrap());
        assert!(!db.announcement_delete("a1").await.unwrap());
        assert!(db.announcement_by_id("a1").await.is_err());
    }

    #[tokio::test]
    async fn audit_filters_pagination_and_purge() {
        let db = connect(":memory:").await.unwrap();
        db.audit("account", "u1", "alice", "login", "t", "d", "/u1/", 100)
            .await
            .unwrap();
        db.audit("account", "u2", "bob", "upload", "t", "d", "/u2/", 200)
            .await
            .unwrap();
        db.audit("account", "u1", "alice", "delete", "t", "d", "/u1/", 300)
            .await
            .unwrap();
        let all = db
            .audit_list(
                "account",
                None,
                &AuditFilter {
                    limit: 10,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(all.len(), 3);
        let v = db
            .audit_list(
                "account",
                None,
                &AuditFilter {
                    action: "login".into(),
                    limit: 10,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(v.len(), 1);
        assert_eq!(v[0].action, "login");
        let v = db
            .audit_list(
                "account",
                None,
                &AuditFilter {
                    actor: "ali".into(),
                    limit: 10,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(v.len(), 2);
        let v = db
            .audit_list(
                "account",
                None,
                &AuditFilter {
                    from: 150,
                    to: 250,
                    limit: 10,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(v.len(), 1);
        assert_eq!(v[0].ts, 200);
        let p1 = db
            .audit_list(
                "account",
                None,
                &AuditFilter {
                    limit: 2,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        let p2 = db
            .audit_list(
                "account",
                None,
                &AuditFilter {
                    limit: 2,
                    offset: 2,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(p1.len(), 2);
        assert_eq!(p2.len(), 1);
        assert_ne!(p1[0].id, p2[0].id);
        db.audit_purge(250).await.unwrap();
        let v = db
            .audit_list(
                "account",
                None,
                &AuditFilter {
                    limit: 10,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(v.len(), 1);
        assert_eq!(v[0].ts, 300);
    }

    #[tokio::test]
    async fn notifications_lifecycle() {
        let db = connect(":memory:").await.unwrap();
        db.notify("u1", "share_invite", "{\"a\":1}", 10)
            .await
            .unwrap();
        db.notify("u1", "render_done", "{\"b\":2}", 20)
            .await
            .unwrap();
        db.notify("u2", "node_offline", "{}", 30).await.unwrap();

        assert_eq!(db.notifications_unread("u1").await.unwrap(), 2);
        let v = db.notifications_for("u1", 0, 50).await.unwrap();
        assert_eq!(v.len(), 2);
        assert_eq!(v[0].created_at, 20);
        assert_eq!(v[0].payload["b"], 2);
        assert_eq!(v[1].kind, "share_invite");

        let page = db
            .notifications_for("u1", v[0].created_at, 50)
            .await
            .unwrap();
        assert_eq!(page.len(), 1);
        assert_eq!(page[0].id, v[1].id);

        assert!(!db.notification_read("u2", &v[0].id, 40).await.unwrap());
        assert!(db.notification_read("u1", &v[0].id, 40).await.unwrap());
        assert!(!db.notification_read("u1", &v[0].id, 41).await.unwrap());
        assert_eq!(db.notifications_unread("u1").await.unwrap(), 1);
        assert!(db.notification_unread("u1", &v[0].id).await.unwrap());
        assert!(!db.notification_unread("u1", &v[0].id).await.unwrap());
        assert_eq!(db.notifications_unread("u1").await.unwrap(), 2);
        assert!(db.notification_read("u1", &v[0].id, 45).await.unwrap());
        assert_eq!(db.notifications_unread("u1").await.unwrap(), 1);

        db.notifications_read_all("u1", 50).await.unwrap();
        assert_eq!(db.notifications_unread("u1").await.unwrap(), 0);

        assert!(!db.notification_delete("u2", &v[1].id).await.unwrap());
        assert!(db.notification_delete("u1", &v[1].id).await.unwrap());
        assert!(!db.notification_delete("u1", &v[1].id).await.unwrap());
        assert_eq!(db.notifications_for("u1", 0, 50).await.unwrap().len(), 1);

        db.notify("u1", "again", "{}", 60).await.unwrap();
        db.notifications_delete_all("u1").await.unwrap();
        assert!(db.notifications_for("u1", 0, 50).await.unwrap().is_empty());
        assert_eq!(db.notifications_for("u2", 0, 50).await.unwrap().len(), 1);

        assert_eq!(db.share_by_id("nope").await.is_err(), true);
        assert!(db.staff_ids().await.unwrap().is_empty());
    }

    #[tokio::test]
    async fn notifications_purge_drops_old() {
        let db = connect(":memory:").await.unwrap();
        db.notify("u1", "a", "{}", 150).await.unwrap();
        db.notify("u1", "b", "{}", 200).await.unwrap();
        db.notify("u1", "c", "{}", 50).await.unwrap();
        db.notify("u1", "d", "{}", 900).await.unwrap();

        let v = db.notifications_for("u1", 0, 50).await.unwrap();
        assert!(db.notification_read("u1", &v[2].id, 40).await.unwrap());
        assert!(db.notification_read("u1", &v[1].id, 60).await.unwrap());

        // read_before=50 drops "a" (read long ago); drop_before=100 drops
        // "c" (unread but ancient). "b" was just read and "d" is fresh.
        db.notifications_purge(50, 100).await.unwrap();
        let v = db.notifications_for("u1", 0, 50).await.unwrap();
        assert_eq!(v.len(), 2);
        assert_eq!(v[0].kind, "d");
        assert_eq!(v[1].kind, "b");
    }

    #[tokio::test]
    async fn nodes_offline_report_once() {
        let db = connect(":memory:").await.unwrap();
        let mut n = node("Farm-1");
        db.node_create(&n, "h").await.unwrap();
        assert!(db.nodes_newly_offline(100).await.unwrap().is_empty());

        db.node_touch(&n.id, 50).await.unwrap();
        let off = db.nodes_newly_offline(100).await.unwrap();
        assert_eq!(off.len(), 1);
        assert_eq!(off[0].name, "Farm-1");
        assert!(db.nodes_newly_offline(100).await.unwrap().is_empty());

        db.node_touch(&n.id, 500).await.unwrap();
        let off = db.nodes_newly_offline(600).await.unwrap();
        assert_eq!(off.len(), 1);

        n.disabled = true;
        db.node_set_disabled(&n.id, true).await.unwrap();
        let first_disabled_at = db.node_by_id(&n.id).await.unwrap().disabled_at;
        assert!(first_disabled_at > 0);
        db.node_set_disabled(&n.id, false).await.unwrap();
        assert_eq!(db.node_by_id(&n.id).await.unwrap().disabled_at, 0);
        db.node_set_disabled(&n.id, true).await.unwrap();
        assert!(db.node_by_id(&n.id).await.unwrap().disabled_at >= first_disabled_at);
        db.node_touch(&n.id, 10).await.unwrap();
        assert!(db.nodes_newly_offline(100).await.unwrap().is_empty());
    }

    #[tokio::test]
    async fn staff_ids_skips_students() {
        let db = connect(":memory:").await.unwrap();
        let u = |id: &str, role: Role| User {
            id: id.into(),
            username: format!("u{id}"),
            display_name: "n".into(),
            role,
            role_name: "x".into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: "/".into(),
            created_at: 1,
            last_login: 0,
        };
        db.create_user(&u("t1", Role::Teacher), "h").await.unwrap();
        db.create_user(&u("s1", Role::Student), "h").await.unwrap();
        let mut d = u("d1", Role::Admin);
        d.disabled = true;
        db.create_user(&d, "h").await.unwrap();
        let staff = db.staff_ids().await.unwrap();
        assert!(staff.contains(&"t1".to_string()));
        assert!(!staff.contains(&"s1".to_string()));
        assert!(!staff.contains(&"d1".to_string()));
    }

    #[tokio::test]
    async fn project_link_lifecycle() {
        let db = connect(":memory:").await.unwrap();
        let l = crate::model::ProjectLink {
            id: "l1".into(),
            token_hash: "h1".into(),
            project_id: "p1".into(),
            scope: "renders".into(),
            created_by: "u1".into(),
            created_at: 10,
            expires_at: 0,
            revoked: false,
        };
        db.link_create(&l).await.unwrap();
        let got = db.link_by_hash("h1").await.unwrap();
        assert_eq!(got.scope, "renders");
        assert_eq!(got.id, "l1");
        let list = db.links_by_project("p1").await.unwrap();
        assert_eq!(list.len(), 1);
        assert!(db.links_by_project("p2").await.unwrap().is_empty());

        assert!(!db.link_revoke("l1", "p2").await.unwrap());
        assert!(db.link_revoke("l1", "p1").await.unwrap());
        assert!(!db.link_revoke("l1", "p1").await.unwrap());
        assert!(db.link_by_hash("h1").await.unwrap().revoked);

        db.link_create(&crate::model::ProjectLink {
            id: "l2".into(),
            token_hash: "h2".into(),
            ..l.clone()
        })
        .await
        .unwrap();
        db.links_delete_project("p1").await.unwrap();
        assert!(db.links_by_project("p1").await.unwrap().is_empty());
    }

    #[tokio::test]
    async fn classes_lifecycle() {
        let db = connect(":memory:").await.unwrap();
        let u = |id: &str, role: Role, lineage: &str| User {
            id: id.into(),
            username: format!("u{id}"),
            display_name: "n".into(),
            role,
            role_name: role.as_str().into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: lineage.into(),
            created_at: 1,
            last_login: 0,
        };
        let owner = u("o1", Role::Owner, "/");
        let teacher = u("t1", Role::Teacher, "/o1/");
        let teacher2 = u("t2", Role::Teacher, "/o1/");
        db.create_user(&owner, "h").await.unwrap();
        db.create_user(&teacher, "h").await.unwrap();
        db.create_user(&teacher2, "h").await.unwrap();

        let un = db.unmanaged_class(&teacher).await.unwrap();
        assert!(un.unmanaged);
        assert_eq!(un.name, "unmanaged");
        assert_eq!(db.unmanaged_class(&teacher).await.unwrap().id, un.id);

        db.create_class(&Class {
            id: "c1".into(),
            owner_id: "t1".into(),
            name: "P1".into(),
            unmanaged: false,
            members: 0,
            teachers: 0,
            created_at: 1,
        })
        .await
        .unwrap();
        db.create_class(&Class {
            id: "c2".into(),
            owner_id: "t2".into(),
            name: "P2".into(),
            unmanaged: false,
            members: 0,
            teachers: 0,
            created_at: 1,
        })
        .await
        .unwrap();

        let mut student = u("s1", Role::Student, "/o1/t1/");
        student.class_id = "c1".into();
        db.create_user(&student, "h").await.unwrap();

        let mine = db.classes_for(&teacher).await.unwrap();
        assert_eq!(mine.len(), 2);
        assert_eq!(mine[0].id, un.id, "unmanaged sorts first");
        assert_eq!(mine[1].members, 1);
        let mine = db.classes_for(&teacher2).await.unwrap();
        assert_eq!(mine.len(), 1, "other teachers' classes stay hidden");
        let seen = db.classes_for(&student).await.unwrap();
        assert_eq!(seen.len(), 1);
        assert_eq!(seen[0].id, "c1");
        let all = db.classes_for(&owner).await.unwrap();
        assert_eq!(all.len(), 3, "the owner sees every class in the subtree");

        assert!(db.rename_class("c1", "P1b").await.unwrap());
        assert!(!db.rename_class("zz", "P1b").await.unwrap());
        assert_eq!(db.class_by_id("c1").await.unwrap().name, "P1b");

        db.delete_class("c1", &un.id).await.unwrap();
        assert_eq!(db.user_by_id("s1").await.unwrap().class_id, un.id);
        assert!(db.delete_class(&un.id, "x").await.is_err());
        assert!(db.delete_class("c1", &un.id).await.is_err());

        db.delete_user("t1").await.unwrap();
        assert!(db.class_by_id(&un.id).await.is_err());
        assert!(db.user_by_id("s1").await.unwrap().class_id.is_empty());
    }

    #[tokio::test]
    async fn co_teachers() {
        let db = connect(":memory:").await.unwrap();
        let u = |id: &str, role: Role, lineage: &str| User {
            id: id.into(),
            username: format!("u{id}"),
            display_name: "n".into(),
            role,
            role_name: role.as_str().into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: lineage.into(),
            created_at: 1,
            last_login: 0,
        };
        let owner = u("o1", Role::Owner, "/");
        let teacher = u("t1", Role::Teacher, "/o1/");
        let co = u("t2", Role::Teacher, "/o1/");
        let stranger = u("t3", Role::Teacher, "/o1/");
        for u in [&owner, &teacher, &co, &stranger] {
            db.create_user(u, "h").await.unwrap();
        }
        db.create_class(&Class {
            id: "c1".into(),
            owner_id: "t1".into(),
            name: "P1".into(),
            unmanaged: false,
            members: 0,
            teachers: 0,
            created_at: 1,
        })
        .await
        .unwrap();
        let mut student = u("s1", Role::Student, "/o1/t1/");
        student.class_id = "c1".into();
        db.create_user(&student, "h").await.unwrap();

        db.class_teacher_add("c1", "t2", 1).await.unwrap();
        db.class_teacher_add("c1", "t2", 2).await.unwrap();
        let list = db.class_teachers("c1").await.unwrap();
        assert_eq!(list.len(), 1);
        assert_eq!(list[0].id, "t2");
        assert_eq!(db.class_by_id("c1").await.unwrap().teachers, 1);
        assert!(db.co_teaches("c1", "t2").await.unwrap());
        assert!(!db.co_teaches("c1", "t3").await.unwrap());

        let seen = db.classes_for(&co).await.unwrap();
        assert!(
            seen.iter().any(|c| c.id == "c1"),
            "co-teachers see co-taught classes"
        );
        let managed = db.managed_users(&co).await.unwrap();
        assert!(
            managed.iter().any(|u| u.id == "s1"),
            "co-teachers manage the class roster"
        );
        assert!(db.teaches_member(&co, &student).await.unwrap());
        assert!(!db.teaches_member(&stranger, &student).await.unwrap());
        assert!(db.shares_taught_class(&co, &teacher).await.unwrap());
        assert!(!db.shares_taught_class(&co, &stranger).await.unwrap());
        let visible = db.visible_users(&co).await.unwrap();
        assert!(
            visible.iter().any(|u| u.id == "s1"),
            "co-taught members are visible"
        );
        assert!(
            visible.iter().any(|u| u.id == "t1"),
            "the main teacher is visible to co-teachers"
        );
        let visible = db.visible_users(&stranger).await.unwrap();
        assert!(
            visible.iter().all(|u| u.id != "s1"),
            "unrelated teachers stay out"
        );

        assert!(db.class_teacher_remove("c1", "t2").await.unwrap());
        assert!(!db.class_teacher_remove("c1", "t2").await.unwrap());
        assert!(db.class_teachers("c1").await.unwrap().is_empty());
        assert!(!db.teaches_member(&co, &student).await.unwrap());

        db.class_teacher_add("c1", "t2", 3).await.unwrap();
        db.delete_class("c1", "zz").await.unwrap();
        assert!(db.class_teachers("c1").await.unwrap().is_empty());

        db.create_class(&Class {
            id: "c2".into(),
            owner_id: "t1".into(),
            name: "P2".into(),
            unmanaged: false,
            members: 0,
            teachers: 0,
            created_at: 1,
        })
        .await
        .unwrap();
        db.class_teacher_add("c2", "t2", 4).await.unwrap();
        db.class_teacher_purge("t2").await.unwrap();
        assert!(db.class_teachers("c2").await.unwrap().is_empty());
        assert!(!db.shares_taught_class(&co, &teacher).await.unwrap());
    }

    async fn migrated_legacy_outdated_db(value: &str) -> SqliteDb {
        let conn = Connection::open(":memory:").await.unwrap();
        let value = value.to_string();
        conn.call(move |c| {
            (|| -> rusqlite::Result<()> {
                c.execute_batch(
                    "CREATE TABLE wfm_migrations(
                       name TEXT PRIMARY KEY,
                       applied_at INTEGER NOT NULL)",
                )?;
                for file in migration_files("sqlite") {
                    if file == "sqlite/0028_outdated_client_platforms.sql" {
                        break;
                    }
                    c.execute_batch(&migration_sql(&file).unwrap())?;
                    c.execute(
                        "INSERT INTO wfm_migrations(name, applied_at) VALUES(?, strftime('%s','now'))",
                        [file],
                    )?;
                }
                c.execute(
                    "INSERT INTO wfm_settings(k,v) VALUES('allow_outdated_clients',?)",
                    [value],
                )?;
                Ok(())
            })()
            .map_err(tokio_rusqlite::Error::from)
        })
        .await
        .unwrap();
        run_migrations(&conn).await.unwrap();
        SqliteDb { conn }
    }

    #[tokio::test]
    async fn outdated_client_migration_copies_legacy_value() {
        let db = migrated_legacy_outdated_db("true").await;
        for key in [
            "allow_outdated_web_clients",
            "allow_outdated_desktop_clients",
            "allow_outdated_mobile_clients",
        ] {
            assert_eq!(db.setting_get(key).await.unwrap().as_deref(), Some("true"));
        }

        let db = migrated_legacy_outdated_db("false").await;
        for key in [
            "allow_outdated_web_clients",
            "allow_outdated_desktop_clients",
            "allow_outdated_mobile_clients",
        ] {
            assert_eq!(db.setting_get(key).await.unwrap().as_deref(), Some("false"));
        }
    }
    fn youtube_upload(id: &str, user: &str, status: &str) -> YouTubeUpload {
        YouTubeUpload {
            id: id.into(),
            user_id: user.into(),
            project_id: "p".into(),
            render_id: "r".into(),
            account_id: String::new(),
            parent_id: String::new(),
            source_path: "Exports/a.mp4".into(),
            title: "a".into(),
            description: String::new(),
            privacy: "private".into(),
            show_on_wfm: false,
            status: status.into(),
            progress: 0.0,
            error: String::new(),
            upload_url_enc: "encrypted-session".into(),
            video_id: String::new(),
            thumbnail_mime: String::new(),
            thumbnail_size: 0,
            thumbnail_hash: String::new(),
            attempts: 0,
            created_at: 1,
            updated_at: 1,
            finished_at: 0,
        }
    }

    #[tokio::test]
    async fn youtube_connection_and_uploads_roundtrip() {
        let db = connect(":memory:").await.unwrap();
        assert!(db
            .provider_accounts_for("u", crate::youtube::KIND)
            .await
            .unwrap()
            .is_empty());
        let conn = crate::model::ProviderAccount {
            user_id: "u".into(),
            id: "account-1".into(),
            provider: crate::youtube::KIND.into(),
            access_token_enc: "enc-access".into(),
            refresh_token_enc: "enc-refresh".into(),
            expires_at: 10,
            scope: "scope".into(),
            external_id: "cid".into(),
            external_title: "Channel".into(),
            avatar_url: "https://example.test/a.jpg".into(),
            connected_at: 1,
            updated_at: 1,
        };
        db.provider_account_put(&conn).await.unwrap();
        let got = db
            .provider_accounts_for("u", crate::youtube::KIND)
            .await
            .unwrap()
            .remove(0);
        assert_eq!(got.access_token_enc, "enc-access");
        assert_eq!(got.refresh_token_enc, "enc-refresh");
        assert_eq!(got.external_title, "Channel");
        assert_eq!(got.avatar_url, "https://example.test/a.jpg");
        let mut replacement = got.clone();
        replacement.access_token_enc = "enc-access-2".into();
        replacement.updated_at = 2;
        db.provider_account_put(&replacement).await.unwrap();
        assert_eq!(
            db.provider_accounts_for("u", crate::youtube::KIND)
                .await
                .unwrap()[0]
                .access_token_enc,
            "enc-access-2"
        );

        let mut upload = youtube_upload("y1", "u", "queued");
        upload.account_id = "account-1".into();
        upload.parent_id = "parent-1".into();
        upload.thumbnail_mime = "image/png".into();
        upload.thumbnail_size = 8;
        upload.thumbnail_hash = "hash-a".into();
        db.youtube_upload_create(&upload).await.unwrap();
        let got = db.youtube_upload_by_id("y1").await.unwrap();
        assert_eq!(got.upload_url_enc, "encrypted-session");
        assert_eq!(got.thumbnail_mime, "image/png");
        assert_eq!(got.thumbnail_size, 8);
        assert_eq!(got.thumbnail_hash, "hash-a");
        assert_eq!(got.parent_id, "parent-1");
        assert_eq!(db.youtube_uploads_active().await.unwrap().len(), 1);
        db.youtube_upload_progress("y1", 0.4, 2).await.unwrap();
        assert_eq!(
            db.youtube_upload_by_id("y1").await.unwrap().progress,
            0.0,
            "progress is only mutable while uploading"
        );
        upload.status = "uploading".into();
        db.youtube_upload_save(&upload).await.unwrap();
        db.youtube_upload_progress("y1", 0.4, 2).await.unwrap();
        assert_eq!(db.youtube_upload_by_id("y1").await.unwrap().progress, 0.4);
        upload.progress = 1.0;
        upload.status = "published".into();
        upload.title = "renamed".into();
        upload.description = "new description".into();
        upload.privacy = "unlisted".into();
        upload.video_id = "video".into();
        upload.thumbnail_mime = "image/jpeg".into();
        upload.thumbnail_size = 12;
        upload.thumbnail_hash = "hash-b".into();
        upload.finished_at = 3;
        db.youtube_upload_save(&upload).await.unwrap();
        assert_eq!(
            db.youtube_upload_by_video("account-1", "video")
                .await
                .unwrap()
                .id,
            "y1"
        );
        assert!(db.youtube_uploads_active().await.unwrap().is_empty());
        let listed = db.youtube_uploads_by_user("u", 0, 10).await.unwrap();
        assert_eq!(listed[0].video_id, "video");
        assert_eq!(listed[0].title, "renamed");
        assert_eq!(listed[0].description, "new description");
        assert_eq!(listed[0].privacy, "unlisted");
        assert_eq!(listed[0].thumbnail_mime, "image/jpeg");
        assert_eq!(listed[0].thumbnail_size, 12);
        assert_eq!(listed[0].thumbnail_hash, "hash-b");
        db.provider_account_delete("account-1").await.unwrap();
        assert!(db
            .provider_accounts_for("u", crate::youtube::KIND)
            .await
            .unwrap()
            .is_empty());
    }

    #[tokio::test]
    async fn youtube_public_videos_filter_search_and_page() {
        let db = connect(":memory:").await.unwrap();
        let user = User {
            id: "u".into(),
            username: "ada".into(),
            display_name: "Ada Lovelace".into(),
            role: Role::Student,
            role_name: "student".into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: "a.png".into(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: "/".into(),
            created_at: 1,
            last_login: 0,
        };
        db.create_user(&user, "h").await.unwrap();
        db.create_project(&Project {
            id: "p".into(),
            owner_id: "u".into(),
            name: "film".into(),
            display_name: "Science Film".into(),
            dir: "d".into(),
            folder_id: String::new(),
            created_at: 1,
            last_activity: 1,
            pinned: false,
            template: false,
            status: "draft".into(),
            submitted_at: 0,
            reviewed_by: String::new(),
            submit_allowed: false,
            submission_export_path: String::new(),
            final_state: String::new(),
            final_at: 0,
            final_export_path: String::new(),
            final_reviewed_by: String::new(),
        })
        .await
        .unwrap();

        let mut shown = youtube_upload("shown", "u", "published");
        shown.show_on_wfm = true;
        shown.privacy = "unlisted".into();
        shown.title = "Robotics final".into();
        shown.description = "A 100% complete robot".into();
        shown.video_id = "video-1".into();
        shown.finished_at = 10;
        db.youtube_upload_create(&shown).await.unwrap();
        let mut hidden = shown.clone();
        hidden.id = "hidden".into();
        hidden.show_on_wfm = false;
        db.youtube_upload_create(&hidden).await.unwrap();
        let mut processing = shown.clone();
        processing.id = "processing".into();
        processing.status = "processing".into();
        db.youtube_upload_create(&processing).await.unwrap();
        let mut private = shown.clone();
        private.id = "private".into();
        private.privacy = "private".into();
        db.youtube_upload_create(&private).await.unwrap();

        let all = db.youtube_videos_public("", 0, 10).await.unwrap();
        assert_eq!(all.len(), 1);
        assert_eq!(all[0].upload.id, "shown");
        assert_eq!(all[0].owner_username, "ada");
        assert_eq!(all[0].owner_name, "Ada Lovelace");
        assert_eq!(all[0].owner_avatar, "a.png");
        assert_eq!(all[0].project_name, "Science Film");
        assert_eq!(
            db.youtube_videos_public("robotics", 0, 10)
                .await
                .unwrap()
                .len(),
            1
        );
        assert_eq!(
            db.youtube_videos_public("ADA", 0, 10).await.unwrap().len(),
            1
        );
        assert_eq!(
            db.youtube_videos_public("science", 0, 10)
                .await
                .unwrap()
                .len(),
            1
        );
        assert_eq!(
            db.youtube_videos_public("100%", 0, 10).await.unwrap().len(),
            1
        );
        assert!(db
            .youtube_videos_public("missing", 0, 10)
            .await
            .unwrap()
            .is_empty());
        assert!(db
            .youtube_videos_public("", 1, 10)
            .await
            .unwrap()
            .is_empty());
    }
}
