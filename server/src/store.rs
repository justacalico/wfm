#[cfg(feature = "postgres")]
pub mod postgres;
pub mod sqlite;

use std::fmt;
use std::sync::Arc;

use async_trait::async_trait;
use rust_embed::RustEmbed;

use crate::model::*;

#[derive(Debug)]
pub enum DbError {
    NotFound,
    Conflict,
    Other(String),
}

impl fmt::Display for DbError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            DbError::NotFound => write!(f, "not found"),
            DbError::Conflict => write!(f, "conflict"),
            DbError::Other(m) => write!(f, "{m}"),
        }
    }
}

impl std::error::Error for DbError {}

impl From<tokio_rusqlite::Error> for DbError {
    fn from(e: tokio_rusqlite::Error) -> Self {
        DbError::Other(e.to_string())
    }
}

pub type DbResult<T> = Result<T, DbError>;

/// Escape user-controlled text for a SQL LIKE pattern using backslash as the
/// escape character, then append the prefix wildcard.
pub fn like_prefix_pattern(prefix: &str) -> String {
    let mut out = String::with_capacity(prefix.len() + 2);
    for c in prefix.chars() {
        if matches!(c, '\\' | '%' | '_') {
            out.push('\\');
        }
        out.push(c);
    }
    out.push('/');
    out.push('%');
    out
}

pub fn like_contains_pattern(value: &str) -> String {
    let mut out = String::with_capacity(value.len() + 2);
    out.push('%');
    for c in value.chars() {
        if matches!(c, '\\' | '%' | '_' | '!') {
            out.push('!');
        }
        out.push(c);
    }
    out.push('%');
    out
}

pub enum LockOutcome {
    Acquired(LockInfo),
    Held(LockInfo),
}

/// Filters for audit_list: empty action/actor and zero from/to mean unfiltered.
#[derive(Default)]
pub struct AuditFilter {
    pub action: String,
    pub actor: String,
    pub from: i64,
    pub to: i64,
    pub limit: i64,
    pub offset: i64,
}

/// Storage backend contract. SQLite is bundled and default; Postgres is
/// available with `--features postgres`. Adding another engine means
/// implementing this trait and registering it in `connect`.
#[async_trait]
pub trait Db: Send + Sync {
    // users
    async fn user_by_id(&self, id: &str) -> DbResult<User>;
    async fn user_by_name(&self, name: &str) -> DbResult<(User, String)>;
    async fn create_user(&self, u: &User, pass_hash: &str) -> DbResult<()>;
    async fn create_owner(&self, u: &User, pass_hash: &str) -> DbResult<bool>;
    async fn set_password(&self, id: &str, pass_hash: &str) -> DbResult<()>;
    async fn update_user(&self, u: &User) -> DbResult<()>;
    async fn set_user_avatar(&self, id: &str, key: &str) -> DbResult<()>;
    async fn set_user_disabled(&self, id: &str, disabled: bool) -> DbResult<()>;
    async fn teacher_cascade_count(&self, teacher_id: &str, disabled: bool) -> DbResult<i64>;
    async fn set_teacher_disabled(
        &self,
        teacher_id: &str,
        disabled: bool,
        cascade: bool,
    ) -> DbResult<Vec<User>>;
    async fn delete_user(&self, id: &str) -> DbResult<()>;
    async fn touch_login(&self, id: &str, ts: i64) -> DbResult<()>;
    async fn owner_count(&self) -> DbResult<i64>;
    /// Accounts the actor may administrate: their lower-rank subtree plus, for
    /// staff, members of classes they own or co-teach.
    async fn managed_users(&self, actor: &User) -> DbResult<Vec<User>>;
    /// The users `actor` may see for sharing: their subtree, their ancestry,
    /// classmates in the same class (students only), and staff linked by a
    /// co-taught class. `model::can_see` in SQL form.
    async fn visible_users(&self, actor: &User) -> DbResult<Vec<User>>;

    // classes
    /// Classes the actor may use: their own, classes they co-teach, classes
    /// owned by users in their subtree, and the class they themselves sit in.
    async fn classes_for(&self, actor: &User) -> DbResult<Vec<Class>>;
    async fn class_by_id(&self, id: &str) -> DbResult<Class>;
    async fn create_class(&self, c: &Class) -> DbResult<()>;
    async fn rename_class(&self, id: &str, name: &str) -> DbResult<bool>;
    /// Deletes a non-unmanaged class and moves its members to `fallback`.
    async fn delete_class(&self, id: &str, fallback: &str) -> DbResult<()>;
    /// The owner's unmanaged class, created on first use.
    async fn unmanaged_class(&self, owner: &User) -> DbResult<Class>;

