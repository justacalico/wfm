use std::sync::Arc;

use async_trait::async_trait;
use sqlx::postgres::PgPoolOptions;
use sqlx::{PgPool, Row};

use crate::model::*;
use crate::store::{
    migration_files, migration_sql, AuditFilter, Db, DbError, DbResult, LockOutcome,
};

pub struct PgDb {
    pool: PgPool,
}

pub async fn connect(url: &str) -> Result<Arc<dyn Db>, String> {
    let pool = PgPoolOptions::new()
        .max_connections(8)
        .connect(url)
        .await
        .map_err(|e| format!("connect postgres: {e}"))?;
    run_migrations(&pool).await?;
    Ok(Arc::new(PgDb { pool }))
}

async fn run_migrations(pool: &PgPool) -> Result<(), String> {
    sqlx::query(
        "CREATE TABLE IF NOT EXISTS wfm_migrations(name TEXT PRIMARY KEY, applied_at BIGINT NOT NULL)",
    )
    .execute(pool)
    .await
    .map_err(|e| e.to_string())?;

    for file in migration_files("postgres") {
        let sql = migration_sql(&file).ok_or_else(|| format!("migration {file} unreadable"))?;
        let applied: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM wfm_migrations WHERE name=$1")
            .bind(&file)
            .fetch_one(pool)
            .await
            .map_err(|e| e.to_string())?;
        if applied > 0 {
            continue;
        }
        sqlx::raw_sql(&sql)
            .execute(pool)
            .await
            .map_err(|e| format!("migration {file}: {e}"))?;
        sqlx::query(
            "INSERT INTO wfm_migrations(name, applied_at) VALUES($1, EXTRACT(EPOCH FROM now())::BIGINT)",
        )
        .bind(&file)
        .execute(pool)
        .await
        .map_err(|e| e.to_string())?;
        tracing::info!(%file, "applied postgres migration");
    }
    Ok(())
}

fn map_err(e: sqlx::Error) -> DbError {
    match e {
        sqlx::Error::RowNotFound => DbError::NotFound,
        sqlx::Error::Database(d) if d.is_unique_violation() => DbError::Conflict,
        other => DbError::Other(other.to_string()),
    }
}

fn row_user(r: sqlx::postgres::PgRow) -> User {
    let role: i32 = r.get("role");
    User {
        id: r.get("id"),
        username: r.get("username"),
        display_name: r.get("display_name"),
        role: Role::from_i64(role as i64),
        role_name: Role::from_i64(role as i64).as_str().to_string(),
        student_id: r.get("student_id"),
        note: r.get("note"),
        disabled: r.get::<i32, _>("disabled") != 0,
        avatar: r.get("avatar"),
        created_by: r.get("created_by"),
        lineage: r.get("lineage"),
        created_at: r.get("created_at"),
        last_login: r.get("last_login"),
        quota_bytes: r.get("quota_bytes"),
        class_id: r.get("class_id"),
    }
}

fn row_class(r: sqlx::postgres::PgRow) -> Class {
    Class {
        id: r.get("id"),
        owner_id: r.get("owner_id"),
        name: r.get("name"),
        unmanaged: r.get::<i32, _>("unmanaged") != 0,
        created_at: r.get("created_at"),
        members: r.get("members"),
        teachers: r.get("teachers"),
    }
}

const CLASS_SELECT: &str = "SELECT c.id,c.owner_id,c.name,c.unmanaged,c.created_at,(SELECT COUNT(*) FROM users u WHERE u.class_id=c.id) AS members,(SELECT COUNT(*) FROM class_teachers ct WHERE ct.class_id=c.id) AS teachers FROM classes c";

fn row_project_ref(r: &sqlx::postgres::PgRow) -> Project {
    Project {
        id: r.get("id"),
        owner_id: r.get("owner_id"),
        name: r.get("name"),
        display_name: r.get("display_name"),
        dir: r.get("dir"),
        folder_id: r.get("folder_id"),
        created_at: r.get("created_at"),
        last_activity: r.get("last_activity"),
        pinned: r.get::<i32, _>("pinned") != 0,
        template: r.get::<i32, _>("template") != 0,
        status: r.get("status"),
        submitted_at: r.get("submitted_at"),
        reviewed_by: r.get("reviewed_by"),
        submit_allowed: r.get::<i32, _>("submit_allowed") != 0,
        submission_export_path: r.get("submission_export_path"),
        final_state: r.get("final_state"),
        final_at: r.get("final_at"),
        final_export_path: r.get("final_export_path"),
        final_reviewed_by: r.get("final_reviewed_by"),
    }
}

fn row_project(r: sqlx::postgres::PgRow) -> Project {
    row_project_ref(&r)
}

fn row_project_file(r: sqlx::postgres::PgRow) -> ProjectFile {
    ProjectFile {
        project_id: r.get("project_id"),
        path: r.get("path"),
        hash: r.get("hash"),
        size: r.get::<i64, _>("size") as u64,
        modified: r.get("modified"),
        rev: r.get("rev"),
    }
}

fn row_cas_object(r: sqlx::postgres::PgRow) -> CasObject {
    CasObject {
        hash: r.get("hash"),
        size: r.get::<i64, _>("size") as u64,
        refs: r.get::<i32, _>("refs") as i64,
        pins: r.get::<i32, _>("pins") as i64,
        state: r.get("state"),
        created_at: r.get("created_at"),
        updated_at: r.get("updated_at"),
    }
}

fn row_cas_proxy(r: sqlx::postgres::PgRow) -> CasProxy {
    CasProxy {
        original_hash: r.get("original_hash"),
        proxy_hash: r.get("proxy_hash"),
        size: r.get::<i64, _>("size") as u64,
        created_at: r.get("created_at"),
    }
}

async fn pg_cas_inc(
    tx: &mut sqlx::Transaction<'_, sqlx::Postgres>,
    hash: &str,
    size: u64,
    ts: i64,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "INSERT INTO cas_objects(hash,size,refs,pins,state,created_at,updated_at) VALUES($1,$2,1,0,'ready',$3,$3)
         ON CONFLICT(hash) DO UPDATE SET refs=cas_objects.refs+1,state='ready',updated_at=excluded.updated_at",
    )
    .bind(hash)
    .bind(size as i64)
    .bind(ts)
    .execute(&mut **tx)
    .await?;
    Ok(())
}

async fn pg_cas_dec(
    tx: &mut sqlx::Transaction<'_, sqlx::Postgres>,
    hash: &str,
    ts: i64,
) -> Result<(), sqlx::Error> {
    sqlx::query("UPDATE cas_objects SET refs=GREATEST(refs-1,0),updated_at=$1 WHERE hash=$2")
        .bind(ts)
        .bind(hash)
        .execute(&mut **tx)
        .await?;
    Ok(())
}

fn row_foreign_project(r: sqlx::postgres::PgRow) -> ForeignProject {
    ForeignProject {
        project: row_project_ref(&r),
        owner_username: r.get("owner_username"),
        owner_name: r.get("owner_name"),
        relationship: r.get("relationship"),
        share_level: r.get("share_level"),
        in_subtree: r.get::<i32, _>("in_subtree") != 0,
    }
}

fn row_comment(r: sqlx::postgres::PgRow) -> CommentView {
    CommentView {
        id: r.get("id"),
        project_id: r.get("project_id"),
        user_id: r.get("user_id"),
        username: r.get("username"),
        display_name: r.get("display_name"),
        avatar: r.get("avatar"),
        body: r.get("body"),
        parent_id: r.get("parent_id"),
        created_at: r.get("created_at"),
        edited_at: r.get("edited_at"),
    }
}

fn row_folder(r: sqlx::postgres::PgRow) -> Folder {
    Folder {
        id: r.get("id"),
        owner_id: r.get("owner_id"),
        name: r.get("name"),
        parent_id: r.get("parent_id"),
        created_at: r.get("created_at"),
    }
}

fn row_job(r: sqlx::postgres::PgRow) -> RenderJob {
    RenderJob {
        id: r.get("id"),
        project_id: r.get("project_id"),
        user_id: r.get("user_id"),
        status: r.get("status"),
        mode: r.get("mode"),
        spec: r.get("spec"),
        output_name: r.get("output_name"),
        output_path: r.get("output_path"),
        output_id: r.get("output_id"),
        progress: r.get("progress"),
        error: r.get("error"),
        worker: r.get("worker"),
        attempts: r.get::<i32, _>("attempts") as i64,
        created_at: r.get("created_at"),
        finished_at: r.get("finished_at"),
        status_text: r.get("status_text"),
    }
}

fn row_provider_account(r: sqlx::postgres::PgRow) -> ProviderAccount {
    ProviderAccount {
        id: r.get("id"),
        user_id: r.get("user_id"),
        provider: r.get("provider"),
        access_token_enc: r.get("access_token_enc"),
        refresh_token_enc: r.get("refresh_token_enc"),
        expires_at: r.get("expires_at"),
        scope: r.get("scope"),
        external_id: r.get("external_id"),
        external_title: r.get("external_title"),
        avatar_url: r.get("avatar_url"),
        connected_at: r.get("connected_at"),
        updated_at: r.get("updated_at"),
    }
}

fn row_youtube_upload(r: sqlx::postgres::PgRow) -> YouTubeUpload {
    YouTubeUpload {
        id: r.get("id"),
        user_id: r.get("user_id"),
        project_id: r.get("project_id"),
        render_id: r.get("render_id"),
        account_id: r.get("account_id"),
        parent_id: r.get("parent_id"),
        source_path: r.get("source_path"),
        title: r.get("title"),
        description: r.get("description"),
        privacy: r.get("privacy"),
        show_on_wfm: r.get::<i32, _>("show_on_wfm") != 0,
        status: r.get("status"),
        progress: r.get("progress"),
        error: r.get("error"),
        upload_url_enc: r.get("upload_url_enc"),
        video_id: r.get("video_id"),
        thumbnail_mime: r.get("thumbnail_mime"),
        thumbnail_size: r.get("thumbnail_size"),
        thumbnail_hash: r.get("thumbnail_hash"),
        attempts: r.get::<i32, _>("attempts") as i64,
        created_at: r.get("created_at"),
        updated_at: r.get("updated_at"),
        finished_at: r.get("finished_at"),
    }
}

fn row_video_view(r: sqlx::postgres::PgRow) -> VideoView {
    let owner_username = r.get("owner_username");
    let owner_name = r.get("owner_name");
    let owner_avatar = r.get("owner_avatar");
    let project_name = r.get("project_name");
    VideoView {
        upload: row_youtube_upload(r),
        owner_username,
        owner_name,
        owner_avatar,
        project_name,
    }
}

fn row_node(r: sqlx::postgres::PgRow) -> RenderNode {
    RenderNode {
        id: r.get("id"),
        name: r.get("name"),
        disabled: r.get::<i32, _>("disabled") != 0,
        created_at: r.get("created_at"),
        last_seen: r.get("last_seen"),
        internal: r.get::<i32, _>("internal") != 0,
        disabled_at: r.get("disabled_at"),
        formats: decode_render_formats(&r.get::<String, _>("formats")),
        formats_error: r.get("formats_error"),
        formats_at: r.get("formats_at"),
    }
}

fn row_assignment(r: &sqlx::postgres::PgRow) -> Assignment {
    Assignment {
        id: r.get("id"),
        project_id: r.get("project_id"),
        teacher_id: r.get("teacher_id"),
        allow_withdraw: r.get::<i32, _>("allow_withdraw") != 0,
        max_submissions: r.get("max_submissions"),
        due_at: r.get("due_at"),
        hidden: r.get::<i32, _>("hidden") != 0,
        locked: r.get::<i32, _>("locked") != 0,
        created_at: r.get("created_at"),
    }
}

fn row_copy(r: &sqlx::postgres::PgRow) -> AssignmentCopy {
    AssignmentCopy {
        project_id: r.get("project_id"),
        assignment_id: r.get("assignment_id"),
        student_id: r.get("student_id"),
        submissions: r.get("submissions"),
    }
}

const ASSIGNMENT_COLS: &str =
    "id,project_id,teacher_id,allow_withdraw,max_submissions,due_at,hidden,locked,created_at";

fn row_link(r: sqlx::postgres::PgRow) -> ProjectLink {
    ProjectLink {
        id: r.get("id"),
        token_hash: r.get("token_hash"),
        project_id: r.get("project_id"),
        scope: r.get("scope"),
        created_by: r.get("created_by"),
        created_at: r.get("created_at"),
        expires_at: r.get("expires_at"),
        revoked: r.get::<i32, _>("revoked") != 0,
    }
}

fn row_notification(r: sqlx::postgres::PgRow) -> Notification {
    let payload: String = r.get("payload");
    Notification {
        id: r.get("id"),
        kind: r.get("kind"),
        payload: serde_json::from_str(&payload).unwrap_or(serde_json::Value::Null),
        read_at: r.get("read_at"),
        created_at: r.get("created_at"),
    }
}

fn row_invite(r: sqlx::postgres::PgRow) -> InviteCode {
    InviteCode {
        id: r.get("id"),
        code_hash: r.get("code_hash"),
        created_by: r.get("created_by"),
        role: r.get("role"),
        preset_username: r.get("preset_username"),
        preset_name: r.get("preset_name"),
        used_by: r.get("used_by"),
        used_at: r.get("used_at"),
        expires_at: r.get("expires_at"),
        revoked: r.get::<i32, _>("revoked") != 0,
        created_at: r.get("created_at"),
    }
}

fn row_share(r: sqlx::postgres::PgRow) -> ProjectShare {
    ProjectShare {
        id: r.get("id"),
        project_id: r.get("project_id"),
        inviter_id: r.get("inviter_id"),
        invitee_id: r.get("invitee_id"),
        level: r.get("level"),
        status: r.get("status"),
        created_at: r.get("created_at"),
        responded_at: r.get("responded_at"),
    }
}

fn row_share_view(r: sqlx::postgres::PgRow) -> ShareView {
    ShareView {
        id: r.get("id"),
        project_id: r.get("project_id"),
        inviter_id: r.get("inviter_id"),
        invitee_id: r.get("invitee_id"),
        level: r.get("level"),
        status: r.get("status"),
        created_at: r.get("created_at"),
        responded_at: r.get("responded_at"),
        project_name: r.get("project_name"),
        inviter_username: r.get("inviter_username"),
        invitee_username: r.get("invitee_username"),
        invitee_name: r.get("invitee_name"),
        template: r.get::<i32, _>("template") != 0,
    }
}

const SHARE_VIEW_SELECT: &str = "SELECT s.id,s.project_id,s.inviter_id,s.invitee_id,s.level,s.status,s.created_at,s.responded_at,p.name AS project_name,iv.username AS inviter_username,ie.username AS invitee_username,ie.display_name AS invitee_name,p.template AS template FROM project_shares s JOIN projects p ON p.id=s.project_id JOIN users iv ON iv.id=s.inviter_id JOIN users ie ON ie.id=s.invitee_id";
fn row_auto_share(r: sqlx::postgres::PgRow) -> AutoShare {
    AutoShare {
        id: r.get("id"),
        owner_id: r.get("owner_id"),
        invitee_id: r.get("invitee_id"),
        level: r.get("level"),
        status: r.get("status"),
        created_at: r.get("created_at"),
    }
}

fn row_auto_share_view(r: sqlx::postgres::PgRow) -> AutoShareView {
    AutoShareView {
        id: r.get("id"),
        invitee_id: r.get("invitee_id"),
        invitee_username: r.get("invitee_username"),
        invitee_name: r.get("invitee_name"),
        owner_username: r.get("owner_username"),
        owner_name: r.get("owner_name"),
        level: r.get("level"),
        status: r.get("status"),
        created_at: r.get("created_at"),
    }
}

fn row_announcement(r: sqlx::postgres::PgRow) -> Announcement {
    Announcement {
        id: r.get("id"),
        author_id: r.get("author_id"),
        title: r.get("title"),
        body: r.get("body"),
        comments_enabled: r.get::<i64, _>("comments_enabled") != 0,
        reactions_enabled: r.get::<i64, _>("reactions_enabled") != 0,
        created_at: r.get("created_at"),
        edited_at: r.get("edited_at"),
    }
}

fn row_ann_comment(r: sqlx::postgres::PgRow) -> AnnouncementComment {
    AnnouncementComment {
        id: r.get("id"),
        announcement_id: r.get("announcement_id"),
        author_id: r.get("author_id"),
        author_username: r.get("author_username"),
        author_name: r.get("author_name"),
        body: r.get("body"),
        created_at: r.get("created_at"),
        edited_at: r.get("edited_at"),
    }
}

fn row_audit(r: sqlx::postgres::PgRow) -> AuditEntry {
    AuditEntry {
        id: r.get("id"),
        ts: r.get("ts"),
        scope: r.get("scope"),
        actor_id: r.get("actor_id"),
        actor_name: r.get("actor_name"),
        action: r.get("action"),
        target: r.get("target"),
        detail: r.get("detail"),
    }
}

#[async_trait]
impl Db for PgDb {
    async fn user_by_id(&self, id: &str) -> DbResult<User> {
        sqlx::query("SELECT * FROM users WHERE id=$1")
            .bind(id)
            .fetch_one(&self.pool)
            .await
            .map(|r| row_user(r))
            .map_err(map_err)
    }