    // co-teachers: staff attached to a class by its owner for co-teaching
    /// Co-teacher accounts attached to the class.
    async fn class_teachers(&self, class_id: &str) -> DbResult<Vec<User>>;
    async fn class_teacher_add(&self, class_id: &str, teacher_id: &str, ts: i64) -> DbResult<()>;
    async fn class_teacher_remove(&self, class_id: &str, teacher_id: &str) -> DbResult<bool>;
    /// Drop every co-teacher link for the account (demotion or deletion).
    async fn class_teacher_purge(&self, teacher_id: &str) -> DbResult<()>;
    /// Whether the actor co-teaches the class; ownership alone does not count.
    async fn co_teaches(&self, class_id: &str, teacher_id: &str) -> DbResult<bool>;
    /// Whether the actor teaches (owns or co-teaches) a class `target` sits in.
    async fn teaches_member(&self, actor: &User, target: &User) -> DbResult<bool>;
    /// Whether the two users share a class at least one of them teaches:
    /// co-teachers see their class's members and each other.
    async fn shares_taught_class(&self, a: &User, b: &User) -> DbResult<bool>;

    // sessions
    async fn create_session(
        &self,
        token_hash: &str,
        user_id: &str,
        csrf: &str,
        expires: i64,
        ip: &str,
        ua: &str,
    ) -> DbResult<()>;
    async fn session_user(&self, token_hash: &str, now: i64) -> DbResult<(String, String)>;
    async fn create_media_token(
        &self,
        token_hash: &str,
        user_id: &str,
        project_id: &str,
        expires: i64,
    ) -> DbResult<()>;
    async fn media_token_project(&self, token_hash: &str, now: i64) -> DbResult<(String, String)>;
    async fn delete_session(&self, token_hash: &str) -> DbResult<()>;
    async fn delete_user_sessions(&self, user_id: &str) -> DbResult<()>;
    async fn list_sessions(&self, user_id: &str) -> DbResult<Vec<SessionInfo>>;
    async fn delete_user_session(&self, user_id: &str, token_hash: &str) -> DbResult<()>;
    async fn delete_user_sessions_except(&self, user_id: &str, token_hash: &str) -> DbResult<()>;
    async fn clean_sessions(&self, now: i64) -> DbResult<()>;

    // projects
    async fn create_project(&self, p: &Project) -> DbResult<()>;
    async fn project_by_id(&self, id: &str) -> DbResult<Project>;
    async fn projects_by_owner(&self, owner_id: &str) -> DbResult<Vec<Project>>;
    async fn foreign_projects_visible(&self, actor: &User) -> DbResult<Vec<ForeignProject>>;
    async fn user_in_subtree(&self, actor: &User, user_id: &str) -> DbResult<bool>;
    async fn set_project_owner(&self, id: &str, owner_id: &str) -> DbResult<()>;
    async fn update_project(&self, id: &str, display_name: &str, folder_id: &str) -> DbResult<()>;
    async fn delete_project(&self, id: &str) -> DbResult<()>;
    async fn touch_project(&self, id: &str, ts: i64) -> DbResult<()>;
    async fn set_project_pinned(&self, id: &str, pinned: bool) -> DbResult<()>;
    async fn set_project_template(&self, id: &str, template: bool) -> DbResult<()>;
    async fn set_project_status(
        &self,
        id: &str,
        status: &str,
        submitted_at: i64,
        reviewed_by: &str,
    ) -> DbResult<()>;
    async fn set_project_submit_allowed(&self, id: &str, allowed: bool) -> DbResult<()>;
    async fn set_project_submission_export(&self, id: &str, path: &str) -> DbResult<()>;
    async fn set_project_final(
        &self,
        id: &str,
        state: &str,
        at: i64,
        export_path: &str,
        reviewed_by: &str,
    ) -> DbResult<()>;
    async fn turned_in_review(&self, actor: &User) -> DbResult<Vec<TurnedInReview>>;
    async fn final_cut_review(&self, actor: &User) -> DbResult<Vec<FinalCutReview>>;

    // content-addressed project files
    async fn file_ref(&self, project: &str, path: &str) -> DbResult<Option<ProjectFile>>;
    async fn file_refs_project(&self, project: &str) -> DbResult<Vec<ProjectFile>>;
    async fn file_refs_hash_owner(&self, owner: &str, hash: &str) -> DbResult<i64>;
    async fn file_ref_put(
        &self,
        project: &str,
        path: &str,
        hash: &str,
        size: u64,
        modified: i64,
        rev: &str,
        unpin: bool,
    ) -> DbResult<()>;
    async fn file_ref_insert_missing(
        &self,
        project: &str,
        path: &str,
        hash: &str,
        size: u64,
        modified: i64,
        rev: &str,
    ) -> DbResult<bool>;
    async fn file_ref_delete(&self, project: &str, path: &str) -> DbResult<Option<ProjectFile>>;
    async fn file_ref_delete_prefix(&self, project: &str, path: &str)
        -> DbResult<Vec<ProjectFile>>;
    async fn file_ref_move_prefix(&self, project: &str, from: &str, to: &str) -> DbResult<u64>;
    async fn file_refs_copy(&self, src_project: &str, dst_project: &str) -> DbResult<()>;
    async fn file_refs_delete_project(&self, project: &str) -> DbResult<()>;
    async fn project_file_bytes(&self, project: &str) -> DbResult<u64>;

    // canonical object reference counts and upload pins
    async fn cas_object(&self, hash: &str) -> DbResult<Option<CasObject>>;
    async fn cas_pin_upload(&self, hash: &str, size: u64, ts: i64) -> DbResult<()>;
    async fn cas_pin_existing(&self, hash: &str, size: u64, ts: i64) -> DbResult<bool>;
    async fn cas_unpin(&self, hash: &str, ready: bool, ts: i64) -> DbResult<()>;
    async fn cas_collect_candidates(&self, before: i64, limit: i64) -> DbResult<Vec<CasObject>>;
    async fn cas_mark_collecting(&self, hash: &str, ts: i64) -> DbResult<bool>;
    async fn cas_finish_collecting(&self, hash: &str, ts: i64) -> DbResult<()>;
    async fn cas_reset_pins(&self, before: i64) -> DbResult<u64>;

    // derived proxy cache shared by identical originals
    async fn cas_proxy_get(&self, original_hash: &str) -> DbResult<Option<CasProxy>>;
    async fn cas_proxy_put(
        &self,
        original_hash: &str,
        proxy_hash: &str,
        size: u64,
        ts: i64,
    ) -> DbResult<()>;

    async fn cas_migration_done(&self, project: &str) -> DbResult<bool>;
    async fn cas_migration_mark(&self, project: &str, ts: i64) -> DbResult<()>;

    // progress checklists
    async fn progress_template_get(&self, user_id: &str) -> DbResult<Option<String>>;
    async fn progress_template_set(&self, user_id: &str, body: &str, ts: i64) -> DbResult<()>;
    async fn project_progress_get(&self, project_id: &str) -> DbResult<Option<String>>;
    async fn project_progress_set(&self, project_id: &str, body: &str, ts: i64) -> DbResult<()>;

    // comments
    async fn comment_add(
        &self,
        id: &str,
        project: &str,
        user: &str,
        body: &str,
        parent: &str,
        ts: i64,
    ) -> DbResult<()>;
    async fn comments_for(&self, project: &str) -> DbResult<Vec<CommentView>>;
    async fn comment_by_id(&self, id: &str) -> DbResult<CommentView>;
    async fn comment_edit(&self, id: &str, body: &str, ts: i64) -> DbResult<bool>;
    async fn comment_delete(&self, id: &str) -> DbResult<bool>;
    async fn comments_delete_project(&self, project: &str) -> DbResult<()>;

    // project folders
    async fn create_folder(&self, f: &Folder) -> DbResult<()>;
    async fn folder_by_id(&self, id: &str) -> DbResult<Folder>;
    async fn folders_by_owner(&self, owner_id: &str) -> DbResult<Vec<Folder>>;
    async fn rename_folder(&self, id: &str, name: &str) -> DbResult<()>;
    async fn move_folder(&self, id: &str, parent_id: &str) -> DbResult<()>;
    async fn delete_folder(&self, id: &str) -> DbResult<()>;
    async fn reorder_folders(&self, owner_id: &str, ids: &[String]) -> DbResult<()>;