    async fn user_by_name(&self, name: &str) -> DbResult<(User, String)> {
        sqlx::query("SELECT * FROM users WHERE lower(username)=lower($1)")
            .bind(name)
            .fetch_one(&self.pool)
            .await
            .map(|r| {
                let hash: String = r.get("pass_hash");
                (row_user(r), hash)
            })
            .map_err(map_err)
    }

    async fn create_user(&self, u: &User, pass_hash: &str) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO users(id,username,display_name,pass_hash,role,student_id,note,disabled,avatar,created_by,lineage,created_at,last_login,quota_bytes,class_id)
             VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15)",
        )
        .bind(&u.id)
        .bind(&u.username)
        .bind(&u.display_name)
        .bind(pass_hash)
        .bind(u.role as i32)
        .bind(&u.student_id)
        .bind(&u.note)
        .bind(u.disabled as i32)
        .bind(&u.avatar)
        .bind(&u.created_by)
        .bind(&u.lineage)
        .bind(u.created_at)
        .bind(u.last_login)
        .bind(u.quota_bytes)
        .bind(&u.class_id)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn create_owner(&self, u: &User, pass_hash: &str) -> DbResult<bool> {
        sqlx::query(
            "INSERT INTO users(id,username,display_name,pass_hash,role,student_id,note,disabled,avatar,created_by,lineage,created_at,last_login,quota_bytes,class_id)
             SELECT $1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15
             WHERE NOT EXISTS(SELECT 1 FROM users WHERE role=$16)",
        )
        .bind(&u.id)
        .bind(&u.username)
        .bind(&u.display_name)
        .bind(pass_hash)
        .bind(u.role as i32)
        .bind(&u.student_id)
        .bind(&u.note)
        .bind(u.disabled as i32)
        .bind(&u.avatar)
        .bind(&u.created_by)
        .bind(&u.lineage)
        .bind(u.created_at)
        .bind(u.last_login)
        .bind(u.quota_bytes)
        .bind(&u.class_id)
        .bind(Role::Owner as i32)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected() > 0)
        .map_err(map_err)
    }

    async fn set_password(&self, id: &str, pass_hash: &str) -> DbResult<()> {
        sqlx::query("UPDATE users SET pass_hash=$1 WHERE id=$2")
            .bind(pass_hash)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn update_user(&self, u: &User) -> DbResult<()> {
        sqlx::query(
            "UPDATE users SET username=$1, display_name=$2, role=$3, student_id=$4, note=$5, quota_bytes=$6, class_id=$7 WHERE id=$8",
        )
        .bind(&u.username)
        .bind(&u.display_name)
        .bind(u.role as i32)
        .bind(&u.student_id)
        .bind(&u.note)
        .bind(u.quota_bytes)
        .bind(&u.class_id)
        .bind(&u.id)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn set_user_avatar(&self, id: &str, key: &str) -> DbResult<()> {
        sqlx::query("UPDATE users SET avatar=$1 WHERE id=$2")
            .bind(key)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn set_user_disabled(&self, id: &str, disabled: bool) -> DbResult<()> {
        sqlx::query("UPDATE users SET disabled=$1, cascade_disabled_by='' WHERE id=$2")
            .bind(disabled as i32)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn teacher_cascade_count(&self, teacher_id: &str, disabled: bool) -> DbResult<i64> {
        if disabled {
            sqlx::query_scalar(
                "SELECT COUNT(*) FROM users WHERE disabled=0 AND role=$1 AND (lineage LIKE $2 OR class_id IN (SELECT c.id FROM classes c WHERE c.owner_id=$3 OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=c.id AND ct.teacher_id=$3)))",
            )
            .bind(Role::Student as i32)
            .bind(format!("%/{teacher_id}/%"))
            .bind(teacher_id)
            .fetch_one(&self.pool)
            .await
            .map_err(map_err)
        } else {
            sqlx::query_scalar(
                "SELECT COUNT(*) FROM users WHERE role=$1 AND disabled=1 AND cascade_disabled_by=$2",
            )
            .bind(Role::Student as i32)
            .bind(teacher_id)
            .fetch_one(&self.pool)
            .await
            .map_err(map_err)
        }
    }

    async fn set_teacher_disabled(
        &self,
        teacher_id: &str,
        disabled: bool,
        cascade: bool,
    ) -> DbResult<Vec<User>> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        sqlx::query("UPDATE users SET disabled=$1 WHERE id=$2")
            .bind(disabled as i32)
            .bind(teacher_id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        if disabled {
            sqlx::query("DELETE FROM sessions WHERE user_id=$1")
                .bind(teacher_id)
                .execute(&mut *tx)
                .await
                .map_err(map_err)?;
        }
        let mut changed = Vec::new();
        if cascade {
            if disabled {
                let rows = sqlx::query(
                    "SELECT * FROM users WHERE disabled=0 AND role=$1 AND (lineage LIKE $2 OR class_id IN (SELECT c.id FROM classes c WHERE c.owner_id=$3 OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=c.id AND ct.teacher_id=$3)))",
                )
                .bind(Role::Student as i32)
                .bind(format!("%/{teacher_id}/%"))
                .bind(teacher_id)
                .fetch_all(&mut *tx)
                .await
                .map_err(map_err)?;
                changed = rows.into_iter().map(row_user).collect::<Vec<_>>();
                for u in &changed {
                    sqlx::query("UPDATE users SET disabled=1, cascade_disabled_by=$1 WHERE id=$2")
                        .bind(teacher_id)
                        .bind(&u.id)
                        .execute(&mut *tx)
                        .await
                        .map_err(map_err)?;
                    sqlx::query("DELETE FROM sessions WHERE user_id=$1")
                        .bind(&u.id)
                        .execute(&mut *tx)
                        .await
                        .map_err(map_err)?;
                }
            } else {
                let rows = sqlx::query(
                    "SELECT * FROM users WHERE role=$1 AND disabled=1 AND cascade_disabled_by=$2",
                )
                .bind(Role::Student as i32)
                .bind(teacher_id)
                .fetch_all(&mut *tx)
                .await
                .map_err(map_err)?;
                changed = rows.into_iter().map(row_user).collect::<Vec<_>>();
                for u in &changed {
                    sqlx::query("UPDATE users SET disabled=0, cascade_disabled_by='' WHERE id=$1")
                        .bind(&u.id)
                        .execute(&mut *tx)
                        .await
                        .map_err(map_err)?;
                }
            }
        }
        tx.commit().await.map_err(map_err)?;
        Ok(changed)
    }

    async fn delete_user(&self, id: &str) -> DbResult<()> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        sqlx::query("DELETE FROM sessions WHERE user_id=$1")
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        sqlx::query(
            "UPDATE users SET class_id='' WHERE class_id IN (SELECT id FROM classes WHERE owner_id=$1)",
        )
        .bind(id)
        .execute(&mut *tx)
        .await
        .map_err(map_err)?;
        sqlx::query(
            "DELETE FROM class_teachers WHERE teacher_id=$1 OR class_id IN (SELECT id FROM classes WHERE owner_id=$1)",
        )
        .bind(id)
        .execute(&mut *tx)
        .await
        .map_err(map_err)?;
        sqlx::query("DELETE FROM classes WHERE owner_id=$1")
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        sqlx::query("DELETE FROM progress_templates WHERE user_id=$1")
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        for q in [
            "DELETE FROM provider_accounts WHERE user_id=$1",
            "DELETE FROM youtube_uploads WHERE user_id=$1",
        ] {
            sqlx::query(q)
                .bind(id)
                .execute(&mut *tx)
                .await
                .map_err(map_err)?;
        }
        sqlx::query("DELETE FROM users WHERE id=$1")
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        tx.commit().await.map_err(map_err)
    }

    async fn touch_login(&self, id: &str, ts: i64) -> DbResult<()> {
        sqlx::query("UPDATE users SET last_login=$1 WHERE id=$2")
            .bind(ts)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn owner_count(&self) -> DbResult<i64> {
        sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE role=$1")
            .bind(Role::Owner as i32)
            .fetch_one(&self.pool)
            .await
            .map_err(map_err)
    }

    async fn managed_users(&self, actor: &User) -> DbResult<Vec<User>> {
        sqlx::query(
            "SELECT * FROM users WHERE role < $1 AND (lineage LIKE $2 OR id=$3 OR ($4 >= $5 AND class_id IN (SELECT c.id FROM classes c WHERE c.owner_id=$6 OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=c.id AND ct.teacher_id=$6)))) ORDER BY created_at",
        )
        .bind(actor.role as i32)
        .bind(format!("%/{}/%", actor.id))
        .bind(&actor.id)
        .bind(actor.role as i32)
        .bind(crate::model::Role::Teacher as i32)
        .bind(&actor.id)
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_user).collect())
        .map_err(map_err)
    }

    async fn visible_users(&self, actor: &User) -> DbResult<Vec<User>> {
        // Classmates only exist for students: an empty class matches nothing for anyone
        // else (the class_id<>'' guard rejects empty matches).
        sqlx::query(
            "SELECT * FROM users WHERE id<>$1 AND ((role<$2 AND lineage LIKE $3) OR $4 LIKE '%/'||id||'/%' OR (role=$5 AND class_id=$6 AND class_id<>'') OR ((role>=$7 OR $2>=$7) AND EXISTS(SELECT 1 FROM classes k WHERE (k.owner_id=users.id OR users.class_id=k.id OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=k.id AND ct.teacher_id=users.id)) AND (k.owner_id=$1 OR k.id=$8 OR EXISTS(SELECT 1 FROM class_teachers ca WHERE ca.class_id=k.id AND ca.teacher_id=$1))))) ORDER BY created_at",
        )
        .bind(&actor.id)
        .bind(actor.role as i32)
        .bind(format!("%/{}/%", actor.id))
        .bind(format!("/{}/", actor.lineage.trim_matches('/')))
        .bind(crate::model::Role::Student as i32)
        .bind(if actor.role == crate::model::Role::Student { actor.class_id.clone() } else { String::new() })
        .bind(crate::model::Role::Teacher as i32)
        .bind(&actor.class_id)
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_user).collect())
        .map_err(map_err)
    }

    async fn classes_for(&self, actor: &User) -> DbResult<Vec<Class>> {
        sqlx::query(&format!(
            "{CLASS_SELECT} WHERE c.owner_id=$1 OR c.id=$2 OR c.owner_id IN (SELECT id FROM users WHERE lineage LIKE $3) OR c.id IN (SELECT class_id FROM class_teachers WHERE teacher_id=$1) ORDER BY c.unmanaged DESC, c.created_at"
        ))
        .bind(&actor.id)
        .bind(&actor.class_id)
        .bind(format!("%/{}/%", actor.id))
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_class).collect())
        .map_err(map_err)
    }

    async fn class_by_id(&self, id: &str) -> DbResult<Class> {
        sqlx::query(&format!("{CLASS_SELECT} WHERE c.id=$1"))
            .bind(id)
            .fetch_one(&self.pool)
            .await
            .map(row_class)
            .map_err(map_err)
    }

    async fn create_class(&self, c: &Class) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO classes(id,owner_id,name,unmanaged,created_at) VALUES($1,$2,$3,$4,$5)",
        )
        .bind(&c.id)
        .bind(&c.owner_id)
        .bind(&c.name)
        .bind(c.unmanaged as i32)
        .bind(c.created_at)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn rename_class(&self, id: &str, name: &str) -> DbResult<bool> {
        sqlx::query("UPDATE classes SET name=$1 WHERE id=$2")
            .bind(name)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn delete_class(&self, id: &str, fallback: &str) -> DbResult<()> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        sqlx::query("UPDATE users SET class_id=$1 WHERE class_id=$2")
            .bind(fallback)
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        sqlx::query("DELETE FROM class_teachers WHERE class_id=$1")
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        let n = sqlx::query("DELETE FROM classes WHERE id=$1 AND unmanaged=0")
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?
            .rows_affected();
        if n == 0 {
            return Err(DbError::NotFound);
        }
        tx.commit().await.map_err(map_err)
    }

    async fn unmanaged_class(&self, owner: &User) -> DbResult<Class> {
        sqlx::query(
            "INSERT INTO classes(id,owner_id,name,unmanaged,created_at) VALUES($1,$2,'unmanaged',1,EXTRACT(EPOCH FROM now())::BIGINT) ON CONFLICT DO NOTHING",
        )
        .bind(crate::model::new_id())
        .bind(&owner.id)
        .execute(&self.pool)
        .await
        .map_err(map_err)?;
        let by_flag = format!("{CLASS_SELECT} WHERE c.owner_id=$1 AND c.unmanaged=1");
        match sqlx::query(&by_flag)
            .bind(&owner.id)
            .fetch_optional(&self.pool)
            .await
            .map_err(map_err)?
        {
            Some(r) => Ok(row_class(r)),
            None => {
                // A regular class named "unmanaged" blocked the insert; promote it.
                sqlx::query(
                    "UPDATE classes SET unmanaged=1 WHERE owner_id=$1 AND name='unmanaged'",
                )
                .bind(&owner.id)
                .execute(&self.pool)
                .await
                .map_err(map_err)?;
                sqlx::query(&by_flag)
                    .bind(&owner.id)
                    .fetch_one(&self.pool)
                    .await
                    .map(row_class)
                    .map_err(map_err)
            }
        }
    }

    async fn class_teachers(&self, class_id: &str) -> DbResult<Vec<User>> {
        sqlx::query(
            "SELECT * FROM users WHERE id IN (SELECT teacher_id FROM class_teachers WHERE class_id=$1) ORDER BY created_at",
        )
        .bind(class_id)
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_user).collect())
        .map_err(map_err)
    }

    async fn class_teacher_add(&self, class_id: &str, teacher_id: &str, ts: i64) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO class_teachers(class_id,teacher_id,created_at) VALUES($1,$2,$3) ON CONFLICT DO NOTHING",
        )
        .bind(class_id)
        .bind(teacher_id)
        .bind(ts)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn class_teacher_remove(&self, class_id: &str, teacher_id: &str) -> DbResult<bool> {
        sqlx::query("DELETE FROM class_teachers WHERE class_id=$1 AND teacher_id=$2")
            .bind(class_id)
            .bind(teacher_id)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn class_teacher_purge(&self, teacher_id: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM class_teachers WHERE teacher_id=$1")
            .bind(teacher_id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn co_teaches(&self, class_id: &str, teacher_id: &str) -> DbResult<bool> {
        sqlx::query_scalar(
            "SELECT EXISTS(SELECT 1 FROM class_teachers WHERE class_id=$1 AND teacher_id=$2)",
        )
        .bind(class_id)
        .bind(teacher_id)
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn teaches_member(&self, actor: &User, target: &User) -> DbResult<bool> {
        if actor.role < Role::Teacher || target.class_id.is_empty() {
            return Ok(false);
        }
        sqlx::query_scalar(
            "SELECT EXISTS(SELECT 1 FROM classes WHERE id=$1 AND (owner_id=$2 OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=classes.id AND ct.teacher_id=$2)))",
        )
        .bind(&target.class_id)
        .bind(&actor.id)
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn shares_taught_class(&self, a: &User, b: &User) -> DbResult<bool> {
        if a.role < Role::Teacher && b.role < Role::Teacher {
            return Ok(false);
        }
        sqlx::query_scalar(
            "SELECT EXISTS(SELECT 1 FROM classes k WHERE (k.owner_id=$1 OR k.id=$2 OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=k.id AND ct.teacher_id=$1)) AND (k.owner_id=$3 OR k.id=$4 OR EXISTS(SELECT 1 FROM class_teachers cb WHERE cb.class_id=k.id AND cb.teacher_id=$3)))",
        )
        .bind(&a.id)
        .bind(&a.class_id)
        .bind(&b.id)
        .bind(&b.class_id)
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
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
        sqlx::query(
            "INSERT INTO sessions(token_hash,user_id,csrf,created_at,expires_at,ip,ua)
             VALUES($1,$2,$3,EXTRACT(EPOCH FROM now())::BIGINT,$4,$5,$6)",
        )
        .bind(token_hash)
        .bind(user_id)
        .bind(csrf)
        .bind(expires)
        .bind(ip)
        .bind(ua)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn session_user(&self, token_hash: &str, now: i64) -> DbResult<(String, String)> {
        let row = sqlx::query("SELECT user_id,csrf,expires_at FROM sessions WHERE token_hash=$1")
            .bind(token_hash)
            .fetch_optional(&self.pool)
            .await
            .map_err(map_err)?;
        match row {
            Some(r) if r.get::<i64, _>("expires_at") > now => {
                sqlx::query("UPDATE sessions SET last_seen=$1 WHERE token_hash=$2")
                    .bind(now)
                    .bind(token_hash)
                    .execute(&self.pool)
                    .await
                    .map_err(map_err)?;
                Ok((r.get("user_id"), r.get("csrf")))
            }
            Some(_) => {
                sqlx::query("DELETE FROM sessions WHERE token_hash=$1")
                    .bind(token_hash)
                    .execute(&self.pool)
                    .await
                    .map_err(map_err)?;
                Err(DbError::NotFound)
            }
            None => Err(DbError::NotFound),
        }
    }

    async fn create_media_token(
        &self,
        token_hash: &str,
        user_id: &str,
        project_id: &str,
        expires: i64,
    ) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO media_tokens(token_hash,user_id,project_id,created_at,expires_at)
             VALUES($1,$2,$3,EXTRACT(EPOCH FROM now())::BIGINT,$4)",
        )
        .bind(token_hash)
        .bind(user_id)
        .bind(project_id)
        .bind(expires)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn media_token_project(&self, token_hash: &str, now: i64) -> DbResult<(String, String)> {
        let row = sqlx::query(
            "SELECT user_id,project_id,expires_at FROM media_tokens WHERE token_hash=$1",
        )
        .bind(token_hash)
        .fetch_optional(&self.pool)
        .await
        .map_err(map_err)?;
        match row {
            Some(r) if r.get::<i64, _>("expires_at") > now => {
                Ok((r.get("user_id"), r.get("project_id")))
            }
            Some(_) => {
                sqlx::query("DELETE FROM media_tokens WHERE token_hash=$1")
                    .bind(token_hash)
                    .execute(&self.pool)
                    .await
                    .map_err(map_err)?;
                Err(DbError::NotFound)
            }
            None => {
                sqlx::query("DELETE FROM media_tokens WHERE expires_at<=$1")
                    .bind(now)
                    .execute(&self.pool)
                    .await
                    .map_err(map_err)?;
                Err(DbError::NotFound)
            }
        }
    }

    async fn delete_session(&self, token_hash: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM sessions WHERE token_hash=$1")
            .bind(token_hash)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn delete_user_sessions(&self, user_id: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM sessions WHERE user_id=$1")
            .bind(user_id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn list_sessions(&self, user_id: &str) -> DbResult<Vec<SessionInfo>> {
        let rows = sqlx::query(
            "SELECT token_hash,ip,ua,created_at,expires_at,last_seen FROM sessions WHERE user_id=$1 ORDER BY created_at DESC",
        )
        .bind(user_id)
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)?;
        Ok(rows
            .iter()
            .map(|r| SessionInfo {
                id: r.get("token_hash"),
                ip: r.get("ip"),
                ua: r.get("ua"),
                created_at: r.get("created_at"),
                expires_at: r.get("expires_at"),
                last_seen: r.get("last_seen"),
            })
            .collect())
    }

    async fn delete_user_session(&self, user_id: &str, token_hash: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM sessions WHERE user_id=$1 AND token_hash=$2")
            .bind(user_id)
            .bind(token_hash)
            .execute(&self.pool)
            .await
            .map_err(map_err)?;
        Ok(())
    }

    async fn delete_user_sessions_except(&self, user_id: &str, token_hash: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM sessions WHERE user_id=$1 AND token_hash<>$2")
            .bind(user_id)
            .bind(token_hash)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn clean_sessions(&self, now: i64) -> DbResult<()> {
        sqlx::query("DELETE FROM sessions WHERE expires_at<$1")
            .bind(now)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn create_project(&self, p: &Project) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO projects(id,owner_id,name,display_name,dir,folder_id,created_at,last_activity,pinned,template,status,submitted_at,reviewed_by) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13)",
        )
        .bind(&p.id)
        .bind(&p.owner_id)
        .bind(&p.name)
        .bind(&p.display_name)
        .bind(&p.dir)
        .bind(&p.folder_id)
        .bind(p.created_at)
        .bind(p.last_activity)
        .bind(p.pinned as i64)
        .bind(p.template as i64)
        .bind(&p.status)
        .bind(p.submitted_at)
        .bind(&p.reviewed_by)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn project_by_id(&self, id: &str) -> DbResult<Project> {
        sqlx::query("SELECT * FROM projects WHERE id=$1")
            .bind(id)
            .fetch_one(&self.pool)
            .await
            .map(|r| row_project(r))
            .map_err(map_err)
    }

    async fn projects_by_owner(&self, owner_id: &str) -> DbResult<Vec<Project>> {
        sqlx::query("SELECT * FROM projects WHERE owner_id=$1 ORDER BY created_at DESC")
            .bind(owner_id)
            .fetch_all(&self.pool)
            .await
            .map(|rows| rows.into_iter().map(row_project).collect())
            .map_err(map_err)
    }

    async fn foreign_projects_visible(&self, actor: &User) -> DbResult<Vec<ForeignProject>> {
        sqlx::query(
            "SELECT * FROM (SELECT p.*,u.username AS owner_username,u.display_name AS owner_name,CASE WHEN (u.role=$4 AND (($2<>$6 AND u.role<$2 AND u.lineage LIKE $3) OR ($2>=$5 AND u.class_id IN (SELECT c.id FROM classes c WHERE c.owner_id=$1 OR EXISTS(SELECT 1 FROM class_teachers ct WHERE ct.class_id=c.id AND ct.teacher_id=$1))))) THEN 'student' ELSE 'shared' END AS relationship,CASE WHEN u.role<$2 AND u.lineage LIKE $3 THEN 1 ELSE 0 END AS in_subtree,COALESCE(sh.level,'') AS share_level FROM projects p JOIN users u ON u.id=p.owner_id LEFT JOIN project_shares sh ON sh.project_id=p.id AND sh.invitee_id=$1 AND sh.status='accepted') v WHERE relationship='student' OR share_level<>'' ORDER BY created_at DESC",
        )
        .bind(&actor.id)
        .bind(actor.role as i32)
        .bind(format!("%/{}/%", actor.id))
        .bind(crate::model::Role::Student as i32)
        .bind(crate::model::Role::Teacher as i32)
        .bind(crate::model::Role::Owner as i32)
        .map(row_foreign_project)
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn user_in_subtree(&self, actor: &User, user_id: &str) -> DbResult<bool> {
        sqlx::query("SELECT 1 AS x FROM users WHERE id=$1 AND role < $2 AND lineage LIKE $3")
            .bind(user_id)
            .bind(actor.role as i32)
            .bind(format!("%/{}/%", actor.id))
            .fetch_optional(&self.pool)
            .await
            .map(|r| r.is_some())
            .map_err(map_err)
    }

    async fn set_project_owner(&self, id: &str, owner_id: &str) -> DbResult<()> {
        sqlx::query("UPDATE projects SET owner_id=$1 WHERE id=$2")
            .bind(owner_id)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn update_project(&self, id: &str, display_name: &str, folder_id: &str) -> DbResult<()> {
        sqlx::query("UPDATE projects SET display_name=$1, folder_id=$2 WHERE id=$3")
            .bind(display_name)
            .bind(folder_id)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn touch_project(&self, id: &str, ts: i64) -> DbResult<()> {
        sqlx::query("UPDATE projects SET last_activity=$1 WHERE id=$2 AND last_activity<$3")
            .bind(ts)
            .bind(id)
            .bind(ts - 300)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn set_project_pinned(&self, id: &str, pinned: bool) -> DbResult<()> {
        sqlx::query("UPDATE projects SET pinned=$1 WHERE id=$2")
            .bind(pinned as i64)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn set_project_template(&self, id: &str, template: bool) -> DbResult<()> {
        sqlx::query("UPDATE projects SET template=$1 WHERE id=$2")
            .bind(template as i64)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn set_project_status(
        &self,
        id: &str,
        status: &str,
        submitted_at: i64,
        reviewed_by: &str,
    ) -> DbResult<()> {
        sqlx::query("UPDATE projects SET status=$1,submitted_at=$2,reviewed_by=$3 WHERE id=$4")
            .bind(status)
            .bind(submitted_at)
            .bind(reviewed_by)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn set_project_submit_allowed(&self, id: &str, allowed: bool) -> DbResult<()> {
        sqlx::query("UPDATE projects SET submit_allowed=$1 WHERE id=$2")
            .bind(allowed as i32)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn set_project_submission_export(&self, id: &str, path: &str) -> DbResult<()> {
        sqlx::query("UPDATE projects SET submission_export_path=$1 WHERE id=$2")
            .bind(path)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn set_project_final(
        &self,
        id: &str,
        state: &str,
        at: i64,
        export_path: &str,
        reviewed_by: &str,
    ) -> DbResult<()> {
        sqlx::query("UPDATE projects SET final_state=$1,final_at=$2,final_export_path=$3,final_reviewed_by=$4 WHERE id=$5")
            .bind(state)
            .bind(at)
            .bind(export_path)
            .bind(reviewed_by)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn turned_in_review(&self, actor: &User) -> DbResult<Vec<TurnedInReview>> {
        sqlx::query(
            "SELECT a.id,sp.display_name AS assignment_name,c.project_id,p.display_name AS project_name,st.id AS student_id,st.username AS student_username,COALESCE(NULLIF(st.display_name,''),st.username) AS student_name,COALESCE(cl.id,'') AS class_id,COALESCE(cl.name,'') AS class_name,COALESCE(cl.unmanaged,0) AS class_unmanaged,COALESCE(cl.owner_id,a.teacher_id) AS teacher_id,COALESCE(NULLIF(ct.display_name,''),ct.username,NULLIF(au.display_name,''),au.username) AS teacher_name,p.status,p.submitted_at,c.submissions,a.due_at,p.submission_export_path FROM assignment_copies c JOIN assignments a ON a.id=c.assignment_id JOIN projects sp ON sp.id=a.project_id JOIN projects p ON p.id=c.project_id JOIN users st ON st.id=c.student_id JOIN users au ON au.id=a.teacher_id LEFT JOIN classes cl ON cl.id=st.class_id LEFT JOIN users ct ON ct.id=cl.owner_id WHERE p.status IN ('submitted','reviewed') AND (a.teacher_id=$1 OR st.lineage LIKE $2 OR st.class_id IN (SELECT x.id FROM classes x WHERE x.owner_id=$1 OR EXISTS(SELECT 1 FROM class_teachers ct2 WHERE ct2.class_id=x.id AND ct2.teacher_id=$1))) ORDER BY cl.name,st.username,p.display_name",
        )
        .bind(&actor.id)
        .bind(format!("%/{}/%", actor.id))
        .map(|r: sqlx::postgres::PgRow| {
            let submitted_at: i64 = r.get("submitted_at");
            let due_at: i64 = r.get("due_at");
            TurnedInReview {
                assignment_id: r.get("id"),
                assignment_name: r.get("assignment_name"),
                project_id: r.get("project_id"),
                project_name: r.get("project_name"),
                student_id: r.get("student_id"),
                student_username: r.get("student_username"),
                student_name: r.get("student_name"),
                class_id: r.get("class_id"),
                class_name: r.get("class_name"),
                class_unmanaged: r.get::<i32, _>("class_unmanaged") != 0,
                teacher_id: r.get("teacher_id"),
                teacher_name: r.get("teacher_name"),
                status: r.get("status"),
                submitted_at,
                submissions: r.get("submissions"),
                late: due_at > 0 && submitted_at > due_at,
                export_path: r.get("submission_export_path"),
            }
        })
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn final_cut_review(&self, actor: &User) -> DbResult<Vec<FinalCutReview>> {
        sqlx::query(
            "SELECT p.id,p.display_name AS project_name,st.id AS student_id,st.username AS student_username,COALESCE(NULLIF(st.display_name,''),st.username) AS student_name,COALESCE(cl.id,'') AS class_id,COALESCE(cl.name,'') AS class_name,COALESCE(cl.unmanaged,0) AS class_unmanaged,COALESCE(cl.owner_id,'') AS teacher_id,COALESCE(NULLIF(ct.display_name,''),ct.username,'') AS teacher_name,p.final_state,p.final_at,p.final_export_path FROM projects p JOIN users st ON st.id=p.owner_id LEFT JOIN classes cl ON cl.id=st.class_id LEFT JOIN users ct ON ct.id=cl.owner_id WHERE p.final_state<>'' AND st.role=$1 AND (st.lineage LIKE $2 OR st.class_id IN (SELECT x.id FROM classes x WHERE x.owner_id=$3 OR EXISTS(SELECT 1 FROM class_teachers ct2 WHERE ct2.class_id=x.id AND ct2.teacher_id=$3))) ORDER BY cl.name,st.username,p.display_name",
        )
        .bind(crate::model::Role::Student as i32)
        .bind(format!("%/{}/%", actor.id))
        .bind(&actor.id)
        .map(|r: sqlx::postgres::PgRow| FinalCutReview {
            project_id: r.get("id"),
            project_name: r.get("project_name"),
            student_id: r.get("student_id"),
            student_username: r.get("student_username"),
            student_name: r.get("student_name"),
            class_id: r.get("class_id"),
            class_name: r.get("class_name"),
            class_unmanaged: r.get::<i32, _>("class_unmanaged") != 0,
            teacher_id: r.get("teacher_id"),
            teacher_name: r.get("teacher_name"),
            final_state: r.get("final_state"),
            final_at: r.get("final_at"),
            export_path: r.get("final_export_path"),
        })
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn file_ref(&self, project: &str, path: &str) -> DbResult<Option<ProjectFile>> {
        sqlx::query("SELECT * FROM project_files WHERE project_id=$1 AND path=$2")
            .bind(project)
            .bind(path)
            .fetch_optional(&self.pool)
            .await
            .map(|r| r.map(row_project_file))
            .map_err(map_err)
    }

    async fn file_refs_project(&self, project: &str) -> DbResult<Vec<ProjectFile>> {
        sqlx::query("SELECT * FROM project_files WHERE project_id=$1 ORDER BY path")
            .bind(project)
            .fetch_all(&self.pool)
            .await
            .map(|rows| rows.into_iter().map(row_project_file).collect())
            .map_err(map_err)
    }

    async fn file_refs_hash_owner(&self, owner: &str, hash: &str) -> DbResult<i64> {
        sqlx::query_scalar(
            "SELECT COUNT(*) FROM project_files f JOIN projects p ON p.id=f.project_id WHERE p.owner_id=$1 AND f.hash=$2",
        )
        .bind(owner)
        .bind(hash)
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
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
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let old: Option<String> = sqlx::query_scalar(
            "SELECT hash FROM project_files WHERE project_id=$1 AND path=$2 FOR UPDATE",
        )
        .bind(project)
        .bind(path)
        .fetch_optional(&mut *tx)
        .await
        .map_err(map_err)?;
        sqlx::query(
            "INSERT INTO project_files(project_id,path,hash,size,modified,rev) VALUES($1,$2,$3,$4,$5,$6)
             ON CONFLICT(project_id,path) DO UPDATE SET hash=excluded.hash,size=excluded.size,modified=excluded.modified,rev=excluded.rev",
        )
        .bind(project)
        .bind(path)
        .bind(hash)
        .bind(size as i64)
        .bind(modified)
        .bind(rev)
        .execute(&mut *tx)
        .await
        .map_err(map_err)?;
        if old.as_deref() != Some(hash) {
            pg_cas_inc(&mut tx, hash, size, modified)
                .await
                .map_err(map_err)?;
            if let Some(old) = old {
                pg_cas_dec(&mut tx, &old, modified).await.map_err(map_err)?;
            }
        }
        if unpin {
            sqlx::query("UPDATE cas_objects SET pins=GREATEST(pins-1,0),state='ready',updated_at=$1 WHERE hash=$2")
        } else {
            sqlx::query("UPDATE cas_objects SET state='ready',updated_at=$1 WHERE hash=$2")
        }
        .bind(modified)
        .bind(hash)
        .execute(&mut *tx)
        .await
        .map_err(map_err)?;
        tx.commit().await.map_err(map_err)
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
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let n = sqlx::query(
            "INSERT INTO project_files(project_id,path,hash,size,modified,rev) VALUES($1,$2,$3,$4,$5,$6) ON CONFLICT(project_id,path) DO NOTHING",
        )
        .bind(project)
        .bind(path)
        .bind(hash)
        .bind(size as i64)
        .bind(modified)
        .bind(rev)
        .execute(&mut *tx)
        .await
        .map_err(map_err)?
        .rows_affected();
        if n > 0 {
            pg_cas_inc(&mut tx, hash, size, modified)
                .await
                .map_err(map_err)?;
        }
        tx.commit().await.map_err(map_err)?;
        Ok(n > 0)
    }

    async fn file_ref_delete(&self, project: &str, path: &str) -> DbResult<Option<ProjectFile>> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let old =
            sqlx::query("SELECT * FROM project_files WHERE project_id=$1 AND path=$2 FOR UPDATE")
                .bind(project)
                .bind(path)
                .fetch_optional(&mut *tx)
                .await
                .map_err(map_err)?
                .map(row_project_file);
        if let Some(f) = &old {
            sqlx::query("DELETE FROM project_files WHERE project_id=$1 AND path=$2")
                .bind(project)
                .bind(path)
                .execute(&mut *tx)
                .await
                .map_err(map_err)?;
            let now = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map(|d| d.as_secs() as i64)
                .unwrap_or(0);
            pg_cas_dec(&mut tx, &f.hash, now).await.map_err(map_err)?;
        }
        tx.commit().await.map_err(map_err)?;
        Ok(old)
    }

    async fn file_ref_delete_prefix(
        &self,
        project: &str,
        path: &str,
    ) -> DbResult<Vec<ProjectFile>> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let rows = sqlx::query(
            "SELECT * FROM project_files WHERE project_id=$1 AND (path=$2 OR path LIKE $3 ESCAPE '\\') ORDER BY path FOR UPDATE",
        )
        .bind(project)
        .bind(path)
        .bind(crate::store::like_prefix_pattern(path))
        .fetch_all(&mut *tx)
        .await
        .map_err(map_err)?
        .into_iter()
        .map(row_project_file)
        .collect::<Vec<_>>();
        sqlx::query("DELETE FROM project_files WHERE project_id=$1 AND (path=$2 OR path LIKE $3 ESCAPE '\\')")
            .bind(project)
            .bind(path)
            .bind(crate::store::like_prefix_pattern(path))
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs() as i64)
            .unwrap_or(0);
        for f in &rows {
            pg_cas_dec(&mut tx, &f.hash, now).await.map_err(map_err)?;
        }
        tx.commit().await.map_err(map_err)?;
        Ok(rows)
    }

    async fn file_ref_move_prefix(&self, project: &str, from: &str, to: &str) -> DbResult<u64> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let sources: Vec<String> = sqlx::query_scalar(
            "SELECT path FROM project_files WHERE project_id=$1 AND (path=$2 OR path LIKE $3 ESCAPE '\\') ORDER BY path FOR UPDATE",
        )
        .bind(project)
        .bind(from)
        .bind(crate::store::like_prefix_pattern(from))
        .fetch_all(&mut *tx)
        .await
        .map_err(map_err)?;
        if sources.is_empty() {
            tx.commit().await.map_err(map_err)?;
            return Ok(0);
        }
        let existing: std::collections::HashSet<String> =
            sqlx::query_scalar("SELECT path FROM project_files WHERE project_id=$1")
                .bind(project)
                .fetch_all(&mut *tx)
                .await
                .map_err(map_err)?
                .into_iter()
                .collect();
        let moving: std::collections::HashSet<String> = sources.iter().cloned().collect();
        let mut moves = Vec::new();
        for src in &sources {
            let dst = if src == from {
                to.to_string()
            } else {
                format!("{}{}", to, &src[from.len()..])
            };
            if existing.contains(&dst) && !moving.contains(&dst) {
                return Err(DbError::Conflict);
            }
            moves.push((src.clone(), dst));
        }
        for (src, dst) in &moves {
            sqlx::query("UPDATE project_files SET path=$1 WHERE project_id=$2 AND path=$3")
                .bind(dst)
                .bind(project)
                .bind(src)
                .execute(&mut *tx)
                .await
                .map_err(map_err)?;
        }
        tx.commit().await.map_err(map_err)?;
        Ok(moves.len() as u64)
    }

    async fn file_refs_copy(&self, src_project: &str, dst_project: &str) -> DbResult<()> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let rows = sqlx::query("SELECT * FROM project_files WHERE project_id=$1 ORDER BY path")
            .bind(src_project)
            .fetch_all(&mut *tx)
            .await
            .map_err(map_err)?
            .into_iter()
            .map(row_project_file)
            .collect::<Vec<_>>();
        for f in rows {
            sqlx::query(
                "INSERT INTO project_files(project_id,path,hash,size,modified,rev) VALUES($1,$2,$3,$4,$5,$6)",
            )
            .bind(dst_project)
            .bind(&f.path)
            .bind(&f.hash)
            .bind(f.size as i64)
            .bind(f.modified)
            .bind(&f.rev)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
            pg_cas_inc(&mut tx, &f.hash, f.size, f.modified)
                .await
                .map_err(map_err)?;
        }
        tx.commit().await.map_err(map_err)
    }

    async fn file_refs_delete_project(&self, project: &str) -> DbResult<()> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let hashes: Vec<String> =
            sqlx::query_scalar("SELECT hash FROM project_files WHERE project_id=$1")
                .bind(project)
                .fetch_all(&mut *tx)
                .await
                .map_err(map_err)?;
        sqlx::query("DELETE FROM project_files WHERE project_id=$1")
            .bind(project)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs() as i64)
            .unwrap_or(0);
        for h in hashes {
            pg_cas_dec(&mut tx, &h, now).await.map_err(map_err)?;
        }
        sqlx::query("DELETE FROM cas_migrated WHERE project_id=$1")
            .bind(project)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        tx.commit().await.map_err(map_err)
    }

    async fn project_file_bytes(&self, project: &str) -> DbResult<u64> {
        sqlx::query_scalar::<_, i64>(
            "SELECT COALESCE(SUM(size),0) FROM project_files WHERE project_id=$1",
        )
        .bind(project)
        .fetch_one(&self.pool)
        .await
        .map(|v| v as u64)
        .map_err(map_err)
    }

    async fn cas_object(&self, hash: &str) -> DbResult<Option<CasObject>> {
        sqlx::query("SELECT * FROM cas_objects WHERE hash=$1")
            .bind(hash)
            .fetch_optional(&self.pool)
            .await
            .map(|r| r.map(row_cas_object))
            .map_err(map_err)
    }

    async fn cas_pin_upload(&self, hash: &str, size: u64, ts: i64) -> DbResult<()> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let row = sqlx::query("SELECT size,state FROM cas_objects WHERE hash=$1 FOR UPDATE")
            .bind(hash)
            .fetch_optional(&mut *tx)
            .await
            .map_err(map_err)?;
        match row {
            None => {
                sqlx::query(
                    "INSERT INTO cas_objects(hash,size,refs,pins,state,created_at,updated_at) VALUES($1,$2,0,1,'missing',$3,$3)",
                )
                .bind(hash)
                .bind(size as i64)
                .bind(ts)
                .execute(&mut *tx)
                .await
                .map_err(map_err)?;
            }
            Some(r)
                if r.get::<i64, _>("size") as u64 == size
                    && r.get::<String, _>("state") != "collecting" =>
            {
                sqlx::query("UPDATE cas_objects SET pins=pins+1,updated_at=$1 WHERE hash=$2")
                    .bind(ts)
                    .bind(hash)
                    .execute(&mut *tx)
                    .await
                    .map_err(map_err)?;
            }
            _ => return Err(DbError::Conflict),
        }
        tx.commit().await.map_err(map_err)
    }

    async fn cas_pin_existing(&self, hash: &str, size: u64, ts: i64) -> DbResult<bool> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let row = sqlx::query("SELECT size,state FROM cas_objects WHERE hash=$1 FOR UPDATE")
            .bind(hash)
            .fetch_optional(&mut *tx)
            .await
            .map_err(map_err)?;
        let hit = match row {
            Some(r)
                if r.get::<i64, _>("size") as u64 == size
                    && r.get::<String, _>("state") == "ready" =>
            {
                true
            }
            Some(r) if r.get::<String, _>("state") == "collecting" => {
                return Err(DbError::Conflict)
            }
            _ => false,
        };
        if hit {
            sqlx::query("UPDATE cas_objects SET pins=pins+1,updated_at=$1 WHERE hash=$2")
                .bind(ts)
                .bind(hash)
                .execute(&mut *tx)
                .await
                .map_err(map_err)?;
        }
        tx.commit().await.map_err(map_err)?;
        Ok(hit)
    }

    async fn cas_unpin(&self, hash: &str, ready: bool, ts: i64) -> DbResult<()> {
        if ready {
            sqlx::query("UPDATE cas_objects SET pins=GREATEST(pins-1,0),state='ready',updated_at=$1 WHERE hash=$2")
        } else {
            sqlx::query("UPDATE cas_objects SET pins=GREATEST(pins-1,0),updated_at=$1 WHERE hash=$2")
        }
        .bind(ts)
        .bind(hash)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn cas_collect_candidates(&self, before: i64, limit: i64) -> DbResult<Vec<CasObject>> {
        sqlx::query(
            "SELECT * FROM cas_objects WHERE refs=0 AND pins=0 AND state IN('ready','collecting') AND updated_at<$1 ORDER BY updated_at LIMIT $2",
        )
        .bind(before)
        .bind(limit)
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_cas_object).collect())
        .map_err(map_err)
    }

    async fn cas_mark_collecting(&self, hash: &str, ts: i64) -> DbResult<bool> {
        sqlx::query(
            "UPDATE cas_objects SET state='collecting',updated_at=$1 WHERE hash=$2 AND refs=0 AND pins=0 AND state='ready'",
        )
        .bind(ts)
        .bind(hash)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected() > 0)
        .map_err(map_err)
    }

    async fn cas_finish_collecting(&self, hash: &str, ts: i64) -> DbResult<()> {
        sqlx::query(
            "UPDATE cas_objects SET state=CASE WHEN refs=0 AND pins=0 THEN 'missing' ELSE 'ready' END,updated_at=$1 WHERE hash=$2 AND state='collecting'",
        )
        .bind(ts)
        .bind(hash)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn cas_reset_pins(&self, before: i64) -> DbResult<u64> {
        sqlx::query("UPDATE cas_objects SET pins=0,updated_at=$1 WHERE pins>0 AND updated_at<$1")
            .bind(before)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected())
            .map_err(map_err)
    }

    async fn cas_proxy_get(&self, original_hash: &str) -> DbResult<Option<CasProxy>> {
        sqlx::query("SELECT * FROM cas_proxies WHERE original_hash=$1")
            .bind(original_hash)
            .fetch_optional(&self.pool)
            .await
            .map(|r| r.map(row_cas_proxy))
            .map_err(map_err)
    }

    async fn cas_proxy_put(
        &self,
        original_hash: &str,
        proxy_hash: &str,
        size: u64,
        ts: i64,
    ) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO cas_proxies(original_hash,proxy_hash,size,created_at) VALUES($1,$2,$3,$4) ON CONFLICT(original_hash) DO UPDATE SET proxy_hash=excluded.proxy_hash,size=excluded.size,created_at=excluded.created_at",
        )
        .bind(original_hash)
        .bind(proxy_hash)
        .bind(size as i64)
        .bind(ts)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn cas_migration_done(&self, project: &str) -> DbResult<bool> {
        sqlx::query("SELECT 1 AS x FROM cas_migrated WHERE project_id=$1")
            .bind(project)
            .fetch_optional(&self.pool)
            .await
            .map(|r| r.is_some())
            .map_err(map_err)
    }

    async fn cas_migration_mark(&self, project: &str, ts: i64) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO cas_migrated(project_id,done_at) VALUES($1,$2) ON CONFLICT(project_id) DO UPDATE SET done_at=excluded.done_at",
        )
        .bind(project)
        .bind(ts)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn progress_template_get(&self, user_id: &str) -> DbResult<Option<String>> {
        sqlx::query_scalar("SELECT body FROM progress_templates WHERE user_id=$1")
            .bind(user_id)
            .fetch_optional(&self.pool)
            .await
            .map_err(map_err)
    }

    async fn progress_template_set(&self, user_id: &str, body: &str, ts: i64) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO progress_templates(user_id,body,updated_at) VALUES($1,$2,$3) ON CONFLICT(user_id) DO UPDATE SET body=excluded.body,updated_at=excluded.updated_at",
        )
        .bind(user_id)
        .bind(body)
        .bind(ts)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn project_progress_get(&self, project_id: &str) -> DbResult<Option<String>> {
        sqlx::query_scalar("SELECT body FROM project_progress WHERE project_id=$1")
            .bind(project_id)
            .fetch_optional(&self.pool)
            .await
            .map_err(map_err)
    }

    async fn project_progress_set(&self, project_id: &str, body: &str, ts: i64) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO project_progress(project_id,body,updated_at) VALUES($1,$2,$3) ON CONFLICT(project_id) DO UPDATE SET body=excluded.body,updated_at=excluded.updated_at",
        )
        .bind(project_id)
        .bind(body)
        .bind(ts)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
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
        sqlx::query(
            "INSERT INTO project_comments(id,project_id,user_id,body,parent_id,created_at) VALUES($1,$2,$3,$4,$5,$6)",
        )
        .bind(id)
        .bind(project)
        .bind(user)
        .bind(body)
        .bind(parent)
        .bind(ts)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn comments_for(&self, project: &str) -> DbResult<Vec<CommentView>> {
        sqlx::query(
            "SELECT c.id,c.project_id,c.user_id,u.username,u.display_name,c.body,c.created_at,c.edited_at,u.avatar,c.parent_id FROM project_comments c JOIN users u ON u.id=c.user_id WHERE c.project_id=$1 ORDER BY c.created_at",
        )
        .bind(project)
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_comment).collect())
        .map_err(map_err)
    }

    async fn comment_by_id(&self, id: &str) -> DbResult<CommentView> {
        sqlx::query(
            "SELECT c.id,c.project_id,c.user_id,u.username,u.display_name,c.body,c.created_at,c.edited_at,u.avatar,c.parent_id FROM project_comments c JOIN users u ON u.id=c.user_id WHERE c.id=$1",
        )
        .bind(id)
        .fetch_one(&self.pool)
        .await
        .map(row_comment)
        .map_err(map_err)
    }

    async fn comment_edit(&self, id: &str, body: &str, ts: i64) -> DbResult<bool> {
        sqlx::query("UPDATE project_comments SET body=$1,edited_at=$2 WHERE id=$3")
            .bind(body)
            .bind(ts)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn comment_delete(&self, id: &str) -> DbResult<bool> {
        sqlx::query(
            "UPDATE project_comments SET parent_id=(SELECT parent_id FROM project_comments WHERE id=$1) WHERE parent_id=$1",
        )
        .bind(id)
        .execute(&self.pool)
        .await
        .map_err(map_err)?;
        sqlx::query("DELETE FROM project_comments WHERE id=$1")
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn comments_delete_project(&self, project: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM project_comments WHERE project_id=$1")
            .bind(project)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn delete_project(&self, id: &str) -> DbResult<()> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let hashes: Vec<String> =
            sqlx::query_scalar("SELECT hash FROM project_files WHERE project_id=$1")
                .bind(id)
                .fetch_all(&mut *tx)
                .await
                .map_err(map_err)?;
        sqlx::query("DELETE FROM project_files WHERE project_id=$1")
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs() as i64)
            .unwrap_or(0);
        for hash in hashes {
            pg_cas_dec(&mut tx, &hash, now).await.map_err(map_err)?;
        }
        for sql in [
            "DELETE FROM cas_migrated WHERE project_id=$1",
            "DELETE FROM projects WHERE id=$1",
            "DELETE FROM locks WHERE project_id=$1",
            "DELETE FROM render_jobs WHERE project_id=$1",
            "DELETE FROM project_progress WHERE project_id=$1",
        ] {
            sqlx::query(sql)
                .bind(id)
                .execute(&mut *tx)
                .await
                .map_err(map_err)?;
        }
        tx.commit().await.map_err(map_err)
    }

    async fn create_folder(&self, f: &Folder) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO folders(id,owner_id,name,created_at,parent_id,pos) VALUES($1,$2,$3,$4,$5,COALESCE((SELECT MAX(pos) FROM folders WHERE owner_id=$6), -1) + 1)",
        )
        .bind(&f.id)
        .bind(&f.owner_id)
        .bind(&f.name)
        .bind(f.created_at)
        .bind(&f.parent_id)
        .bind(&f.owner_id)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn folder_by_id(&self, id: &str) -> DbResult<Folder> {
        sqlx::query("SELECT * FROM folders WHERE id=$1")
            .bind(id)
            .fetch_one(&self.pool)
            .await
            .map(row_folder)
            .map_err(map_err)
    }

    async fn folders_by_owner(&self, owner_id: &str) -> DbResult<Vec<Folder>> {
        sqlx::query("SELECT * FROM folders WHERE owner_id=$1 ORDER BY pos, lower(name)")
            .bind(owner_id)
            .fetch_all(&self.pool)
            .await
            .map(|rows| rows.into_iter().map(row_folder).collect())
            .map_err(map_err)
    }

    async fn rename_folder(&self, id: &str, name: &str) -> DbResult<()> {
        sqlx::query("UPDATE folders SET name=$1 WHERE id=$2")
            .bind(name)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn move_folder(&self, id: &str, parent_id: &str) -> DbResult<()> {
        let owner: String = sqlx::query_scalar("SELECT owner_id FROM folders WHERE id=$1")
            .bind(id)
            .fetch_one(&self.pool)
            .await
            .map_err(map_err)?;
        sqlx::query(
            "UPDATE folders SET parent_id=$1, pos=COALESCE((SELECT MAX(pos) FROM folders WHERE owner_id=$2), -1) + 1 WHERE id=$3",
        )
        .bind(parent_id)
        .bind(owner)
        .bind(id)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn delete_folder(&self, id: &str) -> DbResult<()> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let parent: Option<String> =
            sqlx::query_scalar("SELECT parent_id FROM folders WHERE id=$1")
                .bind(id)
                .fetch_optional(&mut *tx)
                .await
                .map_err(map_err)?;
        let parent = parent.unwrap_or_default();
        sqlx::query("DELETE FROM folders WHERE id=$1")
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        sqlx::query("UPDATE projects SET folder_id=$1 WHERE folder_id=$2")
            .bind(&parent)
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        sqlx::query("UPDATE folders SET parent_id=$1 WHERE parent_id=$2")
            .bind(&parent)
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        tx.commit().await.map_err(map_err)
    }

    async fn reorder_folders(&self, owner_id: &str, ids: &[String]) -> DbResult<()> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        sqlx::query("UPDATE folders SET pos = pos + $1 WHERE owner_id = $2")
            .bind(ids.len() as i64 + 1)
            .bind(owner_id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        let mut pos = 0i64;
        for id in ids {
            let n = sqlx::query("UPDATE folders SET pos = $1 WHERE id = $2 AND owner_id = $3")
                .bind(pos)
                .bind(id)
                .bind(owner_id)
                .execute(&mut *tx)
                .await
                .map_err(map_err)?
                .rows_affected();
            if n == 1 {
                pos += 1;
            }
        }
        tx.commit().await.map_err(map_err)
    }

    async fn lock_get(&self, project_id: &str, kind: &str) -> DbResult<LockInfo> {
        sqlx::query("SELECT holder,label,expires_at FROM locks WHERE project_id=$1 AND kind=$2")
            .bind(project_id)
            .bind(kind)
            .fetch_one(&self.pool)
            .await
            .map(|r| LockInfo {
                holder: r.get("holder"),
                label: r.get("label"),
                expires_at: r.get("expires_at"),
            })
            .map_err(map_err)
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
        let cur = sqlx::query(
            "SELECT holder,label,expires_at FROM locks WHERE project_id=$1 AND kind=$2",
        )
        .bind(project_id)
        .bind(kind)
        .fetch_optional(&self.pool)
        .await
        .map_err(map_err)?;
        if let Some(r) = &cur {
            let ch: String = r.get("holder");
            let ce: i64 = r.get("expires_at");
            if ch != holder && ce > now && !force {
                return Ok(LockOutcome::Held(LockInfo {
                    holder: ch,
                    label: r.get("label"),
                    expires_at: ce,
                }));
            }
        }
        sqlx::query(
            "INSERT INTO locks(project_id,kind,holder,label,expires_at) VALUES($1,$2,$3,$4,$5)
             ON CONFLICT(project_id,kind) DO UPDATE SET holder=excluded.holder,label=excluded.label,expires_at=excluded.expires_at",
        )
        .bind(project_id)
        .bind(kind)
        .bind(holder)
        .bind(label)
        .bind(expires)
        .execute(&self.pool)
        .await
        .map_err(map_err)?;
        Ok(LockOutcome::Acquired(LockInfo {
            holder: holder.to_string(),
            label: label.to_string(),
            expires_at: expires,
        }))
    }

    async fn lock_heartbeat(
        &self,
        project_id: &str,
        kind: &str,
        holder: &str,
        expires: i64,
    ) -> DbResult<bool> {
        sqlx::query("UPDATE locks SET expires_at=$1 WHERE project_id=$2 AND kind=$3 AND holder=$4")
            .bind(expires)
            .bind(project_id)
            .bind(kind)
            .bind(holder)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn lock_release(&self, project_id: &str, kind: &str, holder: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM locks WHERE project_id=$1 AND kind=$2 AND holder=$3")
            .bind(project_id)
            .bind(kind)
            .bind(holder)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn clean_locks(&self, now: i64) -> DbResult<()> {
        sqlx::query("DELETE FROM locks WHERE expires_at<$1")
            .bind(now)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn job_create(&self, j: &RenderJob) -> DbResult<()> {
        let r = sqlx::query(
            "INSERT INTO render_jobs(id,project_id,user_id,status,mode,spec,output_name,progress,error,worker,attempts,lease_until,created_at,finished_at)
             SELECT $1,$2,$3,$4,$5,$6,$7,0,'','',0,0,$8,0
             WHERE NOT EXISTS(
               SELECT 1 FROM render_jobs
               WHERE project_id=$2 AND status IN('queued','running'))",
        )
        .bind(&j.id)
        .bind(&j.project_id)
        .bind(&j.user_id)
        .bind(&j.status)
        .bind(&j.mode)
        .bind(&j.spec)
        .bind(&j.output_name)
        .bind(j.created_at)
        .execute(&self.pool)
        .await
        .map_err(map_err)?;
        if r.rows_affected() == 0 {
            return Err(DbError::Conflict);
        }
        Ok(())
    }

    async fn job_by_id(&self, id: &str) -> DbResult<RenderJob> {
        sqlx::query("SELECT * FROM render_jobs WHERE id=$1")
            .bind(id)
            .fetch_one(&self.pool)
            .await
            .map(|r| row_job(r))
            .map_err(map_err)
    }

    async fn jobs_by_project(
        &self,
        project_id: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<RenderJob>> {
        sqlx::query(
            "SELECT * FROM render_jobs WHERE project_id=$1 ORDER BY created_at DESC LIMIT $2 OFFSET $3",
        )
        .bind(project_id)
        .bind(limit)
        .bind(offset)
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_job).collect())
        .map_err(map_err)
    }

    async fn jobs_by_user(
        &self,
        user_id: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<RenderJob>> {
        sqlx::query(
            "SELECT * FROM render_jobs WHERE user_id=$1 ORDER BY created_at DESC LIMIT $2 OFFSET $3",
        )
        .bind(user_id)
        .bind(limit)
        .bind(offset)
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_job).collect())
        .map_err(map_err)
    }

    async fn job_delete(&self, id: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM render_jobs WHERE id=$1")
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn job_running(&self) -> DbResult<bool> {
        sqlx::query_scalar("SELECT EXISTS(SELECT 1 FROM render_jobs WHERE status='running')")
            .fetch_one(&self.pool)
            .await
            .map_err(map_err)
    }

    async fn job_next_queued(&self) -> DbResult<Option<RenderJob>> {
        sqlx::query("SELECT * FROM render_jobs WHERE status='queued' ORDER BY created_at LIMIT 1")
            .fetch_optional(&self.pool)
            .await
            .map(|r| r.map(row_job))
            .map_err(map_err)
    }

    async fn job_claim(&self, id: &str, worker: &str, lease_until: i64) -> DbResult<bool> {
        sqlx::query(
            "UPDATE render_jobs SET status='running', worker=$1, lease_until=$2, attempts=attempts+1 WHERE id=$3 AND status='queued'",
        )
        .bind(worker)
        .bind(lease_until)
        .bind(id)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected() > 0)
        .map_err(map_err)
    }

    async fn job_progress(
        &self,
        id: &str,
        worker: &str,
        progress: f64,
        lease_until: i64,
        status_text: &str,
    ) -> DbResult<bool> {
        sqlx::query(
            "UPDATE render_jobs SET progress=$1, lease_until=$2, status_text=$3 WHERE id=$4 AND worker=$5 AND status='running'",
        )
        .bind(progress)
        .bind(lease_until)
        .bind(status_text)
        .bind(id)
        .bind(worker)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected() > 0)
        .map_err(map_err)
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
        sqlx::query(
            "UPDATE render_jobs SET status=$1, error=$2, finished_at=$3, output_path=$4, output_id=$5, progress=CASE WHEN $1='done' THEN 1 ELSE progress END WHERE id=$6 AND worker=$7 AND status IN ('queued','running')",
        )
        .bind(status)
        .bind(error)
        .bind(finished_at)
        .bind(output_path)
        .bind(output_id)
        .bind(id)
        .bind(worker)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn job_requeue_stale(&self, now: i64) -> DbResult<u64> {
        sqlx::query(
            "UPDATE render_jobs SET status='queued', worker='' WHERE status='running' AND lease_until>0 AND lease_until<$1 AND attempts<3",
        )
        .bind(now)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected())
        .map_err(map_err)
    }

    async fn job_fail_stale(&self, now: i64) -> DbResult<u64> {
        sqlx::query(
            "UPDATE render_jobs SET status='failed', error='worker lost', finished_at=$1 WHERE status='running' AND lease_until>0 AND lease_until<$1 AND attempts>=3",
        )
        .bind(now)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected())
        .map_err(map_err)
    }

    async fn provider_account_by_id(&self, id: &str) -> DbResult<ProviderAccount> {
        sqlx::query("SELECT * FROM provider_accounts WHERE id=$1")
            .bind(id)
            .fetch_one(&self.pool)
            .await
            .map(row_provider_account)
            .map_err(map_err)
    }

    async fn provider_accounts_for(
        &self,
        user_id: &str,
        provider: &str,
    ) -> DbResult<Vec<ProviderAccount>> {
        sqlx::query(
            "SELECT * FROM provider_accounts WHERE user_id=$1 AND provider=$2 ORDER BY connected_at,id",
        )
        .bind(user_id)
        .bind(provider)
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_provider_account).collect())
        .map_err(map_err)
    }

    async fn provider_account_put(&self, account: &ProviderAccount) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO provider_accounts(id,user_id,provider,access_token_enc,refresh_token_enc,expires_at,scope,external_id,external_title,avatar_url,connected_at,updated_at)
             VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12)
             ON CONFLICT(id) DO UPDATE SET access_token_enc=excluded.access_token_enc,refresh_token_enc=excluded.refresh_token_enc,
               expires_at=excluded.expires_at,scope=excluded.scope,external_id=excluded.external_id,external_title=excluded.external_title,avatar_url=excluded.avatar_url,updated_at=excluded.updated_at",
        )
        .bind(&account.id)
        .bind(&account.user_id)
        .bind(&account.provider)
        .bind(&account.access_token_enc)
        .bind(&account.refresh_token_enc)
        .bind(account.expires_at)
        .bind(&account.scope)
        .bind(&account.external_id)
        .bind(&account.external_title)
        .bind(&account.avatar_url)
        .bind(account.connected_at)
        .bind(account.updated_at)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn provider_account_delete(&self, id: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM provider_accounts WHERE id=$1")
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn youtube_upload_create(&self, upload: &YouTubeUpload) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO youtube_uploads(id,user_id,project_id,render_id,account_id,source_path,title,description,privacy,status,progress,error,upload_url_enc,video_id,attempts,created_at,updated_at,finished_at,show_on_wfm,thumbnail_mime,thumbnail_size,thumbnail_hash,parent_id)
             VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$20,$21,$22,$23)",
        )
        .bind(&upload.id)
        .bind(&upload.user_id)
        .bind(&upload.project_id)
        .bind(&upload.render_id)
        .bind(&upload.account_id)
        .bind(&upload.source_path)
        .bind(&upload.title)
        .bind(&upload.description)
        .bind(&upload.privacy)
        .bind(&upload.status)
        .bind(upload.progress)
        .bind(&upload.error)
        .bind(&upload.upload_url_enc)
        .bind(&upload.video_id)
        .bind(upload.attempts as i32)
        .bind(upload.created_at)
        .bind(upload.updated_at)
        .bind(upload.finished_at)
        .bind(upload.show_on_wfm as i32)
        .bind(&upload.thumbnail_mime)
        .bind(upload.thumbnail_size)
        .bind(&upload.thumbnail_hash)
        .bind(&upload.parent_id)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn youtube_upload_by_id(&self, id: &str) -> DbResult<YouTubeUpload> {
        sqlx::query("SELECT * FROM youtube_uploads WHERE id=$1")
            .bind(id)
            .fetch_one(&self.pool)
            .await
            .map(row_youtube_upload)
            .map_err(map_err)
    }

    async fn youtube_upload_by_video(
        &self,
        account_id: &str,
        video_id: &str,
    ) -> DbResult<YouTubeUpload> {
        sqlx::query("SELECT * FROM youtube_uploads WHERE account_id=$1 AND video_id=$2")
            .bind(account_id)
            .bind(video_id)
            .fetch_one(&self.pool)
            .await
            .map(row_youtube_upload)
            .map_err(map_err)
    }

    async fn youtube_uploads_by_user(
        &self,
        user_id: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<YouTubeUpload>> {
        sqlx::query(
            "SELECT * FROM youtube_uploads WHERE user_id=$1 ORDER BY created_at DESC LIMIT $2 OFFSET $3",
        )
        .bind(user_id)
        .bind(limit)
        .bind(offset)
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_youtube_upload).collect())
        .map_err(map_err)
    }

    async fn youtube_uploads_active(&self) -> DbResult<Vec<YouTubeUpload>> {
        sqlx::query(
            "SELECT * FROM youtube_uploads WHERE status IN ('queued','uploading','processing') ORDER BY created_at",
        )
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_youtube_upload).collect())
        .map_err(map_err)
    }

    async fn youtube_videos_public(
        &self,
        search: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<VideoView>> {
        let needle = crate::store::like_contains_pattern(&search.to_lowercase());
        sqlx::query(
            "SELECT y.*,u.username AS owner_username,u.display_name AS owner_name,u.avatar AS owner_avatar,COALESCE(p.display_name,'') AS project_name
             FROM youtube_uploads y
             JOIN users u ON u.id=y.user_id
             LEFT JOIN projects p ON p.id=y.project_id
             WHERE y.show_on_wfm<>0 AND y.status='published' AND y.video_id<>'' AND y.privacy<>'private'
               AND (lower(y.title) LIKE $1 ESCAPE '!' OR lower(y.description) LIKE $2 ESCAPE '!'
                 OR lower(u.username) LIKE $3 ESCAPE '!' OR lower(u.display_name) LIKE $4 ESCAPE '!'
                 OR lower(p.display_name) LIKE $5 ESCAPE '!')
             ORDER BY y.finished_at DESC,y.created_at DESC LIMIT $6 OFFSET $7",
        )
        .bind(&needle)
        .bind(&needle)
        .bind(&needle)
        .bind(&needle)
        .bind(&needle)
        .bind(limit)
        .bind(offset)
        .fetch_all(&self.pool)
        .await
        .map(|rows| rows.into_iter().map(row_video_view).collect())
        .map_err(map_err)
    }

    async fn youtube_upload_save(&self, upload: &YouTubeUpload) -> DbResult<()> {
        sqlx::query(
            "UPDATE youtube_uploads SET account_id=$1,title=$2,description=$3,privacy=$4,status=$5,progress=$6,error=$7,upload_url_enc=$8,video_id=$9,attempts=$10,updated_at=$11,finished_at=$12,show_on_wfm=$13,thumbnail_mime=$14,thumbnail_size=$15,thumbnail_hash=$16 WHERE id=$17",
        )
        .bind(&upload.account_id)
        .bind(&upload.title)
        .bind(&upload.description)
        .bind(&upload.privacy)
        .bind(&upload.status)
        .bind(upload.progress)
        .bind(&upload.error)
        .bind(&upload.upload_url_enc)
        .bind(&upload.video_id)
        .bind(upload.attempts as i32)
        .bind(upload.updated_at)
        .bind(upload.finished_at)
        .bind(upload.show_on_wfm as i32)
        .bind(&upload.thumbnail_mime)
        .bind(upload.thumbnail_size)
        .bind(&upload.thumbnail_hash)
        .bind(&upload.id)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn youtube_upload_progress(&self, id: &str, progress: f64, ts: i64) -> DbResult<()> {
        sqlx::query(
            "UPDATE youtube_uploads SET progress=$1,updated_at=$2 WHERE id=$3 AND status='uploading'",
        )
        .bind(progress)
        .bind(ts)
        .bind(id)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn node_create(&self, n: &RenderNode, token_hash: &str) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO render_nodes(id,name,token_hash,disabled,created_at,last_seen)
             SELECT $1,$2,$3,0,$4,0 WHERE NOT EXISTS(
               SELECT 1 FROM render_nodes WHERE lower(name)=lower($5))",
        )
        .bind(&n.id)
        .bind(&n.name)
        .bind(token_hash)
        .bind(n.created_at)
        .bind(&n.name)
        .execute(&self.pool)
        .await
        .map_err(map_err)
        .and_then(|r| {
            if r.rows_affected() == 0 {
                Err(DbError::Conflict)
            } else {
                Ok(())
            }
        })
    }

    async fn node_by_token(&self, token_hash: &str) -> DbResult<RenderNode> {
        sqlx::query("SELECT * FROM render_nodes WHERE token_hash=$1 AND disabled=0 AND internal=0")
            .bind(token_hash)
            .fetch_one(&self.pool)
            .await
            .map(|r| row_node(r))
            .map_err(map_err)
    }

    async fn node_by_id(&self, id: &str) -> DbResult<RenderNode> {
        sqlx::query("SELECT * FROM render_nodes WHERE id=$1")
            .bind(id)
            .fetch_one(&self.pool)
            .await
            .map(row_node)
            .map_err(map_err)
    }

    async fn node_list(&self) -> DbResult<Vec<RenderNode>> {
        sqlx::query("SELECT * FROM render_nodes ORDER BY created_at")
            .fetch_all(&self.pool)
            .await
            .map(|rows| rows.into_iter().map(row_node).collect())
            .map_err(map_err)
    }

    async fn node_touch(&self, id: &str, ts: i64) -> DbResult<()> {
        sqlx::query("UPDATE render_nodes SET last_seen=$1, offline_notified=0 WHERE id=$2")
            .bind(ts)
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn node_set_formats(
        &self,
        id: &str,
        formats: &str,
        error: &str,
        ts: i64,
    ) -> DbResult<()> {
        sqlx::query(
            "UPDATE render_nodes SET formats=$1, formats_error=$2, formats_at=$3 WHERE id=$4",
        )
        .bind(formats)
        .bind(error)
        .bind(ts)
        .bind(id)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn node_set_disabled(&self, id: &str, disabled: bool) -> DbResult<()> {
        sqlx::query("UPDATE render_nodes SET disabled=$1, disabled_at=CASE WHEN $1<>0 THEN extract(epoch from now())::bigint ELSE 0 END WHERE id=$2")
            .bind(disabled as i32)
            .bind(id)
            .execute(&self.pool)
            .await
            .map_err(map_err)
            .and_then(|r| {
                if r.rows_affected() == 0 {
                    Err(DbError::NotFound)
                } else {
                    Ok(())
                }
            })
    }

    async fn node_delete(&self, id: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM render_nodes WHERE id=$1 AND internal=0")
            .bind(id)
            .execute(&self.pool)
            .await
            .map_err(map_err)
            .and_then(|r| {
                if r.rows_affected() == 0 {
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
        sqlx::query(
            "INSERT INTO audit(ts,scope,actor_id,actor_name,action,target,detail,lineage) VALUES($1,$2,$3,$4,$5,$6,$7,$8)",
        )
        .bind(ts)
        .bind(scope)
        .bind(actor_id)
        .bind(actor_name)
        .bind(action)
        .bind(target)
        .bind(detail)
        .bind(lineage)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn audit_list(
        &self,
        scope: &str,
        subtree_user_id: Option<&str>,
        f: &AuditFilter,
    ) -> DbResult<Vec<AuditEntry>> {
        let mut sql = "SELECT * FROM audit WHERE scope=$1".to_string();
        let mut n = 1;
        if subtree_user_id.is_some() {
            sql.push_str(&format!(
                " AND (lineage LIKE ${} OR actor_id=${})",
                n + 1,
                n + 2
            ));
            n += 2;
        }
        if !f.action.is_empty() {
            n += 1;
            sql.push_str(&format!(" AND action=${n}"));
        }
        if !f.actor.is_empty() {
            n += 1;
            sql.push_str(&format!(" AND actor_name LIKE ${n}"));
        }
        if f.from > 0 {
            n += 1;
            sql.push_str(&format!(" AND ts>=${n}"));
        }
        if f.to > 0 {
            n += 1;
            sql.push_str(&format!(" AND ts<=${n}"));
        }
        sql.push_str(&format!(
            " ORDER BY id DESC LIMIT ${} OFFSET ${}",
            n + 1,
            n + 2
        ));
        let mut q = sqlx::query(&sql).bind(scope);
        if let Some(uid) = subtree_user_id {
            q = q.bind(format!("%/{uid}/%")).bind(uid);
        }
        if !f.action.is_empty() {
            q = q.bind(&f.action);
        }
        if !f.actor.is_empty() {
            q = q.bind(format!("%{}%", f.actor));
        }
        if f.from > 0 {
            q = q.bind(f.from);
        }
        if f.to > 0 {
            q = q.bind(f.to);
        }
        let rows = q
            .bind(f.limit)
            .bind(f.offset)
            .fetch_all(&self.pool)
            .await
            .map_err(map_err)?;
        Ok(rows.into_iter().map(row_audit).collect())
    }

    async fn audit_purge(&self, before: i64) -> DbResult<()> {
        sqlx::query("DELETE FROM audit WHERE ts<$1")
            .bind(before)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn audit_wipe(&self, scope: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM audit WHERE scope=$1")
            .bind(scope)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn db_size(&self) -> DbResult<Option<u64>> {
        sqlx::query_scalar::<_, i64>("SELECT pg_database_size(current_database())")
            .fetch_one(&self.pool)
            .await
            .map(|n| Some(n as u64))
            .map_err(map_err)
    }

    async fn invite_create(&self, i: &InviteCode) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO invite_codes(id,code_hash,created_by,role,preset_username,preset_name,used_by,used_at,expires_at,revoked,created_at) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)",
        )
        .bind(&i.id)
        .bind(&i.code_hash)
        .bind(&i.created_by)
        .bind(&i.role)
        .bind(&i.preset_username)
        .bind(&i.preset_name)
        .bind(&i.used_by)
        .bind(i.used_at)
        .bind(i.expires_at)
        .bind(i.revoked as i32)
        .bind(i.created_at)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn invite_by_hash(&self, hash: &str) -> DbResult<InviteCode> {
        sqlx::query("SELECT * FROM invite_codes WHERE code_hash=$1")
            .bind(hash)
            .fetch_one(&self.pool)
            .await
            .map(|r| row_invite(r))
            .map_err(map_err)
    }

    async fn invites_by_creator(&self, uid: &str) -> DbResult<Vec<InviteCode>> {
        let rows = sqlx::query(
            "SELECT * FROM invite_codes WHERE created_by=$1 AND revoked=0 ORDER BY created_at DESC",
        )
        .bind(uid)
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)?;
        Ok(rows.into_iter().map(row_invite).collect())
    }

    async fn invite_use(&self, hash: &str, uid: &str, ts: i64) -> DbResult<bool> {
        sqlx::query(
            "UPDATE invite_codes SET used_by=$1, used_at=$2 WHERE code_hash=$3 AND used_by='' AND revoked=0 AND expires_at>$4",
        )
        .bind(uid)
        .bind(ts)
        .bind(hash)
        .bind(ts)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected() > 0)
        .map_err(map_err)
    }

    async fn invite_unuse(&self, hash: &str) -> DbResult<()> {
        sqlx::query("UPDATE invite_codes SET used_by='', used_at=0 WHERE code_hash=$1")
            .bind(hash)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn invite_revoke(&self, id: &str, creator: &str) -> DbResult<bool> {
        sqlx::query("DELETE FROM invite_codes WHERE id=$1 AND created_by=$2 AND used_by=''")
            .bind(id)
            .bind(creator)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn setting_get(&self, k: &str) -> DbResult<Option<String>> {
        sqlx::query_scalar("SELECT v FROM wfm_settings WHERE k=$1")
            .bind(k)
            .fetch_optional(&self.pool)
            .await
            .map_err(map_err)
    }

    async fn setting_set(&self, k: &str, v: &str) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO wfm_settings(k,v) VALUES($1,$2) ON CONFLICT(k) DO UPDATE SET v=excluded.v",
        )
        .bind(k)
        .bind(v)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn share_by(&self, project: &str, invitee: &str) -> DbResult<ProjectShare> {
        sqlx::query(
            "SELECT id,project_id,inviter_id,invitee_id,level,status,created_at,responded_at FROM project_shares WHERE project_id=$1 AND invitee_id=$2",
        )
        .bind(project)
        .bind(invitee)
        .map(row_share)
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn share_upsert(&self, sh: &ProjectShare) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO project_shares(id,project_id,inviter_id,invitee_id,level,status,created_at,responded_at) VALUES($1,$2,$3,$4,$5,$6,$7,$8) ON CONFLICT(project_id,invitee_id) DO UPDATE SET inviter_id=excluded.inviter_id,level=excluded.level,status=excluded.status,created_at=excluded.created_at,responded_at=excluded.responded_at",
        )
        .bind(&sh.id)
        .bind(&sh.project_id)
        .bind(&sh.inviter_id)
        .bind(&sh.invitee_id)
        .bind(&sh.level)
        .bind(&sh.status)
        .bind(sh.created_at)
        .bind(sh.responded_at)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn shares_by_project(&self, project: &str) -> DbResult<Vec<ShareView>> {
        sqlx::query(&format!(
            "{SHARE_VIEW_SELECT} WHERE s.project_id=$1 ORDER BY s.created_at DESC"
        ))
        .bind(project)
        .map(row_share_view)
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn shares_for_user(&self, invitee: &str) -> DbResult<Vec<ShareView>> {
        sqlx::query(&format!(
            "{SHARE_VIEW_SELECT} WHERE s.invitee_id=$1 AND s.status!='declined' ORDER BY s.created_at DESC"
        ))
        .bind(invitee)
        .map(row_share_view)
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn share_respond(
        &self,
        id: &str,
        invitee: &str,
        status: &str,
        ts: i64,
    ) -> DbResult<bool> {
        sqlx::query(
            "UPDATE project_shares SET status=$1, responded_at=$2 WHERE id=$3 AND invitee_id=$4 AND status='pending'",
        )
        .bind(status)
        .bind(ts)
        .bind(id)
        .bind(invitee)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected() > 0)
        .map_err(map_err)
    }

    async fn share_set_level(&self, id: &str, project: &str, level: &str) -> DbResult<bool> {
        sqlx::query("UPDATE project_shares SET level=$1 WHERE id=$2 AND project_id=$3")
            .bind(level)
            .bind(id)
            .bind(project)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn share_delete(&self, id: &str, project: &str) -> DbResult<bool> {
        sqlx::query("DELETE FROM project_shares WHERE id=$1 AND project_id=$2")
            .bind(id)
            .bind(project)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn shares_delete_project(&self, project: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM project_shares WHERE project_id=$1")
            .bind(project)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn auto_shares_list(&self, owner: &str) -> DbResult<Vec<AutoShareView>> {
        sqlx::query(
            "SELECT a.id,a.invitee_id,u.username AS invitee_username,u.display_name AS invitee_name,o.username AS owner_username,o.display_name AS owner_name,a.level,a.status,a.created_at FROM auto_shares a JOIN users u ON u.id=a.invitee_id JOIN users o ON o.id=a.owner_id WHERE a.owner_id=$1 ORDER BY a.created_at DESC",
        )
        .bind(owner)
        .map(row_auto_share_view)
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn auto_shares_for_invitee(&self, invitee: &str) -> DbResult<Vec<AutoShareView>> {
        sqlx::query(
            "SELECT a.id,a.invitee_id,u.username AS invitee_username,u.display_name AS invitee_name,o.username AS owner_username,o.display_name AS owner_name,a.level,a.status,a.created_at FROM auto_shares a JOIN users u ON u.id=a.invitee_id JOIN users o ON o.id=a.owner_id WHERE a.invitee_id=$1 ORDER BY a.created_at DESC",
        )
        .bind(invitee)
        .map(row_auto_share_view)
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn auto_share_upsert(&self, owner: &str, invitee: &str, level: &str) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO auto_shares(id,owner_id,invitee_id,level,status,created_at) VALUES($1,$2,$3,$4,'pending',$5) ON CONFLICT(owner_id,invitee_id) DO UPDATE SET level=excluded.level,status='pending'",
        )
        .bind(crate::model::new_id())
        .bind(owner)
        .bind(invitee)
        .bind(level)
        .bind(crate::auth::AppState::now())
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn auto_share_by_id(&self, id: &str) -> DbResult<AutoShare> {
        sqlx::query(
            "SELECT id,owner_id,invitee_id,level,status,created_at FROM auto_shares WHERE id=$1",
        )
        .bind(id)
        .map(row_auto_share)
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn auto_share_respond(&self, id: &str, invitee: &str, status: &str) -> DbResult<bool> {
        sqlx::query(
            "UPDATE auto_shares SET status=$1 WHERE id=$2 AND invitee_id=$3 AND status='pending'",
        )
        .bind(status)
        .bind(id)
        .bind(invitee)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected() > 0)
        .map_err(map_err)
    }

    async fn auto_share_delete_any(&self, id: &str, user: &str) -> DbResult<bool> {
        sqlx::query("DELETE FROM auto_shares WHERE id=$1 AND (owner_id=$2 OR invitee_id=$2)")
            .bind(id)
            .bind(user)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn auto_shares_all(&self) -> DbResult<Vec<AutoShare>> {
        sqlx::query("SELECT id,owner_id,invitee_id,level,status,created_at FROM auto_shares")
            .map(row_auto_share)
            .fetch_all(&self.pool)
            .await
            .map_err(map_err)
    }

    async fn share_leave(&self, id: &str, invitee: &str) -> DbResult<bool> {
        sqlx::query(
            "DELETE FROM project_shares WHERE id=$1 AND invitee_id=$2 AND status!='declined'",
        )
        .bind(id)
        .bind(invitee)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected() > 0)
        .map_err(map_err)
    }

    async fn announcement_create(&self, a: &Announcement) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO announcements(id,author_id,title,body,comments_enabled,reactions_enabled,created_at,edited_at) VALUES($1,$2,$3,$4,$5,$6,$7,$8)",
        )
        .bind(&a.id)
        .bind(&a.author_id)
        .bind(&a.title)
        .bind(&a.body)
        .bind(a.comments_enabled as i64)
        .bind(a.reactions_enabled as i64)
        .bind(a.created_at)
        .bind(a.edited_at)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn announcement_by_id(&self, id: &str) -> DbResult<Announcement> {
        sqlx::query(
            "SELECT id,author_id,title,body,comments_enabled,reactions_enabled,created_at,edited_at FROM announcements WHERE id=$1",
        )
        .bind(id)
        .map(row_announcement)
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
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
        sqlx::query(
            "UPDATE announcements SET title=$1,body=$2,comments_enabled=$3,reactions_enabled=$4,edited_at=$5 WHERE id=$6",
        )
        .bind(title)
        .bind(body)
        .bind(comments as i64)
        .bind(reactions as i64)
        .bind(ts)
        .bind(id)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected() > 0)
        .map_err(map_err)
    }

    async fn announcement_delete(&self, id: &str) -> DbResult<bool> {
        sqlx::query("DELETE FROM announcement_reactions WHERE announcement_id=$1")
            .bind(id)
            .execute(&self.pool)
            .await
            .map_err(map_err)?;
        sqlx::query("DELETE FROM announcement_comments WHERE announcement_id=$1")
            .bind(id)
            .execute(&self.pool)
            .await
            .map_err(map_err)?;
        sqlx::query("DELETE FROM announcements WHERE id=$1")
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn announcements_list(
        &self,
        viewer: &str,
        before: i64,
        limit: i64,
    ) -> DbResult<Vec<AnnouncementView>> {
        let before = if before <= 0 { i64::MAX } else { before };
        let rows = sqlx::query(
            "SELECT a.id,a.author_id,u.username AS author_username,u.display_name AS author_name,a.title,a.body,a.comments_enabled,a.reactions_enabled,a.created_at,a.edited_at,(SELECT COUNT(*) FROM announcement_comments c WHERE c.announcement_id=a.id) AS comment_count FROM announcements a JOIN users u ON u.id=a.author_id WHERE a.created_at<$1 ORDER BY a.created_at DESC LIMIT $2",
        )
        .bind(before)
        .bind(limit)
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)?;
        let mut out = Vec::with_capacity(rows.len());
        for r in rows {
            let aid: String = r.get("id");
            let reactions = sqlx::query(
                "SELECT emoji,COUNT(*) AS n,BOOL_OR(user_id=$2) AS mine FROM announcement_reactions WHERE announcement_id=$1 GROUP BY emoji ORDER BY MIN(created_at)",
            )
            .bind(&aid)
            .bind(viewer)
            .map(|rr: sqlx::postgres::PgRow| ReactionCount {
                emoji: rr.get("emoji"),
                count: rr.get("n"),
                mine: rr.get("mine"),
            })
            .fetch_all(&self.pool)
            .await
            .map_err(map_err)?;
            out.push(AnnouncementView {
                id: aid,
                author_id: r.get("author_id"),
                author_username: r.get("author_username"),
                author_name: r.get("author_name"),
                title: r.get("title"),
                body: r.get("body"),
                comments_enabled: r.get::<i64, _>("comments_enabled") != 0,
                reactions_enabled: r.get::<i64, _>("reactions_enabled") != 0,
                reactions,
                comment_count: r.get("comment_count"),
                created_at: r.get("created_at"),
                edited_at: r.get("edited_at"),
            });
        }
        Ok(out)
    }

    async fn announcement_react(
        &self,
        aid: &str,
        user: &str,
        emoji: &str,
        ts: i64,
    ) -> DbResult<bool> {
        let n = sqlx::query(
            "DELETE FROM announcement_reactions WHERE announcement_id=$1 AND user_id=$2 AND emoji=$3",
        )
        .bind(aid)
        .bind(user)
        .bind(emoji)
        .execute(&self.pool)
        .await
        .map_err(map_err)?
        .rows_affected();
        if n > 0 {
            return Ok(false);
        }
        sqlx::query(
            "INSERT INTO announcement_reactions(announcement_id,user_id,emoji,created_at) VALUES($1,$2,$3,$4)",
        )
        .bind(aid)
        .bind(user)
        .bind(emoji)
        .bind(ts)
        .execute(&self.pool)
        .await
        .map(|_| true)
        .map_err(map_err)
    }

    async fn ann_comments(
        &self,
        aid: &str,
        before: i64,
        limit: i64,
    ) -> DbResult<Vec<AnnouncementComment>> {
        let before = if before <= 0 { i64::MAX } else { before };
        sqlx::query(
            "SELECT c.id,c.announcement_id,c.author_id,u.username AS author_username,u.display_name AS author_name,c.body,c.created_at,c.edited_at FROM announcement_comments c JOIN users u ON u.id=c.author_id WHERE c.announcement_id=$1 AND c.created_at<$2 ORDER BY c.created_at DESC LIMIT $3",
        )
        .bind(aid)
        .bind(before)
        .bind(limit)
        .map(row_ann_comment)
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn ann_comment_by_id(&self, id: &str) -> DbResult<AnnouncementComment> {
        sqlx::query(
            "SELECT c.id,c.announcement_id,c.author_id,u.username AS author_username,u.display_name AS author_name,c.body,c.created_at,c.edited_at FROM announcement_comments c JOIN users u ON u.id=c.author_id WHERE c.id=$1",
        )
        .bind(id)
        .map(row_ann_comment)
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn ann_comment_add(&self, cm: &AnnouncementComment) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO announcement_comments(id,announcement_id,author_id,body,created_at,edited_at) VALUES($1,$2,$3,$4,$5,$6)",
        )
        .bind(&cm.id)
        .bind(&cm.announcement_id)
        .bind(&cm.author_id)
        .bind(&cm.body)
        .bind(cm.created_at)
        .bind(cm.edited_at)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn ann_comment_update(
        &self,
        id: &str,
        author: &str,
        body: &str,
        ts: i64,
    ) -> DbResult<bool> {
        sqlx::query(
            "UPDATE announcement_comments SET body=$1,edited_at=$2 WHERE id=$3 AND author_id=$4",
        )
        .bind(body)
        .bind(ts)
        .bind(id)
        .bind(author)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected() > 0)
        .map_err(map_err)
    }

    async fn ann_comment_delete(&self, id: &str) -> DbResult<bool> {
        sqlx::query("DELETE FROM announcement_comments WHERE id=$1")
            .bind(id)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn user_ids_all(&self) -> DbResult<Vec<String>> {
        sqlx::query("SELECT id FROM users WHERE disabled=0")
            .map(|r: sqlx::postgres::PgRow| r.get("id"))
            .fetch_all(&self.pool)
            .await
            .map_err(map_err)
    }

    async fn share_by_id(&self, id: &str) -> DbResult<ProjectShare> {
        sqlx::query(
            "SELECT id,project_id,inviter_id,invitee_id,level,status,created_at,responded_at FROM project_shares WHERE id=$1",
        )
        .bind(id)
        .map(row_share)
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn create_assignment(&self, a: &Assignment, copies: &[AssignmentCopy]) -> DbResult<()> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        sqlx::query(
            "INSERT INTO assignments(id,project_id,teacher_id,allow_withdraw,max_submissions,due_at,hidden,locked,created_at) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9)",
        )
        .bind(&a.id)
        .bind(&a.project_id)
        .bind(&a.teacher_id)
        .bind(a.allow_withdraw as i32)
        .bind(a.max_submissions)
        .bind(a.due_at)
        .bind(a.hidden as i32)
        .bind(a.locked as i32)
        .bind(a.created_at)
        .execute(&mut *tx)
        .await
        .map_err(map_err)?;
        for cp in copies {
            sqlx::query(
                "INSERT INTO assignment_copies(project_id,assignment_id,student_id,submissions) VALUES($1,$2,$3,0)",
            )
            .bind(&cp.project_id)
            .bind(&cp.assignment_id)
            .bind(&cp.student_id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        }
        tx.commit().await.map_err(map_err)
    }

    async fn assignment(&self, id: &str) -> DbResult<Assignment> {
        sqlx::query(&format!(
            "SELECT {ASSIGNMENT_COLS} FROM assignments WHERE id=$1"
        ))
        .bind(id)
        .map(|r| row_assignment(&r))
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn assignment_for_source(&self, project: &str) -> DbResult<Assignment> {
        sqlx::query(&format!(
            "SELECT {ASSIGNMENT_COLS} FROM assignments WHERE project_id=$1 ORDER BY created_at DESC"
        ))
        .bind(project)
        .map(|r| row_assignment(&r))
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn assignment_for_project(
        &self,
        project: &str,
    ) -> DbResult<Option<(Assignment, AssignmentCopy)>> {
        sqlx::query(
            "SELECT a.id,a.project_id,a.teacher_id,a.allow_withdraw,a.max_submissions,a.due_at,a.hidden,a.locked,a.created_at,c.project_id AS c_project_id,c.assignment_id,c.student_id,c.submissions FROM assignment_copies c JOIN assignments a ON a.id=c.assignment_id WHERE c.project_id=$1",
        )
        .bind(project)
        .map(|r: sqlx::postgres::PgRow| {
            let a = row_assignment(&r);
            let c = AssignmentCopy {
                project_id: r.get("c_project_id"),
                assignment_id: r.get("assignment_id"),
                student_id: r.get("student_id"),
                submissions: r.get("submissions"),
            };
            (a, c)
        })
        .fetch_optional(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn submissions(&self, assignment: &str) -> DbResult<Vec<SubmissionView>> {
        sqlx::query(
            "SELECT c.project_id,p.display_name AS proj_name,c.student_id,u.username,u.display_name AS student_name,p.status,p.submitted_at,c.submissions,a.due_at FROM assignment_copies c JOIN projects p ON p.id=c.project_id JOIN users u ON u.id=c.student_id JOIN assignments a ON a.id=c.assignment_id WHERE c.assignment_id=$1 ORDER BY u.username",
        )
        .bind(assignment)
        .map(|r: sqlx::postgres::PgRow| {
            let submitted_at: i64 = r.get("submitted_at");
            let due_at: i64 = r.get("due_at");
            SubmissionView {
                project_id: r.get("project_id"),
                project_name: r.get("proj_name"),
                student_id: r.get("student_id"),
                student_username: r.get("username"),
                student_name: r.get("student_name"),
                status: r.get("status"),
                submitted_at,
                submissions: r.get("submissions"),
                late: due_at > 0 && submitted_at > due_at,
            }
        })
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn assignments_for_student(&self, student: &str) -> DbResult<Vec<MyAssignment>> {
        sqlx::query(
            "SELECT a.id,a.project_id AS a_project_id,a.teacher_id,a.allow_withdraw,a.max_submissions,a.due_at,a.hidden,a.locked,a.created_at,c.project_id,c.assignment_id,c.student_id,c.submissions,p.display_name AS proj_name,p.status,COALESCE(NULLIF(u.display_name,''),u.username) AS teacher_name FROM assignment_copies c JOIN assignments a ON a.id=c.assignment_id JOIN projects p ON p.id=c.project_id JOIN users u ON u.id=a.teacher_id WHERE c.student_id=$1 AND a.hidden=0 ORDER BY a.created_at DESC",
        )
        .bind(student)
        .map(|r: sqlx::postgres::PgRow| {
            MyAssignment {
                assignment: Assignment {
                    id: r.get("id"),
                    project_id: r.get("a_project_id"),
                    teacher_id: r.get("teacher_id"),
                    allow_withdraw: r.get::<i32, _>("allow_withdraw") != 0,
                    max_submissions: r.get("max_submissions"),
                    due_at: r.get("due_at"),
                    hidden: r.get::<i32, _>("hidden") != 0,
                    locked: r.get::<i32, _>("locked") != 0,
                    created_at: r.get("created_at"),
                },
                copy: row_copy(&r),
                project_name: r.get("proj_name"),
                teacher_name: r.get("teacher_name"),
                status: r.get("status"),
            }
        })
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn hidden_assignment_projects(&self, student: &str) -> DbResult<Vec<String>> {
        sqlx::query(
            "SELECT c.project_id FROM assignment_copies c JOIN assignments a ON a.id=c.assignment_id WHERE c.student_id=$1 AND a.hidden<>0",
        )
        .bind(student)
        .map(|r: sqlx::postgres::PgRow| r.get("project_id"))
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn update_assignment(&self, a: &Assignment) -> DbResult<()> {
        sqlx::query(
            "UPDATE assignments SET allow_withdraw=$1,max_submissions=$2,due_at=$3,hidden=$4,locked=$5 WHERE id=$6",
        )
        .bind(a.allow_withdraw as i32)
        .bind(a.max_submissions)
        .bind(a.due_at)
        .bind(a.hidden as i32)
        .bind(a.locked as i32)
        .bind(&a.id)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn delete_assignment(&self, id: &str) -> DbResult<()> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        sqlx::query("DELETE FROM assignment_copies WHERE assignment_id=$1")
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        sqlx::query("DELETE FROM assignments WHERE id=$1")
            .bind(id)
            .execute(&mut *tx)
            .await
            .map_err(map_err)?;
        tx.commit().await.map_err(map_err)
    }

    async fn bump_submissions(&self, project: &str) -> DbResult<()> {
        sqlx::query("UPDATE assignment_copies SET submissions=submissions+1 WHERE project_id=$1")
            .bind(project)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn notify(&self, user: &str, kind: &str, payload: &str, ts: i64) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO notifications(id,user_id,kind,payload,read_at,created_at) VALUES($1,$2,$3,$4,0,$5)",
        )
        .bind(crate::model::new_id())
        .bind(user)
        .bind(kind)
        .bind(payload)
        .bind(ts)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn notifications_for(
        &self,
        user: &str,
        before: i64,
        limit: i64,
    ) -> DbResult<Vec<Notification>> {
        let before = if before <= 0 { i64::MAX } else { before };
        sqlx::query(
            "SELECT id,kind,payload,read_at,created_at FROM notifications WHERE user_id=$1 AND created_at<$2 ORDER BY created_at DESC, id DESC LIMIT $3",
        )
        .bind(user)
        .bind(before)
        .bind(limit)
        .map(row_notification)
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn notifications_unread(&self, user: &str) -> DbResult<i64> {
        sqlx::query_scalar("SELECT COUNT(*) FROM notifications WHERE user_id=$1 AND read_at=0")
            .bind(user)
            .fetch_one(&self.pool)
            .await
            .map_err(map_err)
    }

    async fn notification_read(&self, user: &str, id: &str, ts: i64) -> DbResult<bool> {
        sqlx::query("UPDATE notifications SET read_at=$1 WHERE id=$2 AND user_id=$3 AND read_at=0")
            .bind(ts)
            .bind(id)
            .bind(user)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn notification_unread(&self, user: &str, id: &str) -> DbResult<bool> {
        sqlx::query("UPDATE notifications SET read_at=0 WHERE id=$1 AND user_id=$2 AND read_at>0")
            .bind(id)
            .bind(user)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn notifications_read_all(&self, user: &str, ts: i64) -> DbResult<()> {
        sqlx::query("UPDATE notifications SET read_at=$1 WHERE user_id=$2 AND read_at=0")
            .bind(ts)
            .bind(user)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn notification_delete(&self, user: &str, id: &str) -> DbResult<bool> {
        sqlx::query("DELETE FROM notifications WHERE id=$1 AND user_id=$2")
            .bind(id)
            .bind(user)
            .execute(&self.pool)
            .await
            .map(|r| r.rows_affected() > 0)
            .map_err(map_err)
    }

    async fn notifications_delete_all(&self, user: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM notifications WHERE user_id=$1")
            .bind(user)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn notifications_purge(&self, read_before: i64, drop_before: i64) -> DbResult<()> {
        sqlx::query("DELETE FROM notifications WHERE (read_at>0 AND read_at<$1) OR created_at<$2")
            .bind(read_before)
            .bind(drop_before)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }

    async fn staff_ids(&self) -> DbResult<Vec<String>> {
        sqlx::query_scalar("SELECT id FROM users WHERE role>=3 AND disabled=0")
            .fetch_all(&self.pool)
            .await
            .map_err(map_err)
    }

    async fn nodes_newly_offline(&self, stale_before: i64) -> DbResult<Vec<RenderNode>> {
        let mut tx = self.pool.begin().await.map_err(map_err)?;
        let nodes = sqlx::query(
            "SELECT id,name,disabled,created_at,last_seen,internal,disabled_at,formats,formats_error,formats_at FROM render_nodes WHERE disabled=0 AND internal=0 AND last_seen>0 AND last_seen<$1 AND offline_notified=0 FOR UPDATE SKIP LOCKED",
        )
        .bind(stale_before)
        .map(row_node)
        .fetch_all(&mut *tx)
        .await
        .map_err(map_err)?;
        for n in &nodes {
            sqlx::query("UPDATE render_nodes SET offline_notified=1 WHERE id=$1")
                .bind(&n.id)
                .execute(&mut *tx)
                .await
                .map_err(map_err)?;
        }
        tx.commit().await.map_err(map_err)?;
        Ok(nodes)
    }

    async fn link_create(&self, l: &ProjectLink) -> DbResult<()> {
        sqlx::query(
            "INSERT INTO project_links(id,token_hash,project_id,scope,created_by,created_at,expires_at,revoked) VALUES($1,$2,$3,$4,$5,$6,$7,$8)",
        )
        .bind(&l.id)
        .bind(&l.token_hash)
        .bind(&l.project_id)
        .bind(&l.scope)
        .bind(&l.created_by)
        .bind(l.created_at)
        .bind(l.expires_at)
        .bind(l.revoked as i32)
        .execute(&self.pool)
        .await
        .map(|_| ())
        .map_err(map_err)
    }

    async fn link_by_hash(&self, hash: &str) -> DbResult<ProjectLink> {
        sqlx::query(
            "SELECT id,token_hash,project_id,scope,created_by,created_at,expires_at,revoked FROM project_links WHERE token_hash=$1",
        )
        .bind(hash)
        .map(row_link)
        .fetch_one(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn links_by_project(&self, project: &str) -> DbResult<Vec<ProjectLink>> {
        sqlx::query(
            "SELECT id,token_hash,project_id,scope,created_by,created_at,expires_at,revoked FROM project_links WHERE project_id=$1 ORDER BY created_at DESC",
        )
        .bind(project)
        .map(row_link)
        .fetch_all(&self.pool)
        .await
        .map_err(map_err)
    }

    async fn link_revoke(&self, id: &str, project: &str) -> DbResult<bool> {
        sqlx::query(
            "UPDATE project_links SET revoked=1 WHERE id=$1 AND project_id=$2 AND revoked=0",
        )
        .bind(id)
        .bind(project)
        .execute(&self.pool)
        .await
        .map(|r| r.rows_affected() > 0)
        .map_err(map_err)
    }

    async fn links_delete_project(&self, project: &str) -> DbResult<()> {
        sqlx::query("DELETE FROM project_links WHERE project_id=$1")
            .bind(project)
            .execute(&self.pool)
            .await
            .map(|_| ())
            .map_err(map_err)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    static PG_TEST_LOCK: tokio::sync::Mutex<()> = tokio::sync::Mutex::const_new(());

    // Only runs when WFM_TEST_PG points at a real Postgres (CI service).
    #[tokio::test]
    async fn migrations_and_case_insensitive_users() {
        let url = match std::env::var("WFM_TEST_PG") {
            Ok(u) if !u.is_empty() => u,
            _ => return,
        };
        let _guard = PG_TEST_LOCK.lock().await;
        let db = connect(&url).await.unwrap();
        // Migrations are idempotent; a second connect must succeed.
        connect(&url).await.unwrap();

        let suffix = &crate::model::new_id()[..8];
        let user = |name: &str| User {
            id: crate::model::new_id(),
            username: name.into(),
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
        let mixed = format!("Stu{suffix}");
        let lower = mixed.to_lowercase();
        db.create_user(&user(&mixed), "h").await.unwrap();
        // Lookups are case-insensitive like sqlite COLLATE NOCASE.
        let (found, _) = db.user_by_name(&lower).await.unwrap();
        assert_eq!(found.username, mixed);
        // So is uniqueness.
        assert!(db.create_user(&user(&lower), "h").await.is_err());

        let internal = db.node_by_id(crate::model::INTERNAL_NODE_ID).await.unwrap();
        assert!(internal.internal);
        assert!(internal.disabled);

        // Render node names are unique case-insensitively.
        let node = |name: &str| RenderNode {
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
        };
        let nname = format!("Node{suffix}");
        db.node_create(&node(&nname), "h1").await.unwrap();
        let dup = db.node_create(&node(&nname.to_lowercase()), "h2").await;
        assert!(matches!(dup, Err(DbError::Conflict)));
    }

    #[tokio::test]
    async fn node_formats_roundtrip() {
        let url = match std::env::var("WFM_TEST_PG") {
            Ok(u) if !u.is_empty() => u,
            _ => return,
        };
        let _guard = PG_TEST_LOCK.lock().await;
        let db = connect(&url).await.unwrap();
        let suffix = &crate::model::new_id()[..8];
        let n = RenderNode {
            id: crate::model::new_id(),
            name: format!("Formats{suffix}"),
            disabled: false,
            disabled_at: 0,
            created_at: 1,
            last_seen: 0,
            internal: false,
            formats: vec![],
            formats_error: String::new(),
            formats_at: 0,
        };
        db.node_create(&n, "h").await.unwrap();
        db.node_set_formats(
            &n.id,
            r#"[{"id":"prores","label":"Apple ProRes","extension":"mov","video":true,"audio":true,"imageSequence":false,"available":false}]"#,
            "probe failed",
            123,
        )
        .await
        .unwrap();
        let saved = db.node_by_id(&n.id).await.unwrap();
        assert_eq!(saved.formats.len(), 1);
        assert_eq!(saved.formats[0].id, "prores");
        assert_eq!(saved.formats[0].extension, "mov");
        assert!(!saved.formats[0].available);
        assert_eq!(saved.formats_error, "probe failed");
        assert_eq!(saved.formats_at, 123);
    }

    #[tokio::test]
    async fn progress_bodies_roundtrip_and_clean_up() {
        let url = match std::env::var("WFM_TEST_PG") {
            Ok(u) if !u.is_empty() => u,
            _ => return,
        };
        let _guard = PG_TEST_LOCK.lock().await;
        let db = connect(&url).await.unwrap();
        let suffix = &crate::model::new_id()[..8];
        let user_id = format!("progress-u-{suffix}");
        let project_id = format!("progress-p-{suffix}");
        db.progress_template_set(&user_id, "{\"items\":[]}", 1)
            .await
            .unwrap();
        assert_eq!(
            db.progress_template_get(&user_id).await.unwrap().as_deref(),
            Some("{\"items\":[]}")
        );
        db.progress_template_set(&user_id, "{\"items\":[1]}", 2)
            .await
            .unwrap();
        assert_eq!(
            db.progress_template_get(&user_id).await.unwrap().as_deref(),
            Some("{\"items\":[1]}")
        );

        let p = Project {
            id: project_id.clone(),
            owner_id: user_id.clone(),
            name: "p".into(),
            display_name: "p".into(),
            dir: format!("d-{suffix}"),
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
        db.project_progress_set(&project_id, "{\"items\":[]}", 3)
            .await
            .unwrap();
        assert!(db
            .project_progress_get(&project_id)
            .await
            .unwrap()
            .is_some());
        db.delete_project(&project_id).await.unwrap();
        assert!(db
            .project_progress_get(&project_id)
            .await
            .unwrap()
            .is_none());

        let u = User {
            id: user_id.clone(),
            username: user_id.clone(),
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
        db.delete_user(&user_id).await.unwrap();
        assert!(db.progress_template_get(&user_id).await.unwrap().is_none());
    }

    #[tokio::test]
    async fn media_tokens_survive_outside_process_memory() {
        let url = match std::env::var("WFM_TEST_PG") {
            Ok(u) if !u.is_empty() => u,
            _ => return,
        };
        let _guard = PG_TEST_LOCK.lock().await;
        let db = connect(&url).await.unwrap();
        let token = format!("media-{}", crate::model::new_id());
        db.create_media_token(&token, "user", "project", 20)
            .await
            .unwrap();
        assert_eq!(
            db.media_token_project(&token, 10).await.unwrap(),
            ("user".into(), "project".into())
        );
        assert!(db.media_token_project(&token, 21).await.is_err());
    }

    #[tokio::test]
    async fn foreign_projects_visible_splits_students_and_shares() {
        let url = match std::env::var("WFM_TEST_PG") {
            Ok(u) if !u.is_empty() => u,
            _ => return,
        };
        let _guard = PG_TEST_LOCK.lock().await;
        let db = connect(&url).await.unwrap();
        let suffix = &crate::model::new_id()[..8];
        let id = |n: &str| format!("{n}-{suffix}");
        let teacher_id = id("teacher");
        let root_id = id("root");
        let user = |n: &str, role: Role, lineage: String| User {
            id: id(n),
            username: id(n),
            display_name: n.into(),
            role,
            role_name: role.as_str().into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage,
            created_at: 1,
            last_login: 0,
        };
        let teacher = user("teacher", Role::Teacher, format!("/{root_id}/"));
        let student = user(
            "student",
            Role::Student,
            format!("/{root_id}/{teacher_id}/"),
        );
        let outsider = user("outsider", Role::Student, format!("/{root_id}/other/"));
        let mut owner = user("owner", Role::Owner, "/".into());
        owner.id = root_id.clone();
        for u in [&teacher, &student, &outsider] {
            db.create_user(u, "h").await.unwrap();
        }
        let project = |n: &str, owner: &User| Project {
            id: id(n),
            owner_id: owner.id.clone(),
            name: n.into(),
            display_name: n.into(),
            dir: id("dir"),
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
        let student_project = project("student-project", &student);
        let shared_project = project("shared-project", &outsider);
        db.create_project(&student_project).await.unwrap();
        db.create_project(&shared_project).await.unwrap();
        db.share_upsert(&ProjectShare {
            id: id("share"),
            project_id: shared_project.id.clone(),
            inviter_id: outsider.id.clone(),
            invitee_id: teacher.id.clone(),
            level: "view".into(),
            status: "accepted".into(),
            created_at: 1,
            responded_at: 1,
        })
        .await
        .unwrap();
        let rows = db.foreign_projects_visible(&teacher).await.unwrap();
        let student_row = rows
            .iter()
            .find(|r| r.project.id == student_project.id)
            .unwrap();
        assert_eq!(student_row.relationship, "student");
        assert!(student_row.in_subtree);
        assert_eq!(student_row.share_level, "");
        let shared_row = rows
            .iter()
            .find(|r| r.project.id == shared_project.id)
            .unwrap();
        assert_eq!(shared_row.relationship, "shared");
        assert!(!shared_row.in_subtree);
        assert_eq!(shared_row.share_level, "view");
        let owner_rows = db.foreign_projects_visible(&owner).await.unwrap();
        assert!(!owner_rows
            .iter()
            .any(|r| r.project.id == student_project.id));

        let source_project = project("source-project", &teacher);
        db.create_project(&source_project).await.unwrap();
        let assignment = Assignment {
            id: id("assignment"),
            project_id: source_project.id.clone(),
            teacher_id: teacher.id.clone(),
            allow_withdraw: true,
            max_submissions: 0,
            due_at: 5,
            hidden: false,
            locked: false,
            created_at: 1,
        };
        let copy = AssignmentCopy {
            project_id: student_project.id.clone(),
            assignment_id: assignment.id.clone(),
            student_id: student.id.clone(),
            submissions: 1,
        };
        db.create_assignment(&assignment, &[copy]).await.unwrap();
        db.set_project_status(&student_project.id, "submitted", 10, "")
            .await
            .unwrap();
        db.set_project_submission_export(&student_project.id, "Exports/turned-in.mp4")
            .await
            .unwrap();
        let turned_in = db.turned_in_review(&teacher).await.unwrap();
        let turned_in = turned_in
            .iter()
            .find(|r| r.project_id == student_project.id)
            .unwrap();
        assert_eq!(turned_in.assignment_name, "source-project");
        assert_eq!(turned_in.export_path, "Exports/turned-in.mp4");
        assert!(turned_in.late);

        db.set_project_final(&student_project.id, "final", 11, "Exports/final.mp4", "")
            .await
            .unwrap();
        let final_cuts = db.final_cut_review(&teacher).await.unwrap();
        let final_cut = final_cuts
            .iter()
            .find(|r| r.project_id == student_project.id)
            .unwrap();
        assert_eq!(final_cut.final_state, "final");
        assert_eq!(final_cut.export_path, "Exports/final.mp4");
    }

    #[tokio::test]
    async fn folder_hierarchy_moves_and_delete_reparents() {
        let url = match std::env::var("WFM_TEST_PG") {
            Ok(u) if !u.is_empty() => u,
            _ => return,
        };
        let _guard = PG_TEST_LOCK.lock().await;
        let db = connect(&url).await.unwrap();
        let suffix = &crate::model::new_id()[..8];
        let id = |n: &str| format!("{n}-{suffix}");
        let folder = |n: &str, parent: String| Folder {
            id: id(n),
            owner_id: id("owner"),
            name: n.into(),
            parent_id: parent,
            created_at: 1,
        };
        db.create_folder(&folder("root", String::new()))
            .await
            .unwrap();
        db.create_folder(&folder("child", id("root")))
            .await
            .unwrap();
        assert_eq!(
            db.folder_by_id(&id("child")).await.unwrap().parent_id,
            id("root")
        );
        db.move_folder(&id("child"), "").await.unwrap();
        assert_eq!(db.folder_by_id(&id("child")).await.unwrap().parent_id, "");
        db.move_folder(&id("child"), &id("root")).await.unwrap();
        assert_eq!(
            db.folder_by_id(&id("child")).await.unwrap().parent_id,
            id("root")
        );

        let p = Project {
            id: id("project"),
            owner_id: id("owner"),
            name: "p".into(),
            display_name: "p".into(),
            dir: id("dir"),
            folder_id: id("child"),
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
        db.delete_folder(&id("root")).await.unwrap();
        assert_eq!(db.folder_by_id(&id("child")).await.unwrap().parent_id, "");
        assert_eq!(
            db.project_by_id(&p.id).await.unwrap().folder_id,
            id("child")
        );
    }

    #[tokio::test]
    async fn cas_reference_counts_are_transactional() {
        let url = match std::env::var("WFM_TEST_PG") {
            Ok(u) if !u.is_empty() => u,
            _ => return,
        };
        let _guard = PG_TEST_LOCK.lock().await;
        let db = connect(&url).await.unwrap();
        let suffix = &crate::model::new_id()[..8];
        let id = |n: &str| format!("{n}-{suffix}");
        let owner = User {
            id: id("owner"),
            username: id("owner"),
            display_name: "o".into(),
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
        db.create_user(&owner, "h").await.unwrap();
        let project = Project {
            id: id("p"),
            owner_id: owner.id.clone(),
            name: "p".into(),
            display_name: "p".into(),
            dir: id("d"),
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
        db.create_project(&project).await.unwrap();
        db.file_ref_put(&project.id, "Raw/a.mp4", "h1", 10, 1, "r1", false)
            .await
            .unwrap();
        db.file_ref_put(&project.id, "Raw/b.mp4", "h1", 10, 1, "r2", false)
            .await
            .unwrap();
        assert_eq!(db.cas_object("h1").await.unwrap().unwrap().refs, 2);
        db.file_ref_put(&project.id, "Raw/b.mp4", "h2", 12, 2, "r3", false)
            .await
            .unwrap();
        assert_eq!(db.cas_object("h1").await.unwrap().unwrap().refs, 1);
        db.file_ref_put(&project.id, "Raw/a%/one.mp4", "h3", 10, 1, "r4", false)
            .await
            .unwrap();
        db.file_ref_put(&project.id, "Raw/aX/two.mp4", "h4", 10, 1, "r5", false)
            .await
            .unwrap();
        let escaped = db
            .file_ref_delete_prefix(&project.id, "Raw/a%")
            .await
            .unwrap();
        assert_eq!(escaped.len(), 1);
        assert_eq!(escaped[0].path, "Raw/a%/one.mp4");
        assert!(db
            .file_ref(&project.id, "Raw/aX/two.mp4")
            .await
            .unwrap()
            .is_some());
        let removed = db.file_ref_delete_prefix(&project.id, "Raw").await.unwrap();
        assert_eq!(removed.len(), 3);
        assert_eq!(db.cas_object("h1").await.unwrap().unwrap().refs, 0);
        assert_eq!(db.cas_object("h2").await.unwrap().unwrap().refs, 0);
    }

    #[tokio::test]
    async fn teacher_cascade_tracks_provenance_and_sessions() {
        let url = match std::env::var("WFM_TEST_PG") {
            Ok(u) if !u.is_empty() => u,
            _ => return,
        };
        let _guard = PG_TEST_LOCK.lock().await;
        let db = connect(&url).await.unwrap();
        let suffix = &crate::model::new_id()[..8];
        let id = |n: &str| format!("{n}-{suffix}");
        let user = |n: &str, role: Role, lineage: String, class_id: String| User {
            id: id(n),
            username: id(n),
            display_name: "n".into(),
            role,
            role_name: role.as_str().into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id,
            lineage,
            created_at: 1,
            last_login: 0,
        };
        let teacher = id("t");
        let other = id("ot");
        db.create_user(&user("t", Role::Teacher, "/o/".into(), String::new()), "h")
            .await
            .unwrap();
        db.create_user(&user("ot", Role::Teacher, "/o/".into(), String::new()), "h")
            .await
            .unwrap();
        for (cid, owner) in [(id("c1"), teacher.clone()), (id("c2"), other.clone())] {
            db.create_class(&Class {
                id: cid,
                owner_id: owner,
                name: "c".into(),
                unmanaged: false,
                members: 0,
                teachers: 0,
                created_at: 1,
            })
            .await
            .unwrap();
        }
        db.class_teacher_add(&id("c2"), &teacher, 1).await.unwrap();
        db.create_user(
            &user(
                "tree",
                Role::Student,
                format!("/o/{teacher}/"),
                String::new(),
            ),
            "h",
        )
        .await
        .unwrap();
        db.create_user(
            &user("class", Role::Student, "/o/ot/".into(), id("c1")),
            "h",
        )
        .await
        .unwrap();
        db.create_user(&user("co", Role::Student, "/o/ot/".into(), id("c2")), "h")
            .await
            .unwrap();
        db.create_user(
            &user(
                "ind",
                Role::Student,
                format!("/o/{teacher}/"),
                String::new(),
            ),
            "h",
        )
        .await
        .unwrap();
        db.create_user(
            &user(
                "peer",
                Role::Teacher,
                format!("/o/{teacher}/"),
                String::new(),
            ),
            "h",
        )
        .await
        .unwrap();
        db.set_user_disabled(&id("ind"), true).await.unwrap();
        for (token, uid) in [
            (id("ts"), id("tree")),
            (id("cs"), id("class")),
            (id("tt"), teacher.clone()),
        ] {
            db.create_session(&token, &uid, "c", 99, "", "")
                .await
                .unwrap();
        }

        assert_eq!(db.teacher_cascade_count(&teacher, true).await.unwrap(), 3);
        let changed = db.set_teacher_disabled(&teacher, true, true).await.unwrap();
        assert_eq!(changed.len(), 3);
        for n in ["tree", "class", "co"] {
            assert!(db.user_by_id(&id(n)).await.unwrap().disabled);
        }
        assert!(db.user_by_id(&id("ind")).await.unwrap().disabled);
        assert!(!db.user_by_id(&id("peer")).await.unwrap().disabled);
        assert!(db.session_user(&id("ts"), 1).await.is_err());
        assert!(db.session_user(&id("cs"), 1).await.is_err());
        assert!(db.session_user(&id("tt"), 1).await.is_err());
        assert_eq!(db.teacher_cascade_count(&teacher, false).await.unwrap(), 3);
        let changed = db
            .set_teacher_disabled(&teacher, false, true)
            .await
            .unwrap();
        assert_eq!(changed.len(), 3);
        for n in ["tree", "class", "co"] {
            assert!(!db.user_by_id(&id(n)).await.unwrap().disabled);
        }
        assert!(db.user_by_id(&id("ind")).await.unwrap().disabled);
        assert!(!db.user_by_id(&id("peer")).await.unwrap().disabled);
    }
    #[tokio::test]
    async fn youtube_rows_roundtrip_and_delete_with_user() {
        let url = match std::env::var("WFM_TEST_PG") {
            Ok(u) if !u.is_empty() => u,
            _ => return,
        };
        let _guard = PG_TEST_LOCK.lock().await;
        let db = connect(&url).await.unwrap();
        let suffix = &crate::model::new_id()[..8];
        let user_id = format!("youtube-u-{suffix}");
        let upload_id = format!("youtube-y-{suffix}");
        let user = User {
            id: user_id.clone(),
            username: user_id.clone(),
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
        db.create_user(&user, "h").await.unwrap();
        db.provider_account_put(&crate::model::ProviderAccount {
            user_id: user_id.clone(),
            id: format!("account-{suffix}"),
            provider: crate::youtube::KIND.into(),
            access_token_enc: "enc-access".into(),
            refresh_token_enc: "enc-refresh".into(),
            expires_at: 1,
            scope: "scope".into(),
            external_id: String::new(),
            external_title: String::new(),
            avatar_url: "https://example.test/a.jpg".into(),
            connected_at: 1,
            updated_at: 1,
        })
        .await
        .unwrap();
        assert_eq!(
            db.provider_accounts_for(&user_id, crate::youtube::KIND)
                .await
                .unwrap()[0]
                .refresh_token_enc,
            "enc-refresh"
        );
        assert_eq!(
            db.provider_accounts_for(&user_id, crate::youtube::KIND)
                .await
                .unwrap()[0]
                .avatar_url,
            "https://example.test/a.jpg"
        );
        db.youtube_upload_create(&YouTubeUpload {
            id: upload_id.clone(),
            user_id: user_id.clone(),
            project_id: "p".into(),
            render_id: "r".into(),
            account_id: format!("account-{suffix}"),
            parent_id: "parent-1".into(),
            source_path: "Exports/a.mp4".into(),
            title: "a".into(),
            description: String::new(),
            privacy: "private".into(),
            show_on_wfm: false,
            status: "queued".into(),
            progress: 0.0,
            error: String::new(),
            upload_url_enc: "encrypted-session".into(),
            video_id: String::new(),
            thumbnail_mime: "image/png".into(),
            thumbnail_size: 8,
            thumbnail_hash: "hash-a".into(),
            attempts: 0,
            created_at: 1,
            updated_at: 1,
            finished_at: 0,
        })
        .await
        .unwrap();
        assert!(db
            .youtube_uploads_active()
            .await
            .unwrap()
            .iter()
            .any(|u| u.id == upload_id));
        let mut upload = db.youtube_upload_by_id(&upload_id).await.unwrap();
        assert_eq!(upload.thumbnail_mime, "image/png");
        assert_eq!(upload.thumbnail_size, 8);
        assert_eq!(upload.thumbnail_hash, "hash-a");
        assert_eq!(upload.parent_id, "parent-1");
        upload.status = "uploading".into();
        upload.thumbnail_mime = "image/jpeg".into();
        upload.thumbnail_size = 12;
        upload.thumbnail_hash = "hash-b".into();
        let public_title = format!("renamed-{suffix}");
        upload.title = public_title.clone();
        upload.description = "new description".into();
        upload.privacy = "unlisted".into();
        upload.show_on_wfm = true;
        db.youtube_upload_save(&upload).await.unwrap();
        let saved = db.youtube_upload_by_id(&upload_id).await.unwrap();
        assert_eq!(saved.title, public_title);
        assert_eq!(saved.thumbnail_mime, "image/jpeg");
        assert_eq!(saved.thumbnail_size, 12);
        assert_eq!(saved.thumbnail_hash, "hash-b");
        assert_eq!(saved.description, "new description");
        assert_eq!(saved.privacy, "unlisted");
        assert!(saved.show_on_wfm);
        db.youtube_upload_progress(&upload_id, 0.5, 2)
            .await
            .unwrap();
        assert_eq!(
            db.youtube_upload_by_id(&upload_id).await.unwrap().progress,
            0.5
        );
        upload.progress = 1.0;
        upload.status = "published".into();
        upload.video_id = "video-1".into();
        upload.finished_at = 3;
        db.youtube_upload_save(&upload).await.unwrap();
        assert_eq!(
            db.youtube_upload_by_video(&format!("account-{suffix}"), "video-1")
                .await
                .unwrap()
                .id,
            upload_id
        );
        let videos = db
            .youtube_videos_public(&public_title, 0, 10)
            .await
            .unwrap();
        assert_eq!(videos.len(), 1);
        assert!(videos.iter().any(|v| v.upload.id == upload_id
            && v.owner_username == user_id
            && v.project_name.is_empty()));
        db.delete_user(&user_id).await.unwrap();
        assert!(db
            .provider_accounts_for(&user_id, crate::youtube::KIND)
            .await
            .unwrap()
            .is_empty());
        assert!(db
            .youtube_uploads_by_user(&user_id, 0, 10)
            .await
            .unwrap()
            .is_empty());
    }
}