    // locks
    #[allow(dead_code)]
    async fn lock_get(&self, project_id: &str, kind: &str) -> DbResult<LockInfo>;
    async fn lock_acquire(
        &self,
        project_id: &str,
        kind: &str,
        holder: &str,
        label: &str,
        expires: i64,
        now: i64,
        force: bool,
    ) -> DbResult<LockOutcome>;
    async fn lock_heartbeat(
        &self,
        project_id: &str,
        kind: &str,
        holder: &str,
        expires: i64,
    ) -> DbResult<bool>;
    async fn lock_release(&self, project_id: &str, kind: &str, holder: &str) -> DbResult<()>;
    async fn clean_locks(&self, now: i64) -> DbResult<()>;

    // render jobs
    async fn job_create(&self, j: &RenderJob) -> DbResult<()>;
    async fn job_by_id(&self, id: &str) -> DbResult<RenderJob>;
    async fn jobs_by_project(
        &self,
        project_id: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<RenderJob>>;
    async fn jobs_by_user(
        &self,
        user_id: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<RenderJob>>;
    async fn job_delete(&self, id: &str) -> DbResult<()>;
    async fn job_running(&self) -> DbResult<bool>;
    async fn job_next_queued(&self) -> DbResult<Option<RenderJob>>;
    async fn job_claim(&self, id: &str, worker: &str, lease_until: i64) -> DbResult<bool>;
    /// Returns false when the job is no longer `running` under `worker`, so a
    /// stale claimant can tell its lease was lost.
    async fn job_progress(
        &self,
        id: &str,
        worker: &str,
        progress: f64,
        lease_until: i64,
        status_text: &str,
    ) -> DbResult<bool>;
    /// Only applies while the job is still `queued`/`running` and claimed by
    /// `worker`; a requeued or finished job ignores stale completions.
    async fn job_finish(
        &self,
        id: &str,
        worker: &str,
        status: &str,
        error: &str,
        finished_at: i64,
        output_path: &str,
        output_id: &str,
    ) -> DbResult<()>;
    async fn job_requeue_stale(&self, now: i64) -> DbResult<u64>;
    async fn job_fail_stale(&self, now: i64) -> DbResult<u64>;

    // provider account links and YouTube uploads
    async fn provider_account_by_id(&self, id: &str) -> DbResult<ProviderAccount>;
    async fn provider_accounts_for(
        &self,
        user_id: &str,
        provider: &str,
    ) -> DbResult<Vec<ProviderAccount>>;
    async fn provider_account_put(&self, account: &ProviderAccount) -> DbResult<()>;
    async fn provider_account_delete(&self, id: &str) -> DbResult<()>;
    async fn youtube_upload_create(&self, upload: &YouTubeUpload) -> DbResult<()>;
    async fn youtube_upload_by_id(&self, id: &str) -> DbResult<YouTubeUpload>;
    async fn youtube_upload_by_video(
        &self,
        account_id: &str,
        video_id: &str,
    ) -> DbResult<YouTubeUpload>;
    async fn youtube_uploads_by_user(
        &self,
        user_id: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<YouTubeUpload>>;
    async fn youtube_uploads_active(&self) -> DbResult<Vec<YouTubeUpload>>;
    async fn youtube_videos_public(
        &self,
        search: &str,
        offset: i64,
        limit: i64,
    ) -> DbResult<Vec<VideoView>>;
    async fn youtube_upload_save(&self, upload: &YouTubeUpload) -> DbResult<()>;
    async fn youtube_upload_progress(&self, id: &str, progress: f64, ts: i64) -> DbResult<()>;

    // render nodes
    async fn node_create(&self, n: &RenderNode, token_hash: &str) -> DbResult<()>;
    async fn node_by_token(&self, token_hash: &str) -> DbResult<RenderNode>;
    async fn node_by_id(&self, id: &str) -> DbResult<RenderNode>;
    async fn node_list(&self) -> DbResult<Vec<RenderNode>>;
    async fn node_touch(&self, id: &str, ts: i64) -> DbResult<()>;
    async fn node_set_formats(&self, id: &str, formats: &str, error: &str, ts: i64)
        -> DbResult<()>;
    async fn node_set_disabled(&self, id: &str, disabled: bool) -> DbResult<()>;
    async fn node_delete(&self, id: &str) -> DbResult<()>;

    // audit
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
    ) -> DbResult<()>;
    async fn audit_list(
        &self,
        scope: &str,
        subtree_user_id: Option<&str>,
        f: &AuditFilter,
    ) -> DbResult<Vec<AuditEntry>>;
    async fn audit_purge(&self, before: i64) -> DbResult<()>;
    async fn audit_wipe(&self, scope: &str) -> DbResult<()>;
    async fn db_size(&self) -> DbResult<Option<u64>>;

    // invite codes
    async fn invite_create(&self, i: &InviteCode) -> DbResult<()>;
    async fn invite_by_hash(&self, hash: &str) -> DbResult<InviteCode>;
    async fn invites_by_creator(&self, uid: &str) -> DbResult<Vec<InviteCode>>;
    /// Atomically claim a code that is unused, unrevoked and unexpired.
    async fn invite_use(&self, hash: &str, uid: &str, ts: i64) -> DbResult<bool>;
    async fn invite_unuse(&self, hash: &str) -> DbResult<()>;
    async fn invite_revoke(&self, id: &str, creator: &str) -> DbResult<bool>;
    async fn share_by(&self, project: &str, invitee: &str) -> DbResult<ProjectShare>;
    async fn share_upsert(&self, s: &ProjectShare) -> DbResult<()>;
    async fn shares_by_project(&self, project: &str) -> DbResult<Vec<ShareView>>;
    async fn shares_for_user(&self, invitee: &str) -> DbResult<Vec<ShareView>>;
    async fn share_respond(&self, id: &str, invitee: &str, status: &str, ts: i64)
        -> DbResult<bool>;
    async fn share_set_level(&self, id: &str, project: &str, level: &str) -> DbResult<bool>;
    async fn share_delete(&self, id: &str, project: &str) -> DbResult<bool>;
    async fn shares_delete_project(&self, project: &str) -> DbResult<()>;
    async fn auto_shares_list(&self, owner: &str) -> DbResult<Vec<AutoShareView>>;
    async fn auto_shares_for_invitee(&self, invitee: &str) -> DbResult<Vec<AutoShareView>>;
    async fn auto_share_upsert(&self, owner: &str, invitee: &str, level: &str) -> DbResult<()>;
    async fn auto_share_by_id(&self, id: &str) -> DbResult<AutoShare>;
    async fn auto_share_respond(&self, id: &str, invitee: &str, status: &str) -> DbResult<bool>;
    async fn auto_share_delete_any(&self, id: &str, user: &str) -> DbResult<bool>;
    async fn auto_shares_all(&self) -> DbResult<Vec<AutoShare>>;
    async fn share_by_id(&self, id: &str) -> DbResult<ProjectShare>;
    async fn share_leave(&self, id: &str, invitee: &str) -> DbResult<bool>;

    // announcements
    async fn announcement_create(&self, a: &Announcement) -> DbResult<()>;
    async fn announcement_by_id(&self, id: &str) -> DbResult<Announcement>;
    async fn announcement_update(
        &self,
        id: &str,
        title: &str,
        body: &str,
        comments: bool,
        reactions: bool,
        ts: i64,
    ) -> DbResult<bool>;
    async fn announcement_delete(&self, id: &str) -> DbResult<bool>;
    async fn announcements_list(
        &self,
        viewer: &str,
        before: i64,
        limit: i64,
    ) -> DbResult<Vec<AnnouncementView>>;
    async fn announcement_react(
        &self,
        aid: &str,
        user: &str,
        emoji: &str,
        ts: i64,
    ) -> DbResult<bool>;
    async fn ann_comments(
        &self,
        aid: &str,
        before: i64,
        limit: i64,
    ) -> DbResult<Vec<AnnouncementComment>>;
    async fn ann_comment_by_id(&self, id: &str) -> DbResult<AnnouncementComment>;
    async fn ann_comment_add(&self, c: &AnnouncementComment) -> DbResult<()>;
    async fn ann_comment_update(
        &self,
        id: &str,
        author: &str,
        body: &str,
        ts: i64,
    ) -> DbResult<bool>;
    async fn ann_comment_delete(&self, id: &str) -> DbResult<bool>;
    async fn user_ids_all(&self) -> DbResult<Vec<String>>;

    // assignments
    async fn create_assignment(&self, a: &Assignment, copies: &[AssignmentCopy]) -> DbResult<()>;
    async fn assignment(&self, id: &str) -> DbResult<Assignment>;
    async fn assignment_for_source(&self, project: &str) -> DbResult<Assignment>;
    /// The assignment + copy row a student project belongs to, if any.
    async fn assignment_for_project(
        &self,
        project: &str,
    ) -> DbResult<Option<(Assignment, AssignmentCopy)>>;
    async fn submissions(&self, assignment: &str) -> DbResult<Vec<SubmissionView>>;
    /// A student's revealed copies joined with their assignments and projects.
    async fn assignments_for_student(&self, student: &str) -> DbResult<Vec<MyAssignment>>;
    /// Copy project ids the student must not see (hidden assignments).
    async fn hidden_assignment_projects(&self, student: &str) -> DbResult<Vec<String>>;
    async fn update_assignment(&self, a: &Assignment) -> DbResult<()>;
    async fn delete_assignment(&self, id: &str) -> DbResult<()>;
    async fn bump_submissions(&self, project: &str) -> DbResult<()>;

    // notifications
    async fn notify(&self, user: &str, kind: &str, payload: &str, ts: i64) -> DbResult<()>;
    async fn notifications_for(
        &self,
        user: &str,
        before: i64,
        limit: i64,
    ) -> DbResult<Vec<Notification>>;
    async fn notifications_unread(&self, user: &str) -> DbResult<i64>;
    async fn notification_read(&self, user: &str, id: &str, ts: i64) -> DbResult<bool>;
    async fn notification_unread(&self, user: &str, id: &str) -> DbResult<bool>;
    async fn notifications_read_all(&self, user: &str, ts: i64) -> DbResult<()>;
    async fn notification_delete(&self, user: &str, id: &str) -> DbResult<bool>;
    async fn notifications_delete_all(&self, user: &str) -> DbResult<()>;
    /// Drop notifications read before `read_before` and anything created
    /// before `drop_before`, read or not.
    async fn notifications_purge(&self, read_before: i64, drop_before: i64) -> DbResult<()>;
    /// Teacher-and-above, non-disabled users.
    async fn staff_ids(&self) -> DbResult<Vec<String>>;
    /// Nodes past `stale_before` that have not been reported offline yet;
    /// marks them so the report fires once.
    async fn nodes_newly_offline(&self, stale_before: i64) -> DbResult<Vec<RenderNode>>;

    // public view-only share links
    async fn link_create(&self, l: &ProjectLink) -> DbResult<()>;
    async fn link_by_hash(&self, hash: &str) -> DbResult<ProjectLink>;
    async fn links_by_project(&self, project: &str) -> DbResult<Vec<ProjectLink>>;
    async fn link_revoke(&self, id: &str, project: &str) -> DbResult<bool>;
    async fn links_delete_project(&self, project: &str) -> DbResult<()>;

    // key-value settings
    async fn setting_get(&self, k: &str) -> DbResult<Option<String>>;
    async fn setting_set(&self, k: &str, v: &str) -> DbResult<()>;
}

#[derive(RustEmbed)]
#[folder = "migrations/"]
struct Migrations;

/// Names of migration files for a dialect, sorted.
pub fn migration_files(dialect: &str) -> Vec<String> {
    let prefix = format!("{dialect}/");
    let mut v: Vec<String> = Migrations::iter()
        .map(|c| c.into_owned())
        .filter(|n| n.starts_with(&prefix) && n.ends_with(".sql"))
        .collect();
    v.sort();
    v
}

pub fn migration_sql(name: &str) -> Option<String> {
    Migrations::get(name).and_then(|f| String::from_utf8(f.data.into_owned()).ok())
}

/// Open a database from a URL:
///   sqlite (default): "wfm.db", "sqlite:wfm.db", "sqlite:///abs/path.db"
///   postgres:         "postgres://user:pass@host/db" (needs postgres feature)
pub async fn connect(url: &str) -> Result<Arc<dyn Db>, String> {
    if url.starts_with("postgres://") || url.starts_with("postgresql://") {
        #[cfg(feature = "postgres")]
        {
            return postgres::connect(url).await;
        }
        #[cfg(not(feature = "postgres"))]
        {
            return Err(
                "postgres url given but this binary was built without the 'postgres' feature"
                    .to_string(),
            );
        }
    }
    let path = url
        .strip_prefix("sqlite://")
        .or_else(|| url.strip_prefix("sqlite:"))
        .unwrap_or(url);
    sqlite::connect(path).await
}
