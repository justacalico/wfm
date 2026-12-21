use std::sync::Arc;

use axum::body::{Body, Bytes};
use axum::extract::{DefaultBodyLimit, Path, Query, State};
use axum::http::{header, HeaderMap, HeaderValue, StatusCode};
use axum::response::{IntoResponse, Redirect, Response};
use axum::routing::{delete, get, patch, post, put};
use axum::{Json, Router};
use base64::Engine;
use futures::StreamExt;
use serde::Deserialize;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};

use crate::auth::{
    self, client_ip, err, link_throttle, login_failed, login_ok, login_throttle, AppState,
    ChunkUpload, NodeSession, Session,
};
use crate::files::{self, FsError};
use crate::model::{
    self, can_manage, lineage_has, Announcement, AnnouncementComment, Assignment, AssignmentCopy,
    AutoShare, Folder, InviteCode, ProgressItem, Project, ProjectLink, ProjectShare, RenderFormat,
    RenderJob, RenderSpec, Role, User,
};
use crate::render;
use crate::store::{AuditFilter, Db, DbError, DbResult, LockOutcome};

fn blob_key(dir: &str, rel: &str) -> String {
    format!("{}/{}", dir.trim_matches('/'), rel.trim_matches('/'))
}

fn key_ext(key: &str) -> Option<String> {
    let name = key.rsplit('/').next().unwrap_or(key);
    if !name.contains('.') {
        return None;
    }
    name.rsplit('.').next().map(|e| e.to_lowercase())
}

pub fn router(state: Arc<AppState>) -> Router {
    let api = Router::new()
        .route("/health", get(health))
        .route("/isrendering", get(is_rendering))
        .route("/version", get(version))
        .route("/update-check", get(update_check))
        .route("/downloads", get(downloads))
        .route("/setup", get(setup_status).post(setup_owner))
        .route("/login", post(login))
        .route("/logout", post(logout))
        .route("/handoff", get(handoff_redeem).post(handoff_create))
        .route("/me", get(me))
        .route("/me/avatar", put(upload_avatar).delete(delete_avatar))
        .route("/users/{id}/avatar", get(avatar))
        .route("/me/password", post(change_password))
        .route("/me/preferences", get(get_preferences).put(put_preferences))
        .route(
            "/me/progress-template",
            get(get_progress_template).put(put_progress_template),
        )
        .route("/sessions", get(list_sessions))
        .route("/sessions/{id}", delete(delete_session))
        .route("/roles", get(roles))
        .route("/accounts", get(list_accounts).post(create_account))
        .route(
            "/accounts/{id}",
            patch(update_account).delete(delete_account),
        )
        .route("/accounts/{id}/password", post(reset_password))
        .route("/accounts/{id}/status", post(set_status))
        .route("/accounts/{id}/cascade-count", get(cascade_count))
        .route("/accounts/{id}/projects", get(account_projects))
        .route("/share-targets", get(share_targets))
        .route("/classes", get(list_classes).post(create_class))
        .route("/classes/{id}", patch(rename_class).delete(delete_class))
        .route(
            "/classes/{id}/teachers",
            get(list_class_teachers).post(add_class_teacher),
        )
        .route("/classes/{id}/teachers/{uid}", delete(remove_class_teacher))
        .route("/invites", get(list_invites).post(create_invite))
        .route("/invites/{id}", get(invite_preview).delete(revoke_invite))
        .route("/invites/{id}/redeem", post(redeem_invite))
        .route("/audit", get(audit).delete(wipe_audit))
        .route("/storage", get(storage_stats))
        .route("/storage/resync", post(storage_resync))
        .route("/projects", get(list_projects).post(create_project))
        .route("/projects/{id}/take-over", post(take_over_project))
        .route("/projects/{id}/duplicate", post(duplicate_project))
        .route(
            "/projects/{id}/comments",
            get(list_comments).post(add_comment),
        )
        .route(
            "/projects/{id}/comments/{cid}",
            patch(edit_comment).delete(delete_comment),
        )
        .route(
            "/projects/{id}/progress",
            get(get_project_progress).put(put_project_progress),
        )
        .route(
            "/projects/{id}/progress/{item_id}",
            patch(set_progress_item_done),
        )
        .route("/projects/{id}/submit", post(submit_project))
        .route("/projects/{id}/submit-allowed", post(set_submit_allowed))
        .route("/projects/{id}/review", post(review_project))
        .route("/projects/{id}/final-cut", post(final_cut_project))
        .route("/projects/{id}/final-cut/review", post(review_final_cut))
        .route("/review/turned-in", get(turned_in_review))
        .route("/review/final-cuts", get(final_cut_review))
        .route("/projects/{id}/assign", post(assign_project))
        .route("/projects/{id}/assignment", get(project_assignment))
        .route("/assignments", get(my_assignments))
        .route(
            "/assignments/{id}",
            patch(update_assignment).delete(delete_assignment),
        )
        .route(
            "/projects/{id}/shares",
            get(list_project_shares).post(create_share),
        )
        .route(
            "/projects/{id}/shares/{sid}",
            patch(update_share).delete(delete_share),
        )
        .route("/shares", get(list_my_shares))
        .route("/shares/{sid}", delete(delete_share_leave))
        .route("/shares/{sid}/accept", post(accept_share))
        .route("/shares/{sid}/decline", post(decline_share))
        .route("/auto-shares", get(list_auto_shares).post(add_auto_share))
        .route("/auto-shares/incoming", get(list_auto_shares_incoming))
        .route("/auto-shares/{id}", delete(delete_auto_share))
        .route("/auto-shares/{id}/accept", post(accept_auto_share))
        .route("/auto-shares/{id}/decline", post(decline_auto_share))
        .route(
            "/announcements",
            get(list_announcements).post(create_announcement),
        )
        .route(
            "/announcements/{id}",
            patch(update_announcement).delete(delete_announcement),
        )
        .route("/announcements/{id}/react", post(react_announcement))
        .route(
            "/announcements/{id}/comments",
            get(list_ann_comments).post(add_ann_comment),
        )
        .route(
            "/announcements/{id}/comments/{cid}",
            patch(edit_ann_comment).delete(delete_ann_comment),
        )
        .route(
            "/notifications",
            get(my_notifications).delete(notifications_delete_all),
        )
        .route("/notifications/read-all", post(notifications_read_all))
        .route("/notifications/{id}/read", post(notification_read))
        .route("/notifications/{id}/unread", post(notification_unread))
        .route("/notifications/{id}", delete(notification_delete))
        .route("/projects/{id}/links", get(list_links).post(create_link))
        .route("/projects/{id}/links/{lid}", delete(revoke_link))
        .route("/link/{token}", get(link_resolve))
        .route("/link/{token}/file", get(link_file))
        .route("/projects/{id}/usage", get(project_usage))
        .route("/accounts/{id}/usage", get(account_usage))
        .route(
            "/projects/{id}",
            get(get_project)
                .patch(update_project)
                .delete(delete_project),
        )
        .route("/folders", get(list_folders).post(create_folder))
        .route("/folders/order", put(reorder_folders))
        .route("/folders/{id}", patch(update_folder).delete(delete_folder))
        .route(
            "/projects/{id}/files",
            get(list_files).put(upload_file).delete(delete_file),
        )
        .route("/projects/{id}/manifest", get(project_manifest))
        .route("/projects/{id}/proxy-status", get(proxy_status))
        .route(
            "/projects/{id}/backups",
            get(list_backups).post(create_backup),
        )
        .route("/projects/{id}/files/upload", post(upload_start))
        .route("/projects/{id}/files/instant", post(instant_upload))
        .route("/projects/{id}/files/mkdir", post(mkdir))
        .route("/projects/{id}/files/move", post(move_file))
        .route("/uploads/{id}", get(upload_status).delete(upload_cancel))
        .route("/uploads/{id}/chunk", put(upload_chunk))
        .route("/uploads/{id}/complete", post(upload_complete))
        .route("/projects/{id}/download", get(download))
        .route("/projects/{id}/thumb", get(thumb))
        .route("/projects/{id}/zip", get(zip_download))
        .route(
            "/projects/{id}/locks",
            post(lock_acquire).delete(lock_release),
        )
        .route("/projects/{id}/locks/release", post(lock_release))
        .route("/projects/{id}/locks/heartbeat", post(lock_heartbeat))
        .route(
            "/projects/{id}/renders",
            get(list_renders).post(create_render),
        )
        .route("/projects/{id}/render-info", get(render_info))
        .route("/projects/{id}/media-token", post(media_token))
        .route("/renders", get(list_my_renders))
        .route("/renders/{id}/cancel", post(cancel_render))
        .route("/renders/{id}/retry", post(retry_render))
        .route("/renders/{id}", delete(delete_render))
        .route("/logs", get(get_logs))
        .route("/renders/{id}/progress", post(render_progress))
        .route("/renders/{id}/finish", post(render_finish))
        .route("/providers/{provider}", get(provider_status))
        .route("/providers/{provider}/refresh", post(provider_refresh))
        .route("/providers/{provider}/connect", get(provider_connect))
        .route("/providers/{provider}/callback", get(provider_callback))
        .route(
            "/providers/{provider}/accounts/{account}/disconnect",
            post(provider_disconnect_account),
        )
        .route("/youtube/connection", get(youtube_connection))
        .route("/youtube/connect", get(youtube_connect))
        .route("/youtube/callback", get(youtube_callback))
        .route("/youtube/disconnect", post(youtube_disconnect))
        .route("/videos", get(list_videos))
        .route("/content", get(list_content))
        .route("/content/sync", post(sync_content_items))
        .route("/youtube/uploads", get(list_youtube_uploads))
        .route(
            "/youtube/uploads/{id}",
            patch(update_youtube_upload).layer(DefaultBodyLimit::max(4 * 1024 * 1024)),
        )
        .route(
            "/projects/{id}/youtube",
            post(create_youtube_file_upload).layer(DefaultBodyLimit::max(4 * 1024 * 1024)),
        )
        .route(
            "/renders/{id}/youtube",
            post(create_youtube_upload).layer(DefaultBodyLimit::max(4 * 1024 * 1024)),
        )
        .route("/settings", get(get_settings).put(put_settings))
        .route("/proxy-queue", get(proxy_queue))
        .route("/shortcuts", get(get_shortcuts).put(put_shortcuts))
        .route("/shortcuts/catalog", get(shortcut_catalog))
        .route("/nodes", get(list_nodes).post(create_node))
        .route("/nodes/{id}", patch(update_node).delete(delete_node))
        .route("/worker/poll", post(worker_poll))
        .route("/worker/capabilities", post(worker_capabilities))
        .route("/worker/jobs/{id}/file", get(worker_file))
        .route("/worker/jobs/{id}/progress", post(worker_progress))
        .route("/worker/jobs/{id}/complete", post(worker_complete))
        .route("/worker/jobs/{id}/fail", post(worker_fail))
        .with_state(state);
    Router::new().nest("/api", api)
}

fn fs_resp(e: FsError) -> Response {
    match e {
        FsError::BadPath => err(StatusCode::BAD_REQUEST, "bad path"),
        FsError::NotFound => err(StatusCode::NOT_FOUND, "not found"),
        FsError::Exists => err(StatusCode::CONFLICT, "already exists"),
        FsError::Forbidden => err(StatusCode::FORBIDDEN, "forbidden"),
        FsError::Io(e) => err(StatusCode::INTERNAL_SERVER_ERROR, &e.to_string()),
    }
}

fn db_resp(e: DbError) -> Response {
    match e {
        DbError::NotFound => err(StatusCode::NOT_FOUND, "not found"),
        DbError::Conflict => err(StatusCode::CONFLICT, "conflict"),
        DbError::Other(m) => err(StatusCode::INTERNAL_SERVER_ERROR, &m),
    }
}

async fn health() -> Json<Value> {
    Json(json!({"ok": true}))
}

async fn is_rendering(State(s): State<Arc<AppState>>) -> Json<bool> {
    Json(s.db.job_running().await.unwrap_or(true))
}

async fn setting_bool(db: &Arc<dyn Db>, key: &str, default: bool) -> bool {
    match db.setting_get(key).await {
        Ok(Some(v)) => v == "true",
        Ok(None) => default,
        Err(_) => false,
    }
}

async fn outdated_client_settings(db: &Arc<dyn Db>) -> (bool, bool, bool) {
    (
        setting_bool(db, "allow_outdated_web_clients", false).await,
        setting_bool(db, "allow_outdated_desktop_clients", false).await,
        setting_bool(db, "allow_outdated_mobile_clients", true).await,
    )
}

async fn videos_enabled(db: &Arc<dyn Db>) -> bool {
    setting_bool(db, "videos_enabled", true).await
}

const PAGE_IDS: &[&str] = &[
    "home",
    "shared",
    "announcements",
    "manage",
    "videos",
    "review",
    "logs",
    "downloads",
];

fn page_setting_key(page: &str) -> Option<&'static str> {
    Some(match page {
        "home" => "page_home",
        "shared" => "page_shared",
        "announcements" => "page_announcements",
        "manage" => "page_manage",
        "videos" => "videos_enabled",
        "review" => "page_review",
        "logs" => "page_logs",
        "downloads" => "page_downloads",
        _ => return None,
    })
}

async fn page_enabled(db: &Arc<dyn Db>, page: &str) -> bool {
    setting_bool(db, page_setting_key(page).unwrap(), true).await
}

async fn page_disabled(db: &Arc<dyn Db>, page: &str) -> Option<Response> {
    if page_enabled(db, page).await {
        None
    } else {
        Some(err(StatusCode::FORBIDDEN, "page disabled"))
    }
}

async fn pages_json(db: &Arc<dyn Db>) -> Value {
    let mut pages = serde_json::Map::new();
    for page in PAGE_IDS {
        pages.insert((*page).to_string(), json!(page_enabled(db, page).await));
    }
    Value::Object(pages)
}

async fn version(State(s): State<Arc<AppState>>) -> Json<Value> {
    let (web, desktop, mobile) = outdated_client_settings(&s.db).await;
    Json(json!({
        "version": env!("CARGO_PKG_VERSION"),
        "name": "wfm",
        "allowOutdatedClients": web && desktop && mobile,
        "allowOutdatedWebClients": web,
        "allowOutdatedDesktopClients": desktop,
        "allowOutdatedMobileClients": mobile,
        "videosEnabled": videos_enabled(&s.db).await,
        "pages": pages_json(&s.db).await,
    }))
}

fn parse_semver(s: &str) -> Option<(u64, u64, u64)> {
    let v = s.trim().trim_start_matches(['v', 'V']);
    let core = v.split(['-', '+']).next()?;
    let parts: Option<Vec<u64>> = core.split('.').map(|p| p.parse().ok()).collect();
    match parts?.as_slice() {
        [a, b] => Some((*a, *b, 0)),
        [a, b, c] => Some((*a, *b, *c)),
        _ => None,
    }
}

async fn fetch_update_check() -> Result<Value, String> {
    let client = reqwest::Client::builder()
        .timeout(std::time::Duration::from_secs(10))
        .build()
        .map_err(|e| e.to_string())?;
    let r = client
        .get("https://gitlab.com/api/v4/projects/HttpAnimations%2Fwfm/releases?per_page=100&order_by=released_at&sort=desc")
        .header(reqwest::header::USER_AGENT, "wfm")
        .send()
        .await
        .map_err(|e| e.to_string())?;
    if !r.status().is_success() {
        return Err(format!("releases: {}", r.status()));
    }
    let items: Vec<Value> = r.json().await.map_err(|e| e.to_string())?;
    let mut best: Option<((u64, u64, u64), String)> = None;
    for e in &items {
        let tag = e["tag_name"].as_str().unwrap_or("");
        if let Some(v) = parse_semver(tag) {
            if best.as_ref().is_none_or(|(b, _)| v > *b) {
                best = Some((v, tag.to_string()));
            }
        }
    }
    let Some((v, tag)) = best else {
        return Err("no releases".to_string());
    };
    if let Some(now) = parse_semver(env!("CARGO_PKG_VERSION")) {
        if v <= now {
            return Ok(json!({"upToDate": true}));
        }
    }
    Ok(json!({
        "latest": format!("{}.{}.{}", v.0, v.1, v.2),
        "tag": tag,
        "url": format!("https://gitlab.com/HttpAnimations/wfm/-/releases/{tag}"),
    }))
}

async fn update_check(State(s): State<Arc<AppState>>, _session: Session) -> Response {
    if let Some((at, v)) = s.update_check.lock().unwrap().clone() {
        if at.elapsed() < std::time::Duration::from_secs(300) {
            return Json(v).into_response();
        }
    }
    match fetch_update_check().await {
        Ok(v) => {
            *s.update_check.lock().unwrap() = Some((std::time::Instant::now(), v.clone()));
            Json(v).into_response()
        }
        Err(e) => err(StatusCode::BAD_GATEWAY, &e),
    }
}

fn downloads_payload(version: &str, e: &Value) -> Value {
    let tag = e["tag_name"].as_str().unwrap_or("").to_string();
    let assets: Vec<Value> = e["assets"]["links"]
        .as_array()
        .map(|l| {
            l.iter()
                .map(|a| {
                    json!({
                        "name": a["name"].as_str().unwrap_or(""),
                        "url": a["direct_asset_url"].as_str().or_else(|| a["url"].as_str()).unwrap_or(""),
                    })
                })
                .collect()
        })
        .unwrap_or_default();
    let desktop_prefix = format!("wfm-desktop-{version}-");
    let desktop_builds_pending = !assets.iter().any(|a| {
        a["name"]
            .as_str()
            .unwrap_or("")
            .starts_with(&desktop_prefix)
    });
    json!({
        "tag": tag,
        "url": format!("https://gitlab.com/HttpAnimations/wfm/-/releases/{tag}"),
        "assets": assets,
        "desktopBuildsPending": desktop_builds_pending,
    })
}

fn pending_downloads_payload() -> Value {
    let tag = format!("v{}", env!("CARGO_PKG_VERSION"));
    json!({
        "tag": tag,
        "url": format!("https://gitlab.com/HttpAnimations/wfm/-/releases/{tag}"),
        "assets": [],
        "desktopBuildsPending": true,
    })
}

async fn fetch_downloads_from(url: &str) -> Result<Value, String> {
    let client = reqwest::Client::builder()
        .timeout(std::time::Duration::from_secs(10))
        .build()
        .map_err(|e| e.to_string())?;
    let r = client
        .get(url)
        .header(reqwest::header::USER_AGENT, "wfm")
        .send()
        .await
        .map_err(|e| e.to_string())?;
    if r.status().as_u16() == 404 {
        return Ok(pending_downloads_payload());
    }
    if !r.status().is_success() {
        return Err(format!("releases: {}", r.status()));
    }
    let e: Value = r.json().await.map_err(|e| e.to_string())?;
    Ok(downloads_payload(env!("CARGO_PKG_VERSION"), &e))
}

async fn fetch_downloads() -> Result<Value, String> {
    fetch_downloads_from(&format!(
        "https://gitlab.com/api/v4/projects/HttpAnimations%2Fwfm/releases/v{}",
        env!("CARGO_PKG_VERSION")
    ))
    .await
}

async fn downloads(State(s): State<Arc<AppState>>, _session: Session) -> Response {
    if let Some(r) = page_disabled(&s.db, "downloads").await {
        return r;
    }
    if let Some((at, v)) = s.downloads.lock().unwrap().clone() {
        let ttl = if v["desktopBuildsPending"].as_bool() == Some(true) {
            60
        } else {
            300
        };
        if at.elapsed() < std::time::Duration::from_secs(ttl) {
            return Json(v).into_response();
        }
    }
    match fetch_downloads().await {
        Ok(v) => {
            *s.downloads.lock().unwrap() = Some((std::time::Instant::now(), v.clone()));
            Json(v).into_response()
        }
        Err(e) => err(StatusCode::BAD_GATEWAY, &e),
    }
}

async fn setup_status(State(s): State<Arc<AppState>>) -> Json<Value> {
    let n = s.db.owner_count().await.unwrap_or(0);
    Json(json!({"needsSetup": n == 0}))
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct SetupReq {
    username: String,
    password: String,
    name: String,
    trusted_proxies: Option<String>,
}

async fn setup_owner(
    State(s): State<Arc<AppState>>,
    parts: axum::http::request::Parts,
    Json(req): Json<SetupReq>,
) -> Response {
    match s.db.owner_count().await {
        Ok(0) => {}
        Ok(_) => return err(StatusCode::CONFLICT, "setup already done"),
        Err(e) => return db_resp(e),
    }
    if !model::valid_username(&req.username) {
        return err(StatusCode::BAD_REQUEST, "invalid username");
    }
    if !model::valid_password(&req.password) {
        return err(
            StatusCode::BAD_REQUEST,
            "password must be at least 8 characters",
        );
    }
    let name = req.name.trim();
    if name.is_empty() || name.len() > 64 {
        return err(StatusCode::BAD_REQUEST, "invalid name");
    }
    let proxies = req
        .trusted_proxies
        .as_deref()
        .map(str::trim)
        .filter(|v| !v.is_empty());
    let nets = match proxies.map(auth::parse_nets).transpose() {
        Ok(n) => n,
        Err(e) => return err(StatusCode::BAD_REQUEST, &e),
    };
    let hash = match auth::hash_password(&req.password) {
        Ok(h) => h,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    };
    let u = User {
        id: model::new_id(),
        username: req.username.clone(),
        display_name: name.to_string(),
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
        created_at: AppState::now(),
        last_login: 0,
    };
    match s.db.create_owner(&u, &hash).await {
        Ok(true) => {}
        Ok(false) => return err(StatusCode::CONFLICT, "setup already done"),
        Err(e) => {
            if s.db.owner_count().await.unwrap_or(0) > 0 {
                return err(StatusCode::CONFLICT, "setup already done");
            }
            return db_resp(e);
        }
    }
    if let (Some(list), Some(nets)) = (proxies, nets) {
        if let Err(e) = s.db.setting_set("trusted_proxies", list).await {
            return db_resp(e);
        }
        *s.trusted.write().unwrap() = nets;
    }
    s.audit("account", &u, "setup_owner", &u.username, "", "/")
        .await;
    let token = model::new_token();
    let csrf = model::new_token();
    let expires = AppState::now() + s.cfg.session_ttl;
    let ip = client_ip(&s, &parts).to_string();
    if let Err(e) =
        s.db.create_session(&model::token_hash(&token), &u.id, &csrf, expires, &ip, "")
            .await
    {
        return db_resp(e);
    }
    let mut r = Json(json!({"ok": true, "user": u, "csrf": csrf, "token": token})).into_response();
    r.headers_mut().insert(
        header::SET_COOKIE,
        HeaderValue::from_str(&auth::session_cookie(
            &token,
            s.cookies_secure(),
            s.cfg.session_ttl,
        ))
        .unwrap(),
    );
    r
}

#[derive(Deserialize)]
struct LoginReq {
    username: String,
    password: String,
}

async fn login(
    State(s): State<Arc<AppState>>,
    parts: axum::http::request::Parts,
    Json(req): Json<LoginReq>,
) -> Response {
    let ip = client_ip(&s, &parts);
    if let Some(wait) = login_throttle(&s, ip) {
        return err(
            StatusCode::TOO_MANY_REQUESTS,
            &format!("too many attempts, retry in {wait}s"),
        );
    }
    let (user, hash) = match s.db.user_by_name(&req.username).await {
        Ok(v) => v,
        Err(_) => {
            login_failed(&s, ip);
            return err(StatusCode::UNAUTHORIZED, "invalid username or password");
        }
    };
    if user.disabled {
        login_failed(&s, ip);
        return err(StatusCode::FORBIDDEN, "account disabled");
    }
    if !auth::verify_password(&hash, &req.password) {
        login_failed(&s, ip);
        return err(StatusCode::UNAUTHORIZED, "invalid username or password");
    }
    login_ok(&s, ip);
    s.audit("account", &user, "login", &user.username, "", &user.lineage)
        .await;
    session_response(&s, &parts, &user, &ip).await
}

async fn session_response(
    s: &Arc<AppState>,
    parts: &axum::http::request::Parts,
    user: &User,
    ip: &std::net::IpAddr,
) -> Response {
    let token = model::new_token();
    let csrf = model::new_token();
    let expires = AppState::now() + s.cfg.session_ttl;
    let ua = parts
        .headers
        .get(header::USER_AGENT)
        .and_then(|v| v.to_str().ok())
        .unwrap_or("")
        .chars()
        .take(200)
        .collect::<String>();
    if let Err(e) =
        s.db.create_session(
            &model::token_hash(&token),
            &user.id,
            &csrf,
            expires,
            &ip.to_string(),
            &ua,
        )
        .await
    {
        return db_resp(e);
    }
    let _ = s.db.touch_login(&user.id, AppState::now()).await;
    let mut r = Json(json!({"user": user, "csrf": csrf, "token": token})).into_response();
    r.headers_mut().insert(
        header::SET_COOKIE,
        HeaderValue::from_str(&auth::session_cookie(
            &token,
            s.cookies_secure(),
            s.cfg.session_ttl,
        ))
        .unwrap(),
    );
    r
}

fn handoff_to(to: &str) -> Option<String> {
    if to.starts_with('/') && !to.starts_with("//") && to.len() <= 2000 {
        Some(to.to_string())
    } else {
        None
    }
}

#[derive(Deserialize)]
struct HandoffReq {
    to: String,
}

// The desktop client trades a session for a one-time URL a webview (or the
// system browser) can open: GET /handoff mints the cookie, then redirects.
async fn handoff_create(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<HandoffReq>,
) -> Response {
    if handoff_to(&req.to).is_none() {
        return err(StatusCode::BAD_REQUEST, "bad destination");
    }
    let t = model::new_token();
    s.handoffs
        .lock()
        .unwrap()
        .insert(t.clone(), (session.user.id, AppState::now() + 60));
    Json(json!({"t": t})).into_response()
}

#[derive(Deserialize)]
struct HandoffQuery {
    t: String,
    to: Option<String>,
}

async fn handoff_redeem(
    State(s): State<Arc<AppState>>,
    parts: axum::http::request::Parts,
    Query(q): Query<HandoffQuery>,
) -> Response {
    let to =
        q.to.as_deref()
            .and_then(handoff_to)
            .unwrap_or_else(|| "/".to_string());
    let hit = s.handoffs.lock().unwrap().remove(&q.t);
    let Some((uid, exp)) = hit else {
        return err(StatusCode::UNAUTHORIZED, "expired link");
    };
    if exp < AppState::now() {
        return err(StatusCode::UNAUTHORIZED, "expired link");
    }
    let token = model::new_token();
    let csrf = model::new_token();
    let expires = AppState::now() + s.cfg.session_ttl;
    let ip = client_ip(&s, &parts).to_string();
    if let Err(e) =
        s.db.create_session(&model::token_hash(&token), &uid, &csrf, expires, &ip, "")
            .await
    {
        return db_resp(e);
    }
    let mut r = axum::response::Redirect::to(&to).into_response();
    r.headers_mut().insert(
        header::SET_COOKIE,
        HeaderValue::from_str(&auth::session_cookie(
            &token,
            s.cookies_secure(),
            s.cfg.session_ttl,
        ))
        .unwrap(),
    );
    r
}

async fn list_sessions(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match s.db.list_sessions(&session.user.id).await {
        Ok(rows) => {
            let out: Vec<_> = rows
                .into_iter()
                .map(|r| {
                    let mut v = serde_json::to_value(&r).unwrap_or_default();
                    v["current"] = json!(r.id == session.token_hash);
                    v
                })
                .collect();
            Json(json!(out)).into_response()
        }
        Err(e) => db_resp(e),
    }
}

async fn delete_session(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    if id == session.token_hash {
        return err(StatusCode::BAD_REQUEST, "cannot revoke the current session");
    }
    if let Err(e) = s.db.delete_user_session(&session.user.id, &id).await {
        return db_resp(e);
    }
    Json(json!({"ok": true})).into_response()
}

async fn logout(State(s): State<Arc<AppState>>, parts: axum::http::request::Parts) -> Response {
    if let Some(t) = auth::cookie_token(&parts) {
        let _ = s.db.delete_session(&model::token_hash(&t)).await;
    }
    let mut r = Json(json!({"ok": true})).into_response();
    r.headers_mut().insert(
        header::SET_COOKIE,
        HeaderValue::from_str(&auth::clear_cookie(s.cookies_secure())).unwrap(),
    );
    r
}

async fn me(session: Session) -> Json<Value> {
    Json(json!({"user": session.user, "csrf": session.csrf}))
}

const AVATAR_MAX: u64 = 128 << 20;

fn avatar_ext(head: &[u8]) -> Option<&'static str> {
    if head.starts_with(b"\x89PNG") {
        Some("png")
    } else if head.starts_with(b"\xff\xd8\xff") {
        Some("jpg")
    } else if head.starts_with(b"GIF8") {
        Some("gif")
    } else if head.len() >= 12 && head.starts_with(b"RIFF") && &head[8..12] == b"WEBP" {
        Some("webp")
    } else {
        None
    }
}

async fn upload_avatar(
    State(s): State<Arc<AppState>>,
    session: Session,
    headers: HeaderMap,
    body: Body,
) -> Response {
    let len = headers
        .get(header::CONTENT_LENGTH)
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.parse::<u64>().ok())
        .unwrap_or(0);
    if len > AVATAR_MAX {
        return err(StatusCode::PAYLOAD_TOO_LARGE, "image too large");
    }
    let (tmp, written, _) = match spool_body(&s, body, AVATAR_MAX).await {
        Ok(v) => v,
        Err(r) => return r,
    };
    let out = async {
        use tokio::io::{AsyncReadExt, AsyncSeekExt};
        let mut f = tokio::fs::File::open(&tmp)
            .await
            .map_err(|e| e.to_string())?;
        let mut head = [0u8; 12];
        let n = f.read(&mut head).await.map_err(|e| e.to_string())?;
        let ext = avatar_ext(&head[..n])
            .ok_or_else(|| "not a png, jpeg, gif or webp image".to_string())?;
        f.seek(std::io::SeekFrom::Start(0))
            .await
            .map_err(|e| e.to_string())?;
        let key = format!("avatars/{}/{}.{}", session.user.id, model::new_id(), ext);
        s.blobs.put(&key, written, &mut f).await?;
        if let Err(e) = s.db.set_user_avatar(&session.user.id, &key).await {
            let _ = s.blobs.delete(&key).await;
            return Err(e.to_string());
        }
        Ok(key)
    }
    .await;
    let _ = tokio::fs::remove_file(&tmp).await;
    let key = match out {
        Ok(k) => k,
        Err(e) => {
            if e.starts_with("not a png") {
                return err(StatusCode::UNSUPPORTED_MEDIA_TYPE, &e);
            }
            return err(StatusCode::INTERNAL_SERVER_ERROR, &e);
        }
    };
    if !session.user.avatar.is_empty() && session.user.avatar != key {
        let _ = s.blobs.delete(&session.user.avatar).await;
    }
    s.audit(
        "account",
        &session.user,
        "avatar",
        &session.user.username,
        "",
        &session.user.lineage,
    )
    .await;
    Json(json!({"ok": true, "avatar": key})).into_response()
}

async fn delete_avatar(State(s): State<Arc<AppState>>, session: Session) -> Response {
    if session.user.avatar.is_empty() {
        return err(StatusCode::NOT_FOUND, "no avatar");
    }
    if let Err(e) = s.db.set_user_avatar(&session.user.id, "").await {
        return db_resp(e);
    }
    let _ = s.blobs.delete(&session.user.avatar).await;
    s.audit(
        "account",
        &session.user,
        "clear_avatar",
        &session.user.username,
        "",
        &session.user.lineage,
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

async fn avatar(
    State(s): State<Arc<AppState>>,
    _session: Session,
    Path(id): Path<String>,
    headers: HeaderMap,
) -> Response {
    let u = match s.db.user_by_id(&id).await {
        Ok(u) => u,
        Err(e) => return db_resp(e),
    };
    if u.avatar.is_empty() {
        return err(StatusCode::NOT_FOUND, "no avatar");
    }
    serve_blob(&s, &u.avatar, &u.avatar, &headers, false, None).await
}

#[derive(Deserialize)]
struct PasswordReq {
    current: String,
    next: String,
}

async fn change_password(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<PasswordReq>,
) -> Response {
    if !model::valid_password(&req.next) {
        return err(
            StatusCode::BAD_REQUEST,
            "password must be at least 8 characters",
        );
    }
    let (_, hash) = match s.db.user_by_name(&session.user.username).await {
        Ok(v) => v,
        Err(e) => return db_resp(e),
    };
    if !auth::verify_password(&hash, &req.current) {
        return err(StatusCode::FORBIDDEN, "current password wrong");
    }
    let h = match auth::hash_password(&req.next) {
        Ok(h) => h,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    };
    if let Err(e) = s.db.set_password(&session.user.id, &h).await {
        return db_resp(e);
    }
    let _ =
        s.db.delete_user_sessions_except(&session.user.id, &session.token_hash)
            .await;
    s.audit(
        "account",
        &session.user,
        "change_password",
        &session.user.username,
        "",
        &session.user.lineage,
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

async fn roles(session: Session) -> Json<Value> {
    let me = session.user.role;
    let all = ["student", "mod", "teacher", "admin"];
    let creatable: Vec<&str> = if me.can_create() {
        all.iter()
            .filter(|r| {
                let role = Role::parse(r).unwrap();
                role < me && (role != Role::Student || me == Role::Teacher)
            })
            .copied()
            .collect()
    } else {
        Vec::new()
    };
    Json(json!({
        "creatable": creatable,
        "canManage": me.can_create() || me == Role::Mod,
        "canAudit": me.can_see_audit(),
    }))
}

async fn require_manager(
    s: &Arc<AppState>,
    session: &Session,
    target_id: &str,
) -> Result<User, Response> {
    let t =
        s.db.user_by_id(target_id)
            .await
            .map_err(|_| err(StatusCode::NOT_FOUND, "no such account"))?;
    // A class's teachers administrate its members exactly like the chain that
    // created them, so co-teachers can run a co-taught class.
    let allowed = can_manage(&session.user, &t)
        || s.db
            .teaches_member(&session.user, &t)
            .await
            .unwrap_or(false);
    if !allowed {
        return Err(err(StatusCode::FORBIDDEN, "cannot manage this account"));
    }
    Ok(t)
}

/// Fetch a class the actor may put accounts into: theirs, or one owned by an
/// account they manage.
async fn require_class(
    s: &Arc<AppState>,
    session: &Session,
    id: &str,
) -> Result<model::Class, Response> {
    let c =
        s.db.class_by_id(id)
            .await
            .map_err(|_| err(StatusCode::NOT_FOUND, "no such class"))?;
    if c.owner_id == session.user.id {
        return Ok(c);
    }
    let owner =
        s.db.user_by_id(&c.owner_id)
            .await
            .map_err(|_| err(StatusCode::NOT_FOUND, "no such class"))?;
    if !can_manage(&session.user, &owner) {
        return Err(err(StatusCode::FORBIDDEN, "cannot manage this class"));
    }
    Ok(c)
}

/// Fetch a class the actor may put members into: theirs, one they co-teach, or
/// one owned by an account they manage.
async fn require_class_open(
    s: &Arc<AppState>,
    session: &Session,
    id: &str,
) -> Result<model::Class, Response> {
    let forbidden = match require_class(s, session, id).await {
        Ok(c) => return Ok(c),
        Err(r) if r.status() == StatusCode::FORBIDDEN => {
            drop(r);
            true
        }
        Err(r) => return Err(r),
    };
    if forbidden && s.db.co_teaches(id, &session.user.id).await.unwrap_or(false) {
        return s
            .db
            .class_by_id(id)
            .await
            .map_err(|_| err(StatusCode::NOT_FOUND, "no such class"));
    }
    Err(err(StatusCode::FORBIDDEN, "cannot manage this class"))
}

/// Whether the actor may view a class's roster: owner, co-teacher, member, or
/// anyone who manages the owner.
async fn class_visible(s: &Arc<AppState>, session: &Session, c: &model::Class) -> bool {
    if c.owner_id == session.user.id || session.user.class_id == c.id {
        return true;
    }
    if s.db
        .co_teaches(&c.id, &session.user.id)
        .await
        .unwrap_or(false)
    {
        return true;
    }
    match s.db.user_by_id(&c.owner_id).await {
        Ok(owner) => can_manage(&session.user, &owner),
        Err(_) => false,
    }
}

/// `model::can_see` plus the database side of visibility: co-taught classes
/// link staff to members and to each other.
async fn can_see_db(s: &Arc<AppState>, actor: &User, target: &User) -> bool {
    model::can_see(actor, target)
        || s.db
            .shares_taught_class(actor, target)
            .await
            .unwrap_or(false)
}

async fn list_accounts(State(s): State<Arc<AppState>>, session: Session) -> Response {
    if !session.user.role.can_see_audit() && !session.user.role.can_create() {
        return err(StatusCode::FORBIDDEN, "not allowed");
    }
    match s.db.managed_users(&session.user).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

/// Users the caller may share with: their subtree, their ancestry, and classmates.
async fn share_targets(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match s.db.visible_users(&session.user).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn list_classes(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match s.db.classes_for(&session.user).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct ClassReq {
    name: String,
}

async fn create_class(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<ClassReq>,
) -> Response {
    if session.user.role != Role::Teacher {
        return err(StatusCode::FORBIDDEN, "teachers only");
    }
    let name = req.name.trim();
    if !model::valid_project_name(name) {
        return err(StatusCode::BAD_REQUEST, "invalid name");
    }
    let c = model::Class {
        id: model::new_id(),
        owner_id: session.user.id.clone(),
        name: name.to_string(),
        unmanaged: false,
        members: 0,
        teachers: 0,
        created_at: AppState::now(),
    };
    if let Err(e) = s.db.create_class(&c).await {
        return match e {
            DbError::Conflict => err(StatusCode::CONFLICT, "name taken"),
            other => db_resp(other),
        };
    }
    s.audit(
        "account",
        &session.user,
        "class_create",
        &c.name,
        "",
        &session.user.lineage,
    )
    .await;
    Json(json!(c)).into_response()
}

async fn rename_class(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<ClassReq>,
) -> Response {
    let c = match require_class(&s, &session, &id).await {
        Ok(c) => c,
        Err(r) => return r,
    };
    if c.unmanaged {
        return err(StatusCode::BAD_REQUEST, "cannot rename the unmanaged class");
    }
    let name = req.name.trim();
    if !model::valid_project_name(name) {
        return err(StatusCode::BAD_REQUEST, "invalid name");
    }
    match s.db.rename_class(&id, name).await {
        Ok(true) => {
            s.audit(
                "account",
                &session.user,
                "class_rename",
                name,
                "",
                &session.user.lineage,
            )
            .await;
            Json(json!({"ok": true})).into_response()
        }
        Ok(false) => err(StatusCode::NOT_FOUND, "no such class"),
        Err(DbError::Conflict) => err(StatusCode::CONFLICT, "name taken"),
        Err(e) => db_resp(e),
    }
}

async fn delete_class(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let c = match require_class(&s, &session, &id).await {
        Ok(c) => c,
        Err(r) => return r,
    };
    if c.unmanaged {
        return err(StatusCode::BAD_REQUEST, "cannot delete the unmanaged class");
    }
    let owner = match s.db.user_by_id(&c.owner_id).await {
        Ok(u) => u,
        Err(e) => return db_resp(e),
    };
    let fallback = match s.db.unmanaged_class(&owner).await {
        Ok(c) => c,
        Err(e) => return db_resp(e),
    };
    match s.db.delete_class(&id, &fallback.id).await {
        Ok(()) => {
            s.audit(
                "account",
                &session.user,
                "class_delete",
                &c.name,
                "",
                &session.user.lineage,
            )
            .await;
            Json(json!({"ok": true})).into_response()
        }
        Err(e) => db_resp(e),
    }
}

async fn list_class_teachers(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let c = match s.db.class_by_id(&id).await {
        Ok(c) => c,
        Err(_) => return err(StatusCode::NOT_FOUND, "no such class"),
    };
    if !class_visible(&s, &session, &c).await {
        return err(StatusCode::FORBIDDEN, "cannot see this class");
    }
    match s.db.class_teachers(&id).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct CoTeacherReq {
    username: String,
}

/// Attach an existing teacher account to the class as a co-teacher. Only the
/// main teacher (or anyone who can manage them) does this.
async fn add_class_teacher(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<CoTeacherReq>,
) -> Response {
    let c = match require_class(&s, &session, &id).await {
        Ok(c) => c,
        Err(r) => return r,
    };
    let t = match s.db.user_by_name(req.username.trim()).await {
        Ok((u, _)) => u,
        Err(_) => return err(StatusCode::NOT_FOUND, "unknown user"),
    };
    if t.role < Role::Teacher {
        return err(StatusCode::BAD_REQUEST, "teachers only");
    }
    if t.id == c.owner_id {
        return err(StatusCode::BAD_REQUEST, "already the main teacher");
    }
    if let Err(e) = s.db.class_teacher_add(&c.id, &t.id, AppState::now()).await {
        return db_resp(e);
    }
    s.audit(
        "account",
        &session.user,
        "class_teacher_add",
        &t.username,
        &c.name,
        &session.user.lineage,
    )
    .await;
    s.notify(
        &t.id,
        "co_teacher",
        json!({
            "class": c.id,
            "className": c.name,
            "from": session.user.username,
        }),
    )
    .await;
    Json(json!(t)).into_response()
}

async fn remove_class_teacher(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path((id, uid)): Path<(String, String)>,
) -> Response {
    let c = match require_class(&s, &session, &id).await {
        Ok(c) => c,
        Err(r) => return r,
    };
    match s.db.class_teacher_remove(&c.id, &uid).await {
        Ok(true) => {
            s.audit(
                "account",
                &session.user,
                "class_teacher_remove",
                &uid,
                &c.name,
                &session.user.lineage,
            )
            .await;
            Json(json!({"ok": true})).into_response()
        }
        Ok(false) => err(StatusCode::NOT_FOUND, "not a co-teacher"),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct CreateAccountReq {
    username: String,
    password: String,
    name: String,
    role: String,
    #[serde(default, rename = "studentId")]
    student_id: String,
    #[serde(default)]
    note: String,
    #[serde(default, rename = "classId")]
    class_id: String,
}

async fn create_account(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<CreateAccountReq>,
) -> Response {
    if !session.user.role.can_create() {
        return err(StatusCode::FORBIDDEN, "not allowed");
    }
    let want_class = req.class_id.trim();
    let role = match Role::parse(&req.role) {
        Some(r) if r < session.user.role && r != Role::Owner => r,
        // A teacher creates same-rank accounts only as co-teachers of a class
        // they own; without a class the usual rank rule applies.
        Some(Role::Teacher) if session.user.role == Role::Teacher && !want_class.is_empty() => {
            Role::Teacher
        }
        _ => return err(StatusCode::BAD_REQUEST, "cannot create that role"),
    };
    if role == Role::Student && session.user.role != Role::Teacher {
        return err(StatusCode::FORBIDDEN, "only teachers enroll students");
    }
    if !model::valid_username(&req.username) {
        return err(StatusCode::BAD_REQUEST, "invalid username");
    }
    if !model::valid_password(&req.password) {
        return err(
            StatusCode::BAD_REQUEST,
            "password must be at least 8 characters",
        );
    }
    let name = req.name.trim();
    if name.is_empty() || name.len() > 64 {
        return err(StatusCode::BAD_REQUEST, "invalid name");
    }
    let note: String = req.note.chars().take(20).collect();
    let student_id: String = req.student_id.trim().chars().take(32).collect();
    let mut co_class: Option<model::Class> = None;
    let class_id = if !want_class.is_empty() {
        if role >= Role::Teacher {
            // Staff never join a class as members; a class id means the new
            // account co-teaches it, which only the main teacher may set up.
            let c = match require_class(&s, &session, want_class).await {
                Ok(c) => c,
                Err(r) => return r,
            };
            co_class = Some(c);
            String::new()
        } else {
            match require_class_open(&s, &session, want_class).await {
                Ok(c) => c.id,
                Err(r) => return r,
            }
        }
    } else if role == Role::Student {
        match s.db.unmanaged_class(&session.user).await {
            Ok(c) => c.id,
            Err(e) => return db_resp(e),
        }
    } else {
        String::new()
    };
    let hash = match auth::hash_password(&req.password) {
        Ok(h) => h,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    };
    let u = User {
        id: model::new_id(),
        username: req.username.clone(),
        display_name: name.to_string(),
        role,
        role_name: role.as_str().into(),
        student_id,
        note,
        disabled: false,
        avatar: String::new(),
        quota_bytes: 0,
        created_by: session.user.id.clone(),
        class_id,
        lineage: format!("{}{}/", session.user.lineage, session.user.id),
        created_at: AppState::now(),
        last_login: 0,
    };
    if let Err(e) = s.db.create_user(&u, &hash).await {
        return match e {
            DbError::Conflict => err(StatusCode::CONFLICT, "username taken"),
            other => db_resp(other),
        };
    }
    if let Some(c) = co_class {
        if let Err(e) = s.db.class_teacher_add(&c.id, &u.id, AppState::now()).await {
            return db_resp(e);
        }
        s.notify(
            &u.id,
            "co_teacher",
            json!({
                "class": c.id,
                "className": c.name,
                "from": session.user.username,
            }),
        )
        .await;
    }
    s.audit(
        "account",
        &session.user,
        "create_account",
        &u.username,
        &format!("role={}", u.role_name),
        &u.lineage,
    )
    .await;
    Json(json!(u)).into_response()
}

#[derive(Deserialize)]
struct InviteReq {
    role: String,
    #[serde(default)]
    username: String,
    #[serde(default)]
    name: String,
}

async fn create_invite(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<InviteReq>,
) -> Response {
    if !session.user.role.can_create() {
        return err(StatusCode::FORBIDDEN, "not allowed");
    }
    let role = match Role::parse(&req.role) {
        Some(r) if r < session.user.role && r != Role::Owner => r,
        _ => return err(StatusCode::BAD_REQUEST, "cannot create that role"),
    };
    if role == Role::Student && session.user.role != Role::Teacher {
        return err(StatusCode::FORBIDDEN, "only teachers enroll students");
    }
    let username = req.username.trim();
    if !username.is_empty() && !model::valid_username(username) {
        return err(StatusCode::BAD_REQUEST, "invalid username");
    }
    let name = req.name.trim();
    if name.len() > 64 {
        return err(StatusCode::BAD_REQUEST, "invalid name");
    }
    let code = model::new_token();
    let now = AppState::now();
    let inv = InviteCode {
        id: model::new_id(),
        code_hash: model::token_hash(&code),
        created_by: session.user.id.clone(),
        role: role.as_str().into(),
        preset_username: username.into(),
        preset_name: name.into(),
        used_by: String::new(),
        used_at: 0,
        expires_at: now + 7 * 86400,
        revoked: false,
        created_at: now,
    };
    if let Err(e) = s.db.invite_create(&inv).await {
        return db_resp(e);
    }
    s.audit(
        "account",
        &session.user,
        "invite",
        &inv.preset_username,
        &format!("role={}", inv.role),
        &session.user.lineage,
    )
    .await;
    Json(json!({"code": code, "invite": inv})).into_response()
}

async fn list_invites(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match s.db.invites_by_creator(&session.user.id).await {
        Ok(v) => {
            let mut out = Vec::with_capacity(v.len());
            for i in &v {
                let mut j = serde_json::to_value(i).unwrap_or_default();
                if !i.used_by.is_empty() {
                    if let Ok(u) = s.db.user_by_id(&i.used_by).await {
                        j["usedByUsername"] = json!(u.username);
                        j["usedByName"] = json!(u.display_name);
                    }
                }
                out.push(j);
            }
            Json(json!(out)).into_response()
        }
        Err(e) => db_resp(e),
    }
}

async fn revoke_invite(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    match s.db.invite_revoke(&id, &session.user.id).await {
        Ok(true) => {
            s.audit(
                "account",
                &session.user,
                "invite_revoke",
                &id,
                "",
                &session.user.lineage,
            )
            .await;
            Json(json!({"ok": true})).into_response()
        }
        Ok(false) => err(StatusCode::NOT_FOUND, "unknown invite"),
        Err(e) => db_resp(e),
    }
}

async fn invite_preview(
    State(s): State<Arc<AppState>>,
    parts: axum::http::request::Parts,
    Path(code): Path<String>,
) -> Response {
    let ip = client_ip(&s, &parts);
    if let Some(wait) = login_throttle(&s, ip) {
        return err(
            StatusCode::TOO_MANY_REQUESTS,
            &format!("too many attempts, retry in {wait}s"),
        );
    }
    match s.db.invite_by_hash(&model::token_hash(&code)).await {
        Ok(i) if i.used_by.is_empty() && !i.revoked && i.expires_at > AppState::now() => {
            Json(json!({"username": i.preset_username, "name": i.preset_name})).into_response()
        }
        Ok(_) => err(StatusCode::GONE, "invite expired"),
        Err(_) => {
            login_failed(&s, ip);
            err(StatusCode::NOT_FOUND, "unknown invite")
        }
    }
}

#[derive(Deserialize)]
struct RedeemReq {
    #[serde(default)]
    username: String,
    #[serde(default)]
    name: String,
    password: String,
}

async fn redeem_invite(
    State(s): State<Arc<AppState>>,
    parts: axum::http::request::Parts,
    Path(code): Path<String>,
    Json(req): Json<RedeemReq>,
) -> Response {
    let ip = client_ip(&s, &parts);
    if let Some(wait) = login_throttle(&s, ip) {
        return err(
            StatusCode::TOO_MANY_REQUESTS,
            &format!("too many attempts, retry in {wait}s"),
        );
    }
    let hash = model::token_hash(&code);
    let inv = match s.db.invite_by_hash(&hash).await {
        Ok(i) => i,
        Err(_) => {
            login_failed(&s, ip);
            return err(StatusCode::NOT_FOUND, "unknown invite");
        }
    };
    let now = AppState::now();
    if !inv.used_by.is_empty() || inv.revoked || inv.expires_at <= now {
        return err(StatusCode::GONE, "invite expired");
    }
    let inviter = match s.db.user_by_id(&inv.created_by).await {
        Ok(u) => u,
        Err(e) => return db_resp(e),
    };
    let inv_role = Role::parse(&inv.role).unwrap_or(Role::Student);
    let still_valid = if inv_role == Role::Student {
        inviter.role == Role::Teacher
    } else {
        inviter.role.can_create() && inv_role < inviter.role
    };
    if !still_valid {
        return err(StatusCode::GONE, "invite expired");
    }
    let username = if inv.preset_username.is_empty() {
        req.username.trim().to_string()
    } else {
        inv.preset_username.clone()
    };
    let name = if inv.preset_name.is_empty() {
        req.name.trim().to_string()
    } else {
        inv.preset_name.clone()
    };
    if !model::valid_username(&username) {
        return err(StatusCode::BAD_REQUEST, "invalid username");
    }
    if name.is_empty() {
        return err(StatusCode::BAD_REQUEST, "invalid name");
    }
    if !model::valid_password(&req.password) {
        return err(
            StatusCode::BAD_REQUEST,
            "password must be at least 8 characters",
        );
    }
    if s.db.user_by_name(&username).await.is_ok() {
        return err(StatusCode::CONFLICT, "username taken");
    }
    let uid = model::new_id();
    match s.db.invite_use(&hash, &uid, now).await {
        Ok(true) => {}
        Ok(false) => return err(StatusCode::GONE, "invite expired"),
        Err(e) => return db_resp(e),
    }
    let pw = match auth::hash_password(&req.password) {
        Ok(h) => h,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    };
    let role = Role::parse(&inv.role).unwrap_or(Role::Student);
    let class_id = if role == Role::Student {
        match s.db.unmanaged_class(&inviter).await {
            Ok(c) => c.id,
            Err(e) => return db_resp(e),
        }
    } else {
        String::new()
    };
    let u = User {
        id: uid,
        username: username.clone(),
        display_name: name,
        role,
        role_name: inv.role.clone(),
        student_id: String::new(),
        note: String::new(),
        disabled: false,
        avatar: String::new(),
        quota_bytes: 0,
        created_by: inv.created_by.clone(),
        class_id,
        lineage: format!("{}{}/", inviter.lineage, inviter.id),
        created_at: now,
        last_login: 0,
    };
    if let Err(e) = s.db.create_user(&u, &pw).await {
        let _ = s.db.invite_unuse(&hash).await;
        return match e {
            DbError::Conflict => err(StatusCode::CONFLICT, "username taken"),
            other => db_resp(other),
        };
    }
    login_ok(&s, ip);
    s.audit(
        "account",
        &u,
        "redeem",
        &u.username,
        &format!("invite by {}", inviter.username),
        &u.lineage,
    )
    .await;
    session_response(&s, &parts, &u, &ip).await
}

#[derive(Deserialize)]
struct ResetReq {
    password: String,
}

async fn reset_password(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<ResetReq>,
) -> Response {
    let target = match require_manager(&s, &session, &id).await {
        Ok(t) => t,
        Err(r) => return r,
    };
    if !model::valid_password(&req.password) {
        return err(
            StatusCode::BAD_REQUEST,
            "password must be at least 8 characters",
        );
    }
    let h = match auth::hash_password(&req.password) {
        Ok(h) => h,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    };
    if let Err(e) = s.db.set_password(&id, &h).await {
        return db_resp(e);
    }
    let _ = s.db.delete_user_sessions(&id).await;
    s.audit(
        "account",
        &session.user,
        "reset_password",
        &target.username,
        "",
        &target.lineage,
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

#[derive(Deserialize)]
struct DeleteAccountReq {
    password: String,
}

async fn delete_account(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<DeleteAccountReq>,
) -> Response {
    let target = match require_manager(&s, &session, &id).await {
        Ok(t) => t,
        Err(r) => return r,
    };
    let (_, hash) = match s.db.user_by_name(&session.user.username).await {
        Ok(v) => v,
        Err(e) => return db_resp(e),
    };
    if !auth::verify_password(&hash, &req.password) {
        return err(StatusCode::FORBIDDEN, "current password wrong");
    }
    match s.db.projects_by_owner(&id).await {
        Ok(ps) => {
            for p in &ps {
                purge_project(&s, p).await;
            }
        }
        Err(e) => return db_resp(e),
    }
    match s.db.folders_by_owner(&id).await {
        Ok(fs) => {
            for f in &fs {
                let _ = s.db.delete_folder(&f.id).await;
            }
        }
        Err(e) => return db_resp(e),
    }
    if let Err(e) = s.db.delete_user(&id).await {
        return db_resp(e);
    }
    if !target.avatar.is_empty() {
        let _ = s.blobs.delete(&target.avatar).await;
    }
    s.audit(
        "account",
        &session.user,
        "delete",
        &target.username,
        "",
        &target.lineage,
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

#[derive(Deserialize)]
struct CascadeCountQuery {
    disabled: bool,
}

async fn cascade_count(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Query(q): Query<CascadeCountQuery>,
) -> Response {
    let target = match require_manager(&s, &session, &id).await {
        Ok(t) => t,
        Err(r) => return r,
    };
    if target.role != Role::Teacher {
        return err(StatusCode::BAD_REQUEST, "not a teacher");
    }
    match s.db.teacher_cascade_count(&id, q.disabled).await {
        Ok(count) => Json(json!({"count": count})).into_response(),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct StatusReq {
    disabled: bool,
    #[serde(default)]
    cascade: bool,
}

async fn set_status(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<StatusReq>,
) -> Response {
    let target = match require_manager(&s, &session, &id).await {
        Ok(t) => t,
        Err(r) => return r,
    };
    if req.cascade && target.role != Role::Teacher {
        return err(
            StatusCode::BAD_REQUEST,
            "cascade is only valid for teachers",
        );
    }
    let mut cascaded = Vec::new();
    if target.role == Role::Teacher {
        match s
            .db
            .set_teacher_disabled(&id, req.disabled, req.cascade)
            .await
        {
            Ok(v) => cascaded = v,
            Err(e) => return db_resp(e),
        }
    } else {
        if let Err(e) = s.db.set_user_disabled(&id, req.disabled).await {
            return db_resp(e);
        }
        if req.disabled {
            let _ = s.db.delete_user_sessions(&id).await;
        }
    }
    let detail = if target.role == Role::Teacher {
        if req.cascade {
            format!("cascade {} student accounts", cascaded.len())
        } else {
            "teacher only".into()
        }
    } else {
        String::new()
    };
    s.audit(
        "account",
        &session.user,
        if req.disabled { "disable" } else { "enable" },
        &target.username,
        &detail,
        &target.lineage,
    )
    .await;
    for student in cascaded {
        s.audit(
            "account",
            &session.user,
            if req.disabled {
                "disable_cascade"
            } else {
                "enable_cascade"
            },
            &student.username,
            &format!("teacher {}", target.username),
            &student.lineage,
        )
        .await;
    }
    Json(json!({"ok": true})).into_response()
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct UpdateAccountReq {
    username: Option<String>,
    name: Option<String>,
    role: Option<String>,
    student_id: Option<String>,
    note: Option<String>,
    #[serde(rename = "quotaBytes")]
    quota_bytes: Option<i64>,
    #[serde(rename = "classId")]
    class_id: Option<String>,
}

async fn update_account(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<UpdateAccountReq>,
) -> Response {
    let mut target = match require_manager(&s, &session, &id).await {
        Ok(t) => t,
        Err(r) => return r,
    };
    let mut detail: Vec<&str> = Vec::new();
    if let Some(username) = req.username {
        let username = username.trim();
        if !model::valid_username(username) {
            return err(StatusCode::BAD_REQUEST, "invalid username");
        }
        if username != target.username {
            target.username = username.to_string();
            detail.push("username");
        }
    }
    if let Some(name) = req.name {
        let name = name.trim();
        if name.is_empty() || name.len() > 64 {
            return err(StatusCode::BAD_REQUEST, "invalid name");
        }
        if name != target.display_name {
            target.display_name = name.to_string();
            detail.push("name");
        }
    }
    if let Some(role) = req.role {
        let role = match Role::parse(&role) {
            Some(r) if r < session.user.role && r != Role::Owner => r,
            _ => return err(StatusCode::BAD_REQUEST, "cannot set that role"),
        };
        if role != target.role {
            if target.role >= Role::Teacher && role < Role::Teacher {
                let _ = s.db.class_teacher_purge(&target.id).await;
            }
            target.role = role;
            target.role_name = role.as_str().into();
            if role >= Role::Teacher && !target.class_id.is_empty() {
                target.class_id = String::new();
                detail.push("class");
            }
            detail.push("role");
        }
    }
    if let Some(student_id) = req.student_id {
        let student_id: String = student_id.trim().chars().take(32).collect();
        if student_id != target.student_id {
            target.student_id = student_id;
            detail.push("studentId");
        }
    }
    if let Some(note) = req.note {
        let note: String = note.chars().take(20).collect();
        if note != target.note {
            target.note = note;
            detail.push("note");
        }
    }
    if let Some(q) = req.quota_bytes {
        if q < 0 {
            return err(StatusCode::BAD_REQUEST, "quota must be zero or more");
        }
        if q != target.quota_bytes {
            target.quota_bytes = q;
            detail.push("quota");
        }
    }
    if let Some(cid) = req.class_id {
        if target.role >= Role::Teacher {
            return err(
                StatusCode::BAD_REQUEST,
                "only students and mods join classes",
            );
        }
        let c = match require_class_open(&s, &session, cid.trim()).await {
            Ok(c) => c,
            Err(r) => return r,
        };
        if c.id != target.class_id {
            target.class_id = c.id;
            detail.push("class");
        }
    }
    if !detail.is_empty() {
        if let Err(e) = s.db.update_user(&target).await {
            return match e {
                DbError::Conflict => err(StatusCode::CONFLICT, "username taken"),
                other => db_resp(other),
            };
        }
        s.audit(
            "account",
            &session.user,
            "update_account",
            &target.username,
            &detail.join(","),
            &target.lineage,
        )
        .await;
    }
    Json(json!(target)).into_response()
}

#[derive(Deserialize)]
struct AuditQuery {
    #[serde(default = "dscope")]
    scope: String,
    #[serde(default = "dlimit")]
    limit: i64,
    #[serde(default)]
    offset: i64,
    #[serde(default)]
    action: String,
    #[serde(default)]
    actor: String,
    #[serde(default)]
    from: i64,
    #[serde(default)]
    to: i64,
}
fn dscope() -> String {
    "account".into()
}
fn dlimit() -> i64 {
    200
}

async fn audit(
    State(s): State<Arc<AppState>>,
    session: Session,
    Query(q): Query<AuditQuery>,
) -> Response {
    if !session.user.role.can_see_audit() {
        return err(StatusCode::FORBIDDEN, "not allowed");
    }
    let scope = match q.scope.as_str() {
        "account" => "account",
        "project" => {
            if session.user.role != Role::Owner {
                return err(StatusCode::FORBIDDEN, "project logs are owner only");
            }
            "project"
        }
        _ => return err(StatusCode::BAD_REQUEST, "bad scope"),
    };
    let subtree = if session.user.role == Role::Owner {
        None
    } else {
        Some(session.user.id.as_str())
    };
    let f = AuditFilter {
        action: q.action,
        actor: q.actor,
        from: q.from,
        to: q.to,
        limit: q.limit.clamp(1, 1000),
        offset: q.offset.max(0),
    };
    match s.db.audit_list(scope, subtree, &f).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

/// Owner-only reset for runaway logs: drops every entry in one scope.
async fn wipe_audit(
    State(s): State<Arc<AppState>>,
    session: Session,
    Query(q): Query<AuditQuery>,
) -> Response {
    if session.user.role != Role::Owner {
        return err(StatusCode::FORBIDDEN, "owner only");
    }
    let scope = match q.scope.as_str() {
        "account" | "project" => q.scope.as_str(),
        _ => return err(StatusCode::BAD_REQUEST, "bad scope"),
    };
    match s.db.audit_wipe(scope).await {
        Ok(()) => {
            s.audit(
                "account",
                &session.user,
                "audit_wipe",
                scope,
                "",
                &session.user.lineage,
            )
            .await;
            Json(json!({"ok": true})).into_response()
        }
        Err(e) => db_resp(e),
    }
}

/// Storage pools and per-account usage for admins: media/blob bytes with the
/// filesystem total when it can be known, plus the database size.
async fn storage_stats(State(s): State<Arc<AppState>>, session: Session) -> Response {
    if session.user.role < Role::Admin {
        return err(StatusCode::FORBIDDEN, "admin only");
    }
    let mut pools: Vec<Value> = Vec::new();
    for (name, used, total) in s.blobs.pool_stats().await.unwrap_or_default() {
        pools.push(json!({"id": name, "used": used, "total": total}));
    }
    let db_bytes = s.db.db_size().await.unwrap_or_default().unwrap_or(0);
    let mut users = Vec::new();
    if let Ok(list) = s.db.managed_users(&session.user).await {
        for u in list {
            let bytes = crate::cas::usage_owner(&s, &u).await;
            users.push(json!({
                "id": u.id,
                "username": u.username,
                "name": u.display_name,
                "bytes": bytes,
            }));
        }
    }
    pools.push(json!({"id": "database", "used": db_bytes, "total": 0}));
    let quota_gb: f64 =
        s.db.setting_get("storage_quota_gb")
            .await
            .ok()
            .flatten()
            .and_then(|v| v.parse().ok())
            .unwrap_or(0.0);
    Json(json!({
        "pools": pools,
        "users": users,
        "gate": {
            "mode": s.db.setting_get("storage_gate_mode").await.ok().flatten().unwrap_or_else(|| "off".into()),
            "value": s.db.setting_get("storage_gate_value").await.ok().flatten().and_then(|v| v.parse::<f64>().ok()).unwrap_or(0.0),
            "quotaGb": quota_gb,
            "tripped": storage_gate_msg(&s).await.is_some(),
        },
    }))
    .into_response()
}

/// Optional owner-configured storage gate: when free space drops below the
/// threshold, upload and render routes refuse work before bytes flow.
/// `mode` is "off", "percent" (free ratio under value) or "gb" (free bytes
/// under value GB). Object pools reporting total=0 are unmeasurable unless a
/// notional `storage_quota_gb` is configured.
async fn storage_gate_msg(s: &Arc<AppState>) -> Option<String> {
    let mode = s.db.setting_get("storage_gate_mode").await.ok()??;
    if mode == "off" {
        return None;
    }
    let value: f64 =
        s.db.setting_get("storage_gate_value")
            .await
            .ok()??
            .parse()
            .ok()?;
    if value <= 0.0 {
        return None;
    }
    let quota_gb: f64 =
        s.db.setting_get("storage_quota_gb")
            .await
            .ok()
            .flatten()
            .and_then(|v| v.parse().ok())
            .unwrap_or(0.0);
    for (name, used, total) in s.blobs.pool_stats().await.unwrap_or_default() {
        let mut total = total as f64;
        if total <= 0.0 {
            if quota_gb <= 0.0 {
                continue;
            }
            total = quota_gb * 1024.0 * 1024.0 * 1024.0;
        }
        let free = (total - used as f64).max(0.0);
        let tripped = match mode.as_str() {
            "percent" => free / total * 100.0 < value,
            "gb" => free < value * 1024.0 * 1024.0 * 1024.0,
            _ => false,
        };
        if tripped {
            return Some(format!("storage pool '{name}' is nearly full"));
        }
    }
    None
}

async fn storage_gate(s: &Arc<AppState>) -> Option<Response> {
    storage_gate_msg(s)
        .await
        .map(|m| err(StatusCode::INSUFFICIENT_STORAGE, &m))
}

/// Admin trigger: replicated storage copies objects a node is missing.
async fn storage_resync(State(s): State<Arc<AppState>>, session: Session) -> Response {
    if session.user.role < Role::Admin {
        return err(StatusCode::FORBIDDEN, "admin only");
    }
    match s.blobs.resync().await {
        Ok((checked, copied)) => {
            Json(json!({"ok": true, "checked": checked, "copied": copied})).into_response()
        }
        Err(e) => err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    }
}

// ---------- progress checklists ----------

const PROGRESS_MAX_ITEMS: usize = 200;
const PROGRESS_MAX_DEPTH: usize = 6;

#[derive(Deserialize)]
struct ProgressBody {
    items: Vec<ProgressItem>,
}

fn progress_item(title: &str, children: Vec<ProgressItem>) -> ProgressItem {
    ProgressItem {
        id: model::new_id(),
        title: title.into(),
        done: false,
        children,
    }
}

fn default_progress_items() -> Vec<ProgressItem> {
    vec![
        progress_item(
            "Plan",
            vec![
                progress_item("Choose an idea", vec![]),
                progress_item("Write the script", vec![]),
                progress_item("Plan the shots", vec![]),
            ],
        ),
        progress_item(
            "Film",
            vec![
                progress_item("Record the scenes", vec![]),
                progress_item("Check the footage", vec![]),
            ],
        ),
        progress_item(
            "Edit",
            vec![
                progress_item("Assemble the edit", vec![]),
                progress_item("Add sound and titles", vec![]),
            ],
        ),
        progress_item(
            "Finish",
            vec![
                progress_item("Review the final cut", vec![]),
                progress_item("Export the film", vec![]),
            ],
        ),
    ]
}

fn progress_body(items: &[ProgressItem]) -> String {
    serde_json::to_string(&json!({"items": items})).unwrap_or_else(|_| "{\"items\":[]}".into())
}

fn parse_progress_body(body: &str) -> Vec<ProgressItem> {
    serde_json::from_str::<ProgressBody>(body)
        .map(|b| b.items)
        .unwrap_or_default()
}

fn clean_progress_items(
    items: &mut [ProgressItem],
    depth: usize,
    count: &mut usize,
    ids: &mut std::collections::HashSet<String>,
    template: bool,
) -> Result<(), Response> {
    if depth > PROGRESS_MAX_DEPTH {
        return Err(err(StatusCode::BAD_REQUEST, "progress nesting too deep"));
    }
    for item in items.iter_mut() {
        *count += 1;
        if *count > PROGRESS_MAX_ITEMS {
            return Err(err(StatusCode::BAD_REQUEST, "too many progress items"));
        }
        let title = item.title.trim();
        if title.is_empty() || title.chars().count() > 100 {
            return Err(err(StatusCode::BAD_REQUEST, "bad progress item title"));
        }
        item.title = title.into();
        item.id = item.id.trim().into();
        if item.id.is_empty() {
            item.id = model::new_id();
        } else if item.id.len() > 64
            || !item
                .id
                .chars()
                .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
        {
            return Err(err(StatusCode::BAD_REQUEST, "bad progress item id"));
        }
        if !ids.insert(item.id.clone()) {
            return Err(err(StatusCode::BAD_REQUEST, "duplicate progress item id"));
        }
        if template {
            item.done = false;
        }
        clean_progress_items(&mut item.children, depth + 1, count, ids, template)?;
    }
    Ok(())
}

fn validate_progress_items(items: &mut [ProgressItem], template: bool) -> Result<(), Response> {
    clean_progress_items(
        items,
        1,
        &mut 0,
        &mut std::collections::HashSet::new(),
        template,
    )
}

async fn progress_template_items(db: &Arc<dyn Db>, user_id: &str) -> Vec<ProgressItem> {
    match db.progress_template_get(user_id).await {
        Ok(Some(body)) => parse_progress_body(&body),
        _ => default_progress_items(),
    }
}

async fn progress_template_body(db: &Arc<dyn Db>, user_id: &str) -> String {
    progress_body(&progress_template_items(db, user_id).await)
}

async fn get_progress_template(State(s): State<Arc<AppState>>, session: Session) -> Response {
    let items = progress_template_items(&s.db, &session.user.id).await;
    Json(json!({"items": items})).into_response()
}

async fn put_progress_template(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<ProgressBody>,
) -> Response {
    let mut items = req.items;
    if let Err(r) = validate_progress_items(&mut items, true) {
        return r;
    }
    if let Err(e) =
        s.db.progress_template_set(&session.user.id, &progress_body(&items), AppState::now())
            .await
    {
        return db_resp(e);
    }
    s.audit(
        "account",
        &session.user,
        "progress_template",
        &session.user.username,
        "",
        "",
    )
    .await;
    Json(json!({"items": items})).into_response()
}

async fn seed_project_progress(
    s: &Arc<AppState>,
    project_id: &str,
    owner_id: &str,
) -> DbResult<()> {
    let body = progress_template_body(&s.db, owner_id).await;
    s.db.project_progress_set(project_id, &body, AppState::now())
        .await
}

fn reset_progress_done(items: &mut [ProgressItem]) {
    for item in items {
        item.done = false;
        reset_progress_done(&mut item.children);
    }
}

async fn copy_or_seed_project_progress(
    s: &Arc<AppState>,
    source_id: &str,
    project_id: &str,
    owner_id: &str,
) -> DbResult<()> {
    match s.db.project_progress_get(source_id).await? {
        Some(body) => {
            let mut items = parse_progress_body(&body);
            reset_progress_done(&mut items);
            s.db.project_progress_set(project_id, &progress_body(&items), AppState::now())
                .await
        }
        None => seed_project_progress(s, project_id, owner_id).await,
    }
}

async fn get_project_progress(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    if let Err(r) = project_access(&s, &session, &id).await {
        return r;
    }
    match s.db.project_progress_get(&id).await {
        Ok(Some(body)) => Json(json!({"items": parse_progress_body(&body)})).into_response(),
        Ok(None) => Json(json!({"items": []})).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn put_project_progress(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<ProgressBody>,
) -> Response {
    let p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let mut items = req.items;
    if let Err(r) = validate_progress_items(&mut items, false) {
        return r;
    }
    for item in &mut items {
        refresh_progress_done(item);
    }
    if let Err(e) =
        s.db.project_progress_set(&id, &progress_body(&items), AppState::now())
            .await
    {
        return db_resp(e);
    }
    s.audit(
        "project",
        &session.user,
        "progress_edit",
        &p.display_name,
        "",
        &p.id,
    )
    .await;
    Json(json!({"items": items})).into_response()
}

fn refresh_progress_done(item: &mut ProgressItem) -> bool {
    let mut children_done = true;
    for child in &mut item.children {
        if !refresh_progress_done(child) {
            children_done = false;
        }
    }
    if !item.children.is_empty() {
        item.done = children_done;
    }
    item.done
}

fn progress_mark_subtree(item: &mut ProgressItem, done: bool) {
    item.done = done;
    for child in &mut item.children {
        progress_mark_subtree(child, done);
    }
}

fn progress_mark_item(items: &mut [ProgressItem], id: &str, done: bool) -> Option<String> {
    for item in items.iter_mut() {
        if item.id == id {
            progress_mark_subtree(item, done);
            return Some(item.title.clone());
        }
        if let Some(title) = progress_mark_item(&mut item.children, id, done) {
            return Some(title);
        }
    }
    None
}

#[derive(Deserialize)]
struct ProgressDoneReq {
    done: bool,
}

async fn set_progress_item_done(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path((id, item_id)): Path<(String, String)>,
    Json(req): Json<ProgressDoneReq>,
) -> Response {
    let p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let body = match s.db.project_progress_get(&id).await {
        Ok(Some(body)) => body,
        Ok(None) => return err(StatusCode::NOT_FOUND, "no progress checklist"),
        Err(e) => return db_resp(e),
    };
    let mut items = parse_progress_body(&body);
    let title = match progress_mark_item(&mut items, &item_id, req.done) {
        Some(title) => title,
        None => return err(StatusCode::NOT_FOUND, "no progress item"),
    };
    for item in &mut items {
        refresh_progress_done(item);
    }
    if let Err(e) =
        s.db.project_progress_set(&id, &progress_body(&items), AppState::now())
            .await
    {
        return db_resp(e);
    }
    s.audit(
        "project",
        &session.user,
        if req.done {
            "progress_done"
        } else {
            "progress_undone"
        },
        &p.display_name,
        &title,
        &p.id,
    )
    .await;
    Json(json!({"items": items})).into_response()
}

// ---------- projects ----------

fn project_listing(
    p: &Project,
    access: &str,
    relationship: &str,
    owner_name: &str,
    take_over: bool,
) -> Value {
    let mut v = serde_json::to_value(p).unwrap_or_default();
    if let Some(o) = v.as_object_mut() {
        o.insert("access".into(), json!(access));
        o.insert("relationship".into(), json!(relationship));
        o.insert("ownerName".into(), json!(owner_name));
        o.insert("takeOver".into(), json!(take_over));
    }
    v
}

fn progress_counts(items: &[ProgressItem]) -> (usize, usize) {
    let mut total = 0;
    let mut done = 0;
    fn walk(item: &ProgressItem, total: &mut usize, done: &mut usize) {
        if item.children.is_empty() {
            *total += 1;
            if item.done {
                *done += 1;
            }
        } else {
            for child in &item.children {
                walk(child, total, done);
            }
        }
    }
    for item in items {
        walk(item, &mut total, &mut done);
    }
    (total, done)
}

async fn attach_progress_listing(s: &Arc<AppState>, row: &mut Value, project_id: &str) {
    let (total, done) = match s.db.project_progress_get(project_id).await {
        Ok(Some(body)) => progress_counts(&parse_progress_body(&body)),
        _ => (0, 0),
    };
    if let Some(o) = row.as_object_mut() {
        o.insert("progressTotal".into(), json!(total));
        o.insert("progressDone".into(), json!(done));
    }
}

fn owner_label(username: &str, name: &str) -> String {
    if name.is_empty() {
        username.into()
    } else {
        name.into()
    }
}

async fn list_projects(State(s): State<Arc<AppState>>, session: Session) -> Response {
    let mut v = match s.db.projects_by_owner(&session.user.id).await {
        Ok(v) => v,
        Err(e) => return db_resp(e),
    };
    let hidden: std::collections::HashSet<String> =
        s.db.hidden_assignment_projects(&session.user.id)
            .await
            .unwrap_or_default()
            .into_iter()
            .collect();
    if !hidden.is_empty() {
        v.retain(|p| !hidden.contains(&p.id));
    }
    let mut out = Vec::new();
    for p in &v {
        let mut row = project_listing(p, "owner", "own", "", false);
        attach_progress_listing(&s, &mut row, &p.id).await;
        out.push(row);
    }
    let foreign = match s.db.foreign_projects_visible(&session.user).await {
        Ok(v) => v,
        Err(e) => return db_resp(e),
    };
    for f in foreign {
        let access = if f.share_level == "edit" && !f.project.template {
            "edit"
        } else {
            "view"
        };
        let name = owner_label(&f.owner_username, &f.owner_name);
        let mut row = project_listing(
            &f.project,
            access,
            &f.relationship,
            &name,
            session.user.role == Role::Owner || f.in_subtree,
        );
        attach_progress_listing(&s, &mut row, &f.project.id).await;
        out.push(row);
    }
    Json(json!(out)).into_response()
}

/// A managed account's projects, for the Manage > Accounts drill-down. Entries
/// are read-only for the caller; taking over is the only write path into them.
async fn account_projects(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let target = match require_manager(&s, &session, &id).await {
        Ok(t) => t,
        Err(r) => return r,
    };
    let ps = match s.db.projects_by_owner(&target.id).await {
        Ok(v) => v,
        Err(e) => return db_resp(e),
    };
    let take_over = session.user.role == Role::Owner
        || s.db
            .user_in_subtree(&session.user, &target.id)
            .await
            .unwrap_or(false);
    let mut out: Vec<Value> = Vec::new();
    for p in &ps {
        let mut j = serde_json::to_value(p).unwrap_or_default();
        j["access"] = json!("view");
        j["takeOver"] = json!(take_over);
        attach_progress_listing(&s, &mut j, &p.id).await;
        out.push(j);
    }
    Json(json!(out)).into_response()
}

#[derive(Deserialize)]
struct CreateProjectReq {
    name: String,
    #[serde(default, rename = "displayName")]
    display_name: String,
    #[serde(default, rename = "folderId")]
    folder_id: String,
}

async fn create_project(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<CreateProjectReq>,
) -> Response {
    let name = match files::valid_project_name_or_err(&req.name) {
        Ok(n) => n,
        Err(_) => {
            return err(
                StatusCode::BAD_REQUEST,
                "project name: letters, digits, space, _ . - (max 64)",
            )
        }
    };
    if name.starts_with('.') || name.starts_with('-') {
        return err(
            StatusCode::BAD_REQUEST,
            "project name cannot start with . or -",
        );
    }
    let display = if req.display_name.trim().is_empty() {
        name.clone()
    } else {
        req.display_name.trim().chars().take(100).collect()
    };
    let folder_id = req.folder_id.trim().to_string();
    if !folder_id.is_empty() {
        match s.db.folder_by_id(&folder_id).await {
            Ok(f) if f.owner_id == session.user.id => {}
            Ok(_) => return err(StatusCode::FORBIDDEN, "not your folder"),
            Err(_) => return err(StatusCode::NOT_FOUND, "no such folder"),
        }
    }
    let id = model::new_id();
    let dir = files::rel_project_dir(&session.user.username, &session.user.id, &name, &id);
    for f in files::PROJECT_FOLDERS {
        if let Err(e) = s.blobs.mkdir(&format!("{dir}/{f}")).await {
            return err(StatusCode::INTERNAL_SERVER_ERROR, &e);
        }
    }
    let p = Project {
        id: id.clone(),
        owner_id: session.user.id.clone(),
        name,
        display_name: display,
        dir,
        folder_id,
        created_at: AppState::now(),
        last_activity: AppState::now(),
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
    if let Err(e) = s.db.create_project(&p).await {
        let _ = s.blobs.delete_prefix(&p.dir).await;
        return db_resp(e);
    }
    if let Err(e) = seed_project_progress(&s, &p.id, &session.user.id).await {
        let _ = s.db.delete_project(&p.id).await;
        let _ = s.blobs.delete_prefix(&p.dir).await;
        return db_resp(e);
    }
    s.audit(
        "project",
        &session.user,
        "create_project",
        &p.display_name,
        "",
        "",
    )
    .await;
    auto_share_apply(&s, &p, &session.user).await;
    Json(json!(p)).into_response()
}

async fn auto_share_apply(s: &Arc<AppState>, p: &Project, creator: &User) {
    let lists = match s.db.auto_shares_all().await {
        Ok(v) => v,
        Err(_) => return,
    };
    let now = AppState::now();
    for a in lists {
        let accepted = a.owner_id == creator.id || lineage_has(&creator.lineage, &a.owner_id);
        if a.status != "accepted" || a.invitee_id == creator.id || !accepted {
            continue;
        }
        let sh = ProjectShare {
            id: model::new_id(),
            project_id: p.id.clone(),
            inviter_id: a.owner_id.clone(),
            invitee_id: a.invitee_id.clone(),
            level: a.level.clone(),
            status: "accepted".into(),
            created_at: now,
            responded_at: now,
        };
        if s.db.share_upsert(&sh).await.is_err() {
            continue;
        }
        if let Ok(invitee) = s.db.user_by_id(&a.invitee_id).await {
            s.audit(
                "project",
                creator,
                "share_invite",
                &invitee.username,
                &format!("auto {} level={}", p.display_name, a.level),
                &p.id,
            )
            .await;
        }
        let from =
            s.db.user_by_id(&a.owner_id)
                .await
                .map(|u| u.username)
                .unwrap_or_default();
        s.notify(
            &a.invitee_id,
            "share_auto",
            json!({
                "project": p.id,
                "projectName": p.display_name,
                "from": from,
                "level": a.level,
            }),
        )
        .await;
    }
}

async fn fetch_project(s: &Arc<AppState>, id: &str) -> Result<Project, Response> {
    s.db.project_by_id(id)
        .await
        .map_err(|_| err(StatusCode::NOT_FOUND, "no such project"))
}

#[derive(Deserialize)]
struct ShareReq {
    username: String,
    #[serde(default)]
    level: String,
}

async fn create_share(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<ShareReq>,
) -> Response {
    let p = match owned_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if req.level != "view" && req.level != "edit" {
        return err(StatusCode::BAD_REQUEST, "level must be view or edit");
    }
    let invitee = match s.db.user_by_name(&req.username.trim()).await {
        Ok((u, _)) => u,
        Err(_) => return err(StatusCode::NOT_FOUND, "unknown user"),
    };
    if !can_see_db(&s, &session.user, &invitee).await {
        return err(StatusCode::NOT_FOUND, "unknown user");
    }
    if invitee.id == session.user.id {
        return err(StatusCode::BAD_REQUEST, "cannot share with yourself");
    }
    if invitee.disabled {
        return err(StatusCode::BAD_REQUEST, "user is disabled");
    }
    let now = AppState::now();
    let sh = ProjectShare {
        id: model::new_id(),
        project_id: p.id.clone(),
        inviter_id: session.user.id.clone(),
        invitee_id: invitee.id.clone(),
        level: req.level.clone(),
        status: "pending".into(),
        created_at: now,
        responded_at: 0,
    };
    if let Err(e) = s.db.share_upsert(&sh).await {
        return db_resp(e);
    }
    s.audit(
        "project",
        &session.user,
        "share_invite",
        &invitee.username,
        &format!("{} level={}", p.display_name, req.level),
        &p.id,
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

async fn list_project_shares(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    match owned_project(&s, &session, &id).await {
        Ok(p) => match s.db.shares_by_project(&p.id).await {
            Ok(v) => Json(json!(v)).into_response(),
            Err(e) => db_resp(e),
        },
        Err(r) => r,
    }
}

#[derive(Deserialize)]
struct ShareLevelReq {
    level: String,
}

async fn update_share(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path((pid, sid)): Path<(String, String)>,
    Json(req): Json<ShareLevelReq>,
) -> Response {
    match owned_project(&s, &session, &pid).await {
        Ok(p) => {
            if req.level != "view" && req.level != "edit" {
                return err(StatusCode::BAD_REQUEST, "level must be view or edit");
            }
            match s.db.share_set_level(&sid, &p.id, &req.level).await {
                Ok(true) => {
                    s.audit(
                        "project",
                        &session.user,
                        "share_update",
                        &p.display_name,
                        &format!("level={}", req.level),
                        &p.id,
                    )
                    .await;
                    Json(json!({"ok": true})).into_response()
                }
                Ok(false) => err(StatusCode::NOT_FOUND, "unknown share"),
                Err(e) => db_resp(e),
            }
        }
        Err(r) => r,
    }
}

async fn delete_share(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path((pid, sid)): Path<(String, String)>,
) -> Response {
    match owned_project(&s, &session, &pid).await {
        Ok(p) => match s.db.share_delete(&sid, &p.id).await {
            Ok(true) => {
                s.audit(
                    "project",
                    &session.user,
                    "share_revoke",
                    &p.display_name,
                    &sid,
                    &p.id,
                )
                .await;
                Json(json!({"ok": true})).into_response()
            }
            Ok(false) => err(StatusCode::NOT_FOUND, "unknown share"),
            Err(e) => db_resp(e),
        },
        Err(r) => r,
    }
}

async fn list_my_shares(State(s): State<Arc<AppState>>, session: Session) -> Response {
    if let Some(r) = page_disabled(&s.db, "shared").await {
        return r;
    }
    match s.db.shares_for_user(&session.user.id).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn list_auto_shares(State(s): State<Arc<AppState>>, session: Session) -> Response {
    if session.user.role < Role::Teacher {
        return err(StatusCode::FORBIDDEN, "teachers only");
    }
    match s.db.auto_shares_list(&session.user.id).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn add_auto_share(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<ShareReq>,
) -> Response {
    if session.user.role < Role::Teacher {
        return err(StatusCode::FORBIDDEN, "teachers only");
    }
    if req.level != "view" && req.level != "edit" {
        return err(StatusCode::BAD_REQUEST, "level must be view or edit");
    }
    let invitee = match s.db.user_by_name(&req.username.trim()).await {
        Ok((u, _)) => u,
        Err(_) => return err(StatusCode::NOT_FOUND, "unknown user"),
    };
    if !can_see_db(&s, &session.user, &invitee).await {
        return err(StatusCode::NOT_FOUND, "unknown user");
    }
    if invitee.id == session.user.id {
        return err(StatusCode::BAD_REQUEST, "cannot share with yourself");
    }
    if invitee.disabled {
        return err(StatusCode::BAD_REQUEST, "user is disabled");
    }
    match s
        .db
        .auto_share_upsert(&session.user.id, &invitee.id, &req.level)
        .await
    {
        Ok(()) => {
            s.audit(
                "settings",
                &session.user,
                "auto_share_add",
                &invitee.username,
                &format!("level={}", req.level),
                "",
            )
            .await;
            s.notify(
                &invitee.id,
                "auto_share_invite",
                json!({
                    "from": session.user.username,
                    "fromName": session.user.display_name,
                    "level": req.level,
                }),
            )
            .await;
            Json(json!({"ok": true})).into_response()
        }
        Err(e) => db_resp(e),
    }
}

async fn delete_auto_share(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    match s.db.auto_share_delete_any(&id, &session.user.id).await {
        Ok(true) => {
            s.audit("settings", &session.user, "auto_share_remove", &id, "", "")
                .await;
            Json(json!({"ok": true})).into_response()
        }
        Ok(false) => err(StatusCode::NOT_FOUND, "unknown auto-share"),
        Err(e) => db_resp(e),
    }
}

async fn list_auto_shares_incoming(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match s.db.auto_shares_for_invitee(&session.user.id).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn respond_auto_share(
    s: &Arc<AppState>,
    session: &Session,
    id: &str,
    status: &str,
) -> Response {
    let rule = s.db.auto_share_by_id(id).await.ok();
    match s.db.auto_share_respond(id, &session.user.id, status).await {
        Ok(true) => {
            s.audit(
                "settings",
                &session.user,
                if status == "accepted" {
                    "auto_share_accept"
                } else {
                    "auto_share_decline"
                },
                id,
                "",
                &session.user.lineage,
            )
            .await;
            if let Some(a) = rule {
                if status == "accepted" {
                    auto_share_backfill(s, &a).await;
                }
                s.notify(
                    &a.owner_id,
                    if status == "accepted" {
                        "auto_share_accepted"
                    } else {
                        "auto_share_declined"
                    },
                    json!({
                        "from": session.user.username,
                        "fromName": session.user.display_name,
                    }),
                )
                .await;
            }
            Json(json!({"ok": true})).into_response()
        }
        Ok(false) => err(StatusCode::NOT_FOUND, "no pending auto-share"),
        Err(e) => db_resp(e),
    }
}

async fn auto_share_backfill(s: &Arc<AppState>, a: &AutoShare) {
    let owner = match s.db.user_by_id(&a.owner_id).await {
        Ok(u) => u,
        Err(_) => return,
    };
    let mut members = vec![owner];
    match s.db.managed_users(&members[0]).await {
        Ok(v) => members.extend(v),
        Err(_) => return,
    }
    let now = AppState::now();
    for m in members {
        if m.id != a.owner_id && !lineage_has(&m.lineage, &a.owner_id) {
            continue;
        }
        let projects = match s.db.projects_by_owner(&m.id).await {
            Ok(v) => v,
            Err(_) => continue,
        };
        for p in projects {
            if p.owner_id == a.invitee_id {
                continue;
            }
            let sh = ProjectShare {
                id: model::new_id(),
                project_id: p.id.clone(),
                inviter_id: a.owner_id.clone(),
                invitee_id: a.invitee_id.clone(),
                level: a.level.clone(),
                status: "accepted".into(),
                created_at: now,
                responded_at: now,
            };
            let _ = s.db.share_upsert(&sh).await;
        }
    }
}

async fn accept_auto_share(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    respond_auto_share(&s, &session, &id, "accepted").await
}

async fn decline_auto_share(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    respond_auto_share(&s, &session, &id, "declined").await
}

async fn delete_share_leave(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(sid): Path<String>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "shared").await {
        return r;
    }
    let sh = s.db.share_by_id(&sid).await.ok();
    match s.db.share_leave(&sid, &session.user.id).await {
        Ok(true) => {
            s.audit(
                "project",
                &session.user,
                "share_leave",
                &sid,
                "",
                &session.user.lineage,
            )
            .await;
            if let Some(sh) = sh {
                let name =
                    s.db.project_by_id(&sh.project_id)
                        .await
                        .map(|p| p.display_name)
                        .unwrap_or_default();
                s.notify(
                    &sh.inviter_id,
                    "share_left",
                    json!({
                        "project": sh.project_id,
                        "projectName": name,
                        "from": session.user.username,
                    }),
                )
                .await;
            }
            Json(json!({"ok": true})).into_response()
        }
        Ok(false) => err(StatusCode::NOT_FOUND, "unknown share"),
        Err(e) => db_resp(e),
    }
}

async fn respond_share(s: &Arc<AppState>, session: &Session, sid: &str, status: &str) -> Response {
    let sh = s.db.share_by_id(sid).await.ok();
    match s
        .db
        .share_respond(sid, &session.user.id, status, AppState::now())
        .await
    {
        Ok(true) => {
            s.audit(
                "project",
                &session.user,
                if status == "accepted" {
                    "share_accept"
                } else {
                    "share_decline"
                },
                sid,
                "",
                &session.user.lineage,
            )
            .await;
            if let Some(sh) = sh {
                let name =
                    s.db.project_by_id(&sh.project_id)
                        .await
                        .map(|p| p.display_name)
                        .unwrap_or_default();
                s.notify(
                    &sh.inviter_id,
                    if status == "accepted" {
                        "share_accepted"
                    } else {
                        "share_declined"
                    },
                    json!({
                        "project": sh.project_id,
                        "projectName": name,
                        "from": session.user.username,
                    }),
                )
                .await;
            }
            Json(json!({"ok": true})).into_response()
        }
        Ok(false) => err(StatusCode::NOT_FOUND, "no pending invite"),
        Err(e) => db_resp(e),
    }
}

async fn accept_share(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(sid): Path<String>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "shared").await {
        return r;
    }
    respond_share(&s, &session, &sid, "accepted").await
}

async fn decline_share(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(sid): Path<String>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "shared").await {
        return r;
    }
    respond_share(&s, &session, &sid, "declined").await
}

fn can_announce(u: &User) -> bool {
    matches!(u.role, Role::Mod | Role::Admin | Role::Owner)
}

#[derive(Deserialize)]
struct PageQuery {
    before: Option<i64>,
    limit: Option<i64>,
}

async fn list_announcements(
    State(s): State<Arc<AppState>>,
    session: Session,
    Query(q): Query<PageQuery>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "announcements").await {
        return r;
    }
    let limit = q.limit.unwrap_or(50).clamp(1, 100);
    match s
        .db
        .announcements_list(&session.user.id, q.before.unwrap_or(0), limit)
        .await
    {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct AnnounceReq {
    title: Option<String>,
    body: Option<String>,
    #[serde(rename = "commentsEnabled")]
    comments_enabled: Option<bool>,
    #[serde(rename = "reactionsEnabled")]
    reactions_enabled: Option<bool>,
}

async fn create_announcement(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<AnnounceReq>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "announcements").await {
        return r;
    }
    if !can_announce(&session.user) {
        return err(StatusCode::FORBIDDEN, "staff only");
    }
    if crate::auth::write_throttle(
        &s,
        &format!("announce:{}", session.user.id),
        4,
        std::time::Duration::from_secs(600),
    ) {
        return err(StatusCode::TOO_MANY_REQUESTS, "rate limited");
    }
    let title = req.title.as_deref().unwrap_or("").trim();
    let body = req.body.as_deref().unwrap_or("").trim();
    if title.is_empty() || title.chars().count() > 200 {
        return err(StatusCode::BAD_REQUEST, "bad title");
    }
    if body.is_empty() || body.chars().count() > 20_000 {
        return err(StatusCode::BAD_REQUEST, "bad body");
    }
    let a = Announcement {
        id: model::new_id(),
        author_id: session.user.id.clone(),
        title: title.into(),
        body: body.into(),
        comments_enabled: req.comments_enabled.unwrap_or(true),
        reactions_enabled: req.reactions_enabled.unwrap_or(true),
        created_at: AppState::now(),
        edited_at: 0,
    };
    match s.db.announcement_create(&a).await {
        Ok(()) => {
            s.audit(
                "announcement",
                &session.user,
                "announce",
                &a.title,
                "",
                &a.id,
            )
            .await;
            if let Ok(ids) = s.db.user_ids_all().await {
                for uid in ids {
                    if uid == session.user.id {
                        continue;
                    }
                    s.notify(
                        &uid,
                        "announcement",
                        json!({
                            "id": a.id,
                            "name": a.title,
                            "from": session.user.username,
                        }),
                    )
                    .await;
                }
            }
            Json(json!(a)).into_response()
        }
        Err(e) => db_resp(e),
    }
}

async fn fetch_announcement(s: &Arc<AppState>, id: &str) -> Result<Announcement, Response> {
    s.db.announcement_by_id(id)
        .await
        .map_err(|_| err(StatusCode::NOT_FOUND, "unknown announcement"))
}

async fn update_announcement(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<AnnounceReq>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "announcements").await {
        return r;
    }
    let a = match fetch_announcement(&s, &id).await {
        Ok(a) => a,
        Err(r) => return r,
    };
    if session.user.id != a.author_id && !can_announce(&session.user) {
        return err(StatusCode::FORBIDDEN, "staff only");
    }
    let title = req.title.as_deref().unwrap_or(&a.title).trim();
    let body = req.body.as_deref().unwrap_or(&a.body).trim();
    if title.is_empty() || title.chars().count() > 200 {
        return err(StatusCode::BAD_REQUEST, "bad title");
    }
    if body.is_empty() || body.chars().count() > 20_000 {
        return err(StatusCode::BAD_REQUEST, "bad body");
    }
    match s
        .db
        .announcement_update(
            &id,
            title,
            body,
            req.comments_enabled.unwrap_or(a.comments_enabled),
            req.reactions_enabled.unwrap_or(a.reactions_enabled),
            AppState::now(),
        )
        .await
    {
        Ok(true) => {
            s.audit("announcement", &session.user, "announce_edit", &id, "", &id)
                .await;
            Json(json!({"ok": true})).into_response()
        }
        Ok(false) => err(StatusCode::NOT_FOUND, "unknown announcement"),
        Err(e) => db_resp(e),
    }
}

async fn delete_announcement(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "announcements").await {
        return r;
    }
    let a = match fetch_announcement(&s, &id).await {
        Ok(a) => a,
        Err(r) => return r,
    };
    if session.user.id != a.author_id && !can_announce(&session.user) {
        return err(StatusCode::FORBIDDEN, "staff only");
    }
    match s.db.announcement_delete(&id).await {
        Ok(true) => {
            s.audit(
                "announcement",
                &session.user,
                "announce_remove",
                &a.title,
                "",
                &id,
            )
            .await;
            Json(json!({"ok": true})).into_response()
        }
        Ok(false) => err(StatusCode::NOT_FOUND, "unknown announcement"),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct ReactReq {
    emoji: String,
}

async fn react_announcement(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<ReactReq>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "announcements").await {
        return r;
    }
    let a = match fetch_announcement(&s, &id).await {
        Ok(a) => a,
        Err(r) => return r,
    };
    if !a.reactions_enabled {
        return err(StatusCode::FORBIDDEN, "reactions disabled");
    }
    let emoji = req.emoji.trim();
    if emoji.is_empty() || emoji.chars().count() > 8 {
        return err(StatusCode::BAD_REQUEST, "bad emoji");
    }
    match s
        .db
        .announcement_react(&id, &session.user.id, emoji, AppState::now())
        .await
    {
        Ok(added) => Json(json!({"ok": true, "added": added})).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn list_ann_comments(
    State(s): State<Arc<AppState>>,
    _session: Session,
    Path(id): Path<String>,
    Query(q): Query<PageQuery>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "announcements").await {
        return r;
    }
    if let Err(r) = fetch_announcement(&s, &id).await {
        return r;
    }
    let limit = q.limit.unwrap_or(50).clamp(1, 100);
    match s.db.ann_comments(&id, q.before.unwrap_or(0), limit).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn add_ann_comment(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<CommentReq>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "announcements").await {
        return r;
    }
    let a = match fetch_announcement(&s, &id).await {
        Ok(a) => a,
        Err(r) => return r,
    };
    if !a.comments_enabled {
        return err(StatusCode::FORBIDDEN, "comments disabled");
    }
    if crate::auth::write_throttle(
        &s,
        &format!("ann-comment:{}", session.user.id),
        20,
        std::time::Duration::from_secs(600),
    ) {
        return err(StatusCode::TOO_MANY_REQUESTS, "rate limited");
    }
    let body = req.body.trim();
    if body.is_empty() || body.chars().count() > 4_000 {
        return err(StatusCode::BAD_REQUEST, "bad body");
    }
    let c = AnnouncementComment {
        id: model::new_id(),
        announcement_id: id.clone(),
        author_id: session.user.id.clone(),
        author_username: String::new(),
        author_name: String::new(),
        body: body.into(),
        created_at: AppState::now(),
        edited_at: 0,
    };
    match s.db.ann_comment_add(&c).await {
        Ok(()) => {
            if a.author_id != session.user.id {
                s.notify(
                    &a.author_id,
                    "announcement_comment",
                    json!({
                        "id": a.id,
                        "name": a.title,
                        "from": session.user.username,
                    }),
                )
                .await;
            }
            match s.db.ann_comment_by_id(&c.id).await {
                Ok(v) => Json(json!(v)).into_response(),
                Err(e) => db_resp(e),
            }
        }
        Err(e) => db_resp(e),
    }
}

async fn edit_ann_comment(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path((id, cid)): Path<(String, String)>,
    Json(req): Json<CommentReq>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "announcements").await {
        return r;
    }
    if let Err(r) = fetch_announcement(&s, &id).await {
        return r;
    }
    let body = req.body.trim();
    if body.is_empty() || body.chars().count() > 4_000 {
        return err(StatusCode::BAD_REQUEST, "bad body");
    }
    match s
        .db
        .ann_comment_update(&cid, &session.user.id, body, AppState::now())
        .await
    {
        Ok(true) => Json(json!({"ok": true})).into_response(),
        Ok(false) => err(StatusCode::NOT_FOUND, "unknown comment"),
        Err(e) => db_resp(e),
    }
}

async fn delete_ann_comment(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path((id, cid)): Path<(String, String)>,
) -> Response {
    if let Some(r) = page_disabled(&s.db, "announcements").await {
        return r;
    }
    let a = match fetch_announcement(&s, &id).await {
        Ok(a) => a,
        Err(r) => return r,
    };
    let c = match s.db.ann_comment_by_id(&cid).await {
        Ok(c) => c,
        Err(_) => return err(StatusCode::NOT_FOUND, "unknown comment"),
    };
    if c.announcement_id != id {
        return err(StatusCode::NOT_FOUND, "unknown comment");
    }
    if c.author_id != session.user.id
        && a.author_id != session.user.id
        && !can_announce(&session.user)
    {
        return err(StatusCode::FORBIDDEN, "not yours to remove");
    }
    match s.db.ann_comment_delete(&cid).await {
        Ok(true) => {
            s.audit(
                "announcement",
                &session.user,
                "comment_remove",
                &a.title,
                &cid,
                &id,
            )
            .await;
            Json(json!({"ok": true})).into_response()
        }
        Ok(false) => err(StatusCode::NOT_FOUND, "unknown comment"),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct LinkReq {
    scope: String,
    #[serde(rename = "expiresAt")]
    expires_at: Option<i64>,
}

async fn create_link(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<LinkReq>,
) -> Response {
    let p = match owned_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if req.scope != "project" && req.scope != "renders" {
        return err(StatusCode::BAD_REQUEST, "scope must be project or renders");
    }
    let token = model::new_token();
    let l = ProjectLink {
        id: model::new_id(),
        token_hash: model::token_hash(&token),
        project_id: p.id.clone(),
        scope: req.scope,
        created_by: session.user.id.clone(),
        created_at: AppState::now(),
        expires_at: req.expires_at.unwrap_or(0),
        revoked: false,
    };
    if let Err(e) = s.db.link_create(&l).await {
        return db_resp(e);
    }
    s.audit(
        "project",
        &session.user,
        "share_link_create",
        &p.display_name,
        &format!("scope={}", l.scope),
        &p.id,
    )
    .await;
    Json(json!({"id": l.id, "token": token})).into_response()
}

async fn list_links(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let p = match owned_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    match s.db.links_by_project(&p.id).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn revoke_link(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path((pid, lid)): Path<(String, String)>,
) -> Response {
    let p = match owned_project(&s, &session, &pid).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    match s.db.link_revoke(&lid, &p.id).await {
        Ok(true) => {
            s.audit(
                "project",
                &session.user,
                "share_link_revoke",
                &p.display_name,
                &lid,
                &p.id,
            )
            .await;
            Json(json!({"ok": true})).into_response()
        }
        Ok(false) => err(StatusCode::NOT_FOUND, "unknown link"),
        Err(e) => db_resp(e),
    }
}

async fn link_valid(s: &Arc<AppState>, token: &str) -> Result<(ProjectLink, Project), Response> {
    let l =
        s.db.link_by_hash(&model::token_hash(token))
            .await
            .map_err(|_| err(StatusCode::NOT_FOUND, "no such link"))?;
    if l.revoked || (l.expires_at > 0 && l.expires_at < AppState::now()) {
        return Err(err(StatusCode::NOT_FOUND, "no such link"));
    }
    let p =
        s.db.project_by_id(&l.project_id)
            .await
            .map_err(|_| err(StatusCode::NOT_FOUND, "no such link"))?;
    Ok((l, p))
}

async fn link_resolve(
    State(s): State<Arc<AppState>>,
    parts: axum::http::request::Parts,
    Path(token): Path<String>,
) -> Response {
    if link_throttle(&s, client_ip(&s, &parts)) {
        return err(StatusCode::TOO_MANY_REQUESTS, "rate limited");
    }
    let (l, p) = match link_valid(&s, &token).await {
        Ok(v) => v,
        Err(r) => return r,
    };
    let mut files: Vec<serde_json::Value> = match crate::cas::project_entries(&s, &p).await {
        Ok(entries) => entries
            .into_iter()
            .filter(|e| e.kind == "file")
            .filter(|e| l.scope != "renders" || e.path.starts_with("Exports/"))
            .map(|e| json!({"path": e.path, "size": e.size}))
            .collect(),
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    };
    files.sort_by(|a, b| a["path"].as_str().cmp(&b["path"].as_str()));
    Json(json!({
        "name": p.display_name,
        "scope": l.scope,
        "files": files,
    }))
    .into_response()
}

#[derive(Deserialize)]
struct LinkFileQuery {
    path: String,
}

async fn link_file(
    State(s): State<Arc<AppState>>,
    Path(token): Path<String>,
    Query(q): Query<LinkFileQuery>,
    headers: HeaderMap,
    parts: axum::http::request::Parts,
) -> Response {
    if link_throttle(&s, client_ip(&s, &parts)) {
        return err(StatusCode::TOO_MANY_REQUESTS, "rate limited");
    }
    let (l, p) = match link_valid(&s, &token).await {
        Ok(v) => v,
        Err(r) => return r,
    };
    let key = match files::clean_rel_key(&q.path) {
        Ok(k) => k,
        Err(e) => return fs_resp(e),
    };
    if l.scope == "renders" && !key.starts_with("Exports/") {
        return err(StatusCode::NOT_FOUND, "not found");
    }
    let object = match crate::cas::read_key(&s, &p, &key).await {
        Ok(k) => k,
        Err(e) => return err(StatusCode::NOT_FOUND, &e),
    };
    serve_blob(&s, &object, &key, &headers, false, None).await
}

#[derive(Deserialize)]
struct NotifQuery {
    before: Option<i64>,
    limit: Option<i64>,
}

async fn my_notifications(
    State(s): State<Arc<AppState>>,
    session: Session,
    Query(q): Query<NotifQuery>,
) -> Response {
    let limit = q.limit.unwrap_or(50).clamp(1, 200);
    match s
        .db
        .notifications_for(&session.user.id, q.before.unwrap_or(0), limit)
        .await
    {
        Ok(v) => match s.db.notifications_unread(&session.user.id).await {
            Ok(unread) => Json(json!({"list": v, "unread": unread})).into_response(),
            Err(e) => db_resp(e),
        },
        Err(e) => db_resp(e),
    }
}

async fn notification_read(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    match s
        .db
        .notification_read(&session.user.id, &id, AppState::now())
        .await
    {
        Ok(true) => Json(json!({"ok": true})).into_response(),
        Ok(false) => err(StatusCode::NOT_FOUND, "no such notification"),
        Err(e) => db_resp(e),
    }
}

async fn notification_unread(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    match s.db.notification_unread(&session.user.id, &id).await {
        Ok(true) => Json(json!({"ok": true})).into_response(),
        Ok(false) => err(StatusCode::NOT_FOUND, "no such notification"),
        Err(e) => db_resp(e),
    }
}

async fn notification_delete(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    match s.db.notification_delete(&session.user.id, &id).await {
        Ok(true) => Json(json!({"ok": true})).into_response(),
        Ok(false) => err(StatusCode::NOT_FOUND, "no such notification"),
        Err(e) => db_resp(e),
    }
}

async fn notifications_delete_all(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match s.db.notifications_delete_all(&session.user.id).await {
        Ok(()) => Json(json!({"ok": true})).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn notifications_read_all(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match s
        .db
        .notifications_read_all(&session.user.id, AppState::now())
        .await
    {
        Ok(()) => Json(json!({"ok": true})).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn owned_project(
    s: &Arc<AppState>,
    session: &Session,
    id: &str,
) -> Result<Project, Response> {
    let p = fetch_project(s, id).await?;
    if p.owner_id != session.user.id {
        return Err(err(StatusCode::FORBIDDEN, "not your project"));
    }
    let _ = s.db.touch_project(&p.id, AppState::now()).await;
    Ok(p)
}

async fn project_access(
    s: &Arc<AppState>,
    session: &Session,
    id: &str,
) -> Result<(Project, &'static str), Response> {
    let p = fetch_project(s, id).await?;
    if p.owner_id == session.user.id {
        if let Ok(Some((a, _))) = s.db.assignment_for_project(&p.id).await {
            if a.hidden {
                return Err(err(StatusCode::NOT_FOUND, "not found"));
            }
        }
        return Ok((p, "owner"));
    }
    if let Ok(share) = s.db.share_by(&p.id, &session.user.id).await {
        if share.status == "accepted" {
            let level = if share.level == "edit" && !p.template {
                "edit"
            } else {
                "view"
            };
            return Ok((p, level));
        }
    }
    let owner_user = s.db.user_by_id(&p.owner_id).await.ok();
    let in_subtree =
        s.db.user_in_subtree(&session.user, &p.owner_id)
            .await
            .unwrap_or(false)
            || match &owner_user {
                Some(o) => s.db.teaches_member(&session.user, o).await.unwrap_or(false),
                None => false,
            };
    if in_subtree {
        return Ok((p, "view"));
    }
    Err(err(StatusCode::FORBIDDEN, "not your project"))
}

async fn read_project(s: &Arc<AppState>, session: &Session, id: &str) -> Result<Project, Response> {
    let (p, _) = project_access(s, session, id).await?;
    Ok(p)
}

async fn edit_project(s: &Arc<AppState>, session: &Session, id: &str) -> Result<Project, Response> {
    let (p, level) = project_access(s, session, id).await?;
    if level == "view" {
        return Err(err(StatusCode::FORBIDDEN, "read only"));
    }
    if p.status == "submitted" {
        return Err(err(StatusCode::FORBIDDEN, "submitted for review"));
    }
    if p.owner_id == session.user.id {
        if let Ok(Some((a, _))) = s.db.assignment_for_project(&p.id).await {
            if a.locked {
                return Err(err(StatusCode::FORBIDDEN, "assignment locked"));
            }
        }
    }
    let _ = s.db.touch_project(&p.id, AppState::now()).await;
    Ok(p)
}

async fn take_over_project(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let p = match fetch_project(&s, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if p.owner_id == session.user.id {
        return err(StatusCode::BAD_REQUEST, "already your project");
    }
    let allowed = session.user.role == Role::Owner
        || s.db
            .user_in_subtree(&session.user, &p.owner_id)
            .await
            .unwrap_or(false);
    if !allowed {
        return err(StatusCode::FORBIDDEN, "not your project");
    }
    if let Err(e) = s.db.set_project_owner(&id, &session.user.id).await {
        return db_resp(e);
    }
    s.audit(
        "project",
        &session.user,
        "take_over",
        &p.display_name,
        &format!("from {}", p.owner_id),
        "",
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

async fn get_project(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    match project_access(&s, &session, &id).await {
        Ok((p, level)) => {
            let mut v = serde_json::to_value(&p).unwrap_or_default();
            if let Some(o) = v.as_object_mut() {
                o.insert("access".into(), json!(level));
            }
            Json(v).into_response()
        }
        Err(r) => r,
    }
}

#[derive(Deserialize)]
struct UpdateProjectReq {
    #[serde(default, rename = "displayName")]
    display_name: Option<String>,
    #[serde(default, rename = "folderId")]
    folder_id: Option<String>,
    #[serde(default)]
    pinned: Option<bool>,
    #[serde(default)]
    template: Option<bool>,
}

async fn update_project(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<UpdateProjectReq>,
) -> Response {
    let p = match owned_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if req.template.is_some() && session.user.role < Role::Teacher {
        return err(StatusCode::FORBIDDEN, "teachers only");
    }
    let name = match req.display_name {
        Some(n) => {
            let n: String = n.trim().chars().take(100).collect();
            if n.is_empty() {
                return err(StatusCode::BAD_REQUEST, "empty name");
            }
            n
        }
        None => p.display_name.clone(),
    };
    let folder_id = match req.folder_id {
        Some(f) => {
            let f = f.trim().to_string();
            if !f.is_empty() {
                match s.db.folder_by_id(&f).await {
                    Ok(fd) if fd.owner_id == p.owner_id => {}
                    Ok(_) => return err(StatusCode::FORBIDDEN, "not your folder"),
                    Err(_) => return err(StatusCode::NOT_FOUND, "no such folder"),
                }
            }
            f
        }
        None => p.folder_id.clone(),
    };
    if let Err(e) = s.db.update_project(&id, &name, &folder_id).await {
        return db_resp(e);
    }
    if let Some(pin) = req.pinned {
        if let Err(e) = s.db.set_project_pinned(&id, pin).await {
            return db_resp(e);
        }
    }
    if let Some(t) = req.template {
        if let Err(e) = s.db.set_project_template(&id, t).await {
            return db_resp(e);
        }
    }
    s.audit("project", &session.user, "update_project", &name, "", "")
        .await;
    Json(json!({"ok": true})).into_response()
}

async fn owned_folder(s: &Arc<AppState>, session: &Session, id: &str) -> Result<Folder, Response> {
    let f =
        s.db.folder_by_id(id)
            .await
            .map_err(|_| err(StatusCode::NOT_FOUND, "no such folder"))?;
    if f.owner_id != session.user.id {
        return Err(err(StatusCode::FORBIDDEN, "not your folder"));
    }
    Ok(f)
}

async fn list_folders(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match s.db.folders_by_owner(&session.user.id).await {
        Ok(folders) => Json(json!(folders)).into_response(),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct CreateFolderReq {
    name: String,
    #[serde(default, rename = "parentId")]
    parent_id: String,
}

#[derive(Deserialize)]
struct UpdateFolderReq {
    #[serde(default)]
    name: Option<String>,
    #[serde(default, rename = "parentId")]
    parent_id: Option<String>,
}

async fn valid_folder_parent(
    s: &Arc<AppState>,
    session: &Session,
    parent_id: &str,
) -> Result<String, Response> {
    let parent = parent_id.trim().to_string();
    if parent.is_empty() {
        return Ok(parent);
    }
    match s.db.folder_by_id(&parent).await {
        Ok(f) if f.owner_id == session.user.id => Ok(parent),
        Ok(_) => Err(err(StatusCode::FORBIDDEN, "not your folder")),
        Err(_) => Err(err(StatusCode::NOT_FOUND, "no such folder")),
    }
}

async fn create_folder(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<CreateFolderReq>,
) -> Response {
    let name: String = req.name.trim().chars().take(64).collect();
    if name.is_empty() {
        return err(StatusCode::BAD_REQUEST, "empty folder name");
    }
    let parent_id = match valid_folder_parent(&s, &session, &req.parent_id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let f = Folder {
        id: model::new_id(),
        owner_id: session.user.id.clone(),
        name: name.clone(),
        parent_id,
        created_at: AppState::now(),
    };
    if let Err(e) = s.db.create_folder(&f).await {
        return db_resp(e);
    }
    s.audit("project", &session.user, "create_folder", &name, "", "")
        .await;
    Json(json!(f)).into_response()
}

async fn update_folder(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<UpdateFolderReq>,
) -> Response {
    let folder = match owned_folder(&s, &session, &id).await {
        Ok(f) => f,
        Err(r) => return r,
    };
    let name = match req.name {
        Some(n) => {
            let n: String = n.trim().chars().take(64).collect();
            if n.is_empty() {
                return err(StatusCode::BAD_REQUEST, "empty folder name");
            }
            Some(n)
        }
        None => None,
    };
    let parent_id = match req.parent_id {
        Some(p) => match valid_folder_parent(&s, &session, &p).await {
            Ok(p) => Some(p),
            Err(r) => return r,
        },
        None => None,
    };
    if name.is_none() && parent_id.is_none() {
        return err(StatusCode::BAD_REQUEST, "nothing to update");
    }
    if let Some(parent) = &parent_id {
        if parent == &id {
            return err(StatusCode::BAD_REQUEST, "folder cannot contain itself");
        }
        if !parent.is_empty() {
            let folders = match s.db.folders_by_owner(&session.user.id).await {
                Ok(f) => f,
                Err(e) => return db_resp(e),
            };
            let mut cur = parent.as_str();
            for _ in 0..=folders.len() {
                if cur == id {
                    return err(StatusCode::BAD_REQUEST, "folder cannot contain itself");
                }
                let Some(f) = folders.iter().find(|f| f.id == cur) else {
                    break;
                };
                if f.parent_id.is_empty() {
                    break;
                }
                cur = f.parent_id.as_str();
            }
        }
    }
    if let Some(name) = name {
        if let Err(e) = s.db.rename_folder(&id, &name).await {
            return db_resp(e);
        }
        s.audit("project", &session.user, "rename_folder", &name, "", "")
            .await;
    }
    if let Some(parent) = parent_id {
        if let Err(e) = s.db.move_folder(&id, &parent).await {
            return db_resp(e);
        }
        s.audit(
            "project",
            &session.user,
            "move_folder",
            &folder.name,
            "",
            "",
        )
        .await;
    }
    Json(json!({"ok": true})).into_response()
}

async fn delete_folder(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let f = match owned_folder(&s, &session, &id).await {
        Ok(f) => f,
        Err(r) => return r,
    };
    if let Err(e) = s.db.delete_folder(&id).await {
        return db_resp(e);
    }
    s.audit("project", &session.user, "delete_folder", &f.name, "", "")
        .await;
    Json(json!({"ok": true})).into_response()
}

#[derive(Deserialize)]
struct FolderOrderReq {
    ids: Vec<String>,
}

async fn reorder_folders(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<FolderOrderReq>,
) -> Response {
    if let Err(e) = s.db.reorder_folders(&session.user.id, &req.ids).await {
        return db_resp(e);
    }
    Json(json!({"ok": true})).into_response()
}

/// Remove a project's row, its dependents and its stored blobs.
async fn purge_project(s: &Arc<AppState>, p: &Project) {
    let _ = s.db.delete_project(&p.id).await;
    let _ = s.db.shares_delete_project(&p.id).await;
    let _ = s.db.links_delete_project(&p.id).await;
    let _ = s.db.comments_delete_project(&p.id).await;
    let _ = s.blobs.delete_prefix(&p.dir).await;
    let _ = s.blobs.delete_prefix(&format!("{}.thumbs", p.dir)).await;
}
async fn delete_project(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let p = match owned_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if let Err(e) = s.db.delete_project(&id).await {
        return db_resp(e);
    }
    purge_project(&s, &p).await;
    s.audit(
        "project",
        &session.user,
        "delete_project",
        &p.display_name,
        "",
        "",
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

/// Copy every blob under `src.dir` into a fresh project dir for `owner` and
/// insert the project row. Cleans up the new dir on failure.
async fn clone_project(
    s: &Arc<AppState>,
    src: &Project,
    owner: &User,
    name: String,
    display: String,
) -> Result<Project, Response> {
    let bytes = crate::cas::usage_project(s, src).await;
    if quota_exceeded(s, &owner.id, bytes).await {
        return Err(err(StatusCode::PAYLOAD_TOO_LARGE, "storage quota exceeded"));
    }
    if let Err(e) = crate::cas::migrate_project(s, src).await {
        return Err(err(StatusCode::INTERNAL_SERVER_ERROR, &e));
    }
    let id2 = model::new_id();
    let dir = files::rel_project_dir(&owner.username, &owner.id, &name, &id2);
    for f in files::PROJECT_FOLDERS {
        if let Err(e) = s.blobs.mkdir(&format!("{dir}/{f}")).await {
            return Err(err(StatusCode::INTERNAL_SERVER_ERROR, &e));
        }
    }
    let p = Project {
        id: id2,
        owner_id: owner.id.clone(),
        name,
        display_name: display,
        dir,
        folder_id: String::new(),
        created_at: AppState::now(),
        last_activity: AppState::now(),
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
    if let Err(e) = s.db.create_project(&p).await {
        let _ = s.blobs.delete_prefix(&p.dir).await;
        return Err(db_resp(e));
    }
    if let Err(e) = s.db.file_refs_copy(&src.id, &p.id).await {
        let _ = s.db.file_refs_delete_project(&p.id).await;
        let _ = s.db.delete_project(&p.id).await;
        let _ = s.blobs.delete_prefix(&p.dir).await;
        return Err(db_resp(e));
    }
    let mut stack = vec![src.dir.clone()];
    while let Some(pre) = stack.pop() {
        if let Ok((folders, _)) = s.blobs.list(&pre).await {
            for folder in &folders {
                if let Some(rel) = folder.strip_prefix(&format!("{}/", src.dir)) {
                    let _ = s.blobs.mkdir(&format!("{}/{}", p.dir, rel)).await;
                }
            }
            stack.extend(folders);
        }
    }
    if let Err(e) = copy_or_seed_project_progress(s, &src.id, &p.id, &owner.id).await {
        let _ = s.db.file_refs_delete_project(&p.id).await;
        let _ = s.db.delete_project(&p.id).await;
        let _ = s.blobs.delete_prefix(&p.dir).await;
        return Err(db_resp(e));
    }
    Ok(p)
}
async fn duplicate_project(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let src = match read_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let name = format!("{} copy", src.name.chars().take(58).collect::<String>());
    let display: String = format!("{} (copy)", src.display_name)
        .chars()
        .take(100)
        .collect();
    let p = match clone_project(&s, &src, &session.user, name, display).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    s.audit(
        "project",
        &session.user,
        if src.template {
            "use_template"
        } else {
            "duplicate_project"
        },
        &p.display_name,
        &format!("from {}", src.display_name),
        "",
    )
    .await;
    auto_share_apply(&s, &p, &session.user).await;
    Json(json!(p)).into_response()
}

async fn list_comments(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    if let Err(r) = project_access(&s, &session, &id).await {
        return r;
    }
    match s.db.comments_for(&id).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct CommentReq {
    body: String,
    #[serde(default, rename = "parentId")]
    parent_id: String,
}

fn clean_comment(body: &str) -> Result<String, Response> {
    let b = body.trim();
    if b.is_empty() {
        return Err(err(StatusCode::BAD_REQUEST, "empty comment"));
    }
    Ok(b.chars().take(4000).collect())
}

async fn add_comment(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<CommentReq>,
) -> Response {
    let p = match project_access(&s, &session, &id).await {
        Ok((p, _)) => p,
        Err(r) => return r,
    };
    if crate::auth::write_throttle(
        &s,
        &format!("comment:{}", session.user.id),
        30,
        std::time::Duration::from_secs(600),
    ) {
        return err(StatusCode::TOO_MANY_REQUESTS, "rate limited");
    }
    let body = match clean_comment(&req.body) {
        Ok(b) => b,
        Err(r) => return r,
    };
    let parent = req.parent_id.trim().to_string();
    let mut parent_author = String::new();
    if !parent.is_empty() {
        match s.db.comment_by_id(&parent).await {
            Ok(c) if c.project_id == id => parent_author = c.user_id,
            _ => return err(StatusCode::NOT_FOUND, "no such comment"),
        }
    }
    if let Err(e) =
        s.db.comment_add(
            &model::new_id(),
            &id,
            &session.user.id,
            &body,
            &parent,
            AppState::now(),
        )
        .await
    {
        return db_resp(e);
    }
    if p.owner_id != session.user.id {
        s.notify(
            &p.owner_id,
            "comment",
            json!({
                "project": p.id,
                "projectName": p.display_name,
                "from": session.user.username,
            }),
        )
        .await;
    }
    if !parent_author.is_empty() && parent_author != session.user.id {
        s.notify(
            &parent_author,
            "reply",
            json!({
                "project": p.id,
                "projectName": p.display_name,
                "from": session.user.username,
            }),
        )
        .await;
    }
    Json(json!({"ok": true})).into_response()
}

async fn edit_comment(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path((id, cid)): Path<(String, String)>,
    Json(req): Json<CommentReq>,
) -> Response {
    let c = match s.db.comment_by_id(&cid).await {
        Ok(c) if c.project_id == id => c,
        _ => return err(StatusCode::NOT_FOUND, "no such comment"),
    };
    if c.user_id != session.user.id {
        return err(StatusCode::FORBIDDEN, "not your comment");
    }
    if let Err(r) = project_access(&s, &session, &id).await {
        return r;
    }
    let body = match clean_comment(&req.body) {
        Ok(b) => b,
        Err(r) => return r,
    };
    match s.db.comment_edit(&cid, &body, AppState::now()).await {
        Ok(_) => Json(json!({"ok": true})).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn delete_comment(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path((id, cid)): Path<(String, String)>,
) -> Response {
    let c = match s.db.comment_by_id(&cid).await {
        Ok(c) if c.project_id == id => c,
        _ => return err(StatusCode::NOT_FOUND, "no such comment"),
    };
    let p = match fetch_project(&s, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if c.user_id != session.user.id && p.owner_id != session.user.id {
        return err(StatusCode::FORBIDDEN, "not your comment");
    }
    match s.db.comment_delete(&cid).await {
        Ok(_) => Json(json!({"ok": true})).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn staff_reviewed_account(s: &Arc<AppState>, owner: &User) -> bool {
    if owner.role != Role::Student {
        return false;
    }
    if !owner.class_id.is_empty() {
        return true;
    }
    if owner.created_by.is_empty() {
        return false;
    }
    s.db.user_by_id(&owner.created_by)
        .await
        .map(|u| u.role >= Role::Teacher)
        .unwrap_or(false)
}

async fn review_export_path(
    s: &Arc<AppState>,
    project: &Project,
    path: &str,
    required: bool,
) -> Result<String, Response> {
    let trimmed = path.trim();
    if trimmed.is_empty() {
        if required {
            return Err(err(StatusCode::BAD_REQUEST, "choose an export"));
        }
        return Ok(String::new());
    }
    let key = match files::clean_rel_key(trimmed) {
        Ok(k) => k,
        Err(_) => return Err(err(StatusCode::BAD_REQUEST, "bad export path")),
    };
    if !key.starts_with("Exports/") {
        return Err(err(StatusCode::BAD_REQUEST, "file must be in Exports"));
    }
    if crate::cas::read_key(s, project, &key).await.is_err() {
        return Err(err(StatusCode::NOT_FOUND, "export not found"));
    }
    Ok(key)
}

#[derive(Default, Deserialize)]
struct SubmitProjectReq {
    #[serde(default, rename = "exportPath")]
    export_path: String,
}

async fn submit_project(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<SubmitProjectReq>,
) -> Response {
    let p = match owned_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let submitted = p.status == "submitted";
    let mut assigned = false;
    if p.owner_id == session.user.id {
        match s.db.assignment_for_project(&id).await {
            Ok(Some((a, c))) => {
                assigned = true;
                if a.locked {
                    return err(StatusCode::FORBIDDEN, "assignment locked");
                }
                if submitted && !a.allow_withdraw {
                    return err(StatusCode::FORBIDDEN, "withdraw not allowed");
                }
                if !submitted && a.max_submissions > 0 && c.submissions >= a.max_submissions {
                    return err(StatusCode::FORBIDDEN, "submission limit reached");
                }
            }
            _ if !submitted && !p.submit_allowed => {
                return err(
                    StatusCode::FORBIDDEN,
                    "submissions are not open for this project",
                );
            }
            _ => {}
        }
    }
    let owner = match s.db.user_by_id(&p.owner_id).await {
        Ok(u) => u,
        Err(e) => return db_resp(e),
    };
    let export_required = assigned || staff_reviewed_account(&s, &owner).await;
    let export_path = if submitted {
        String::new()
    } else {
        match review_export_path(&s, &p, &req.export_path, export_required).await {
            Ok(path) => path,
            Err(r) => return r,
        }
    };
    let (status, submitted_at, action) = if submitted {
        ("draft", 0, "project_withdraw")
    } else {
        ("submitted", AppState::now(), "project_submit")
    };
    if let Err(e) = s.db.set_project_status(&id, status, submitted_at, "").await {
        return db_resp(e);
    }
    if let Err(e) = s.db.set_project_submission_export(&id, &export_path).await {
        return db_resp(e);
    }
    if !submitted {
        let _ = s.db.bump_submissions(&id).await;
    }
    s.audit("project", &session.user, action, &p.display_name, "", "")
        .await;
    if !submitted {
        if let Ok(list) = s.db.shares_by_project(&id).await {
            for sh in list {
                if sh.status == "accepted" && sh.invitee_id != session.user.id {
                    s.notify(
                        &sh.invitee_id,
                        "submit",
                        json!({
                            "project": p.id,
                            "projectName": p.display_name,
                            "from": session.user.username,
                            "exportPath": export_path,
                        }),
                    )
                    .await;
                }
            }
        }
    }
    Json(json!({"ok": true, "status": status, "exportPath": export_path})).into_response()
}

#[derive(Deserialize)]
struct SubmitAllowedReq {
    allowed: bool,
}

/// Staff opt-in that opens submissions on an ordinary project; assignment
/// copies follow the assignment rules instead of this flag.
async fn set_submit_allowed(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<SubmitAllowedReq>,
) -> Response {
    if session.user.role < Role::Teacher {
        return err(StatusCode::FORBIDDEN, "staff only");
    }
    let p = match project_access(&s, &session, &id).await {
        Ok((p, _)) => p,
        Err(r) => return r,
    };
    if let Err(e) = s.db.set_project_submit_allowed(&id, req.allowed).await {
        return db_resp(e);
    }
    s.audit(
        "project",
        &session.user,
        if req.allowed {
            "submit_open"
        } else {
            "submit_close"
        },
        &p.display_name,
        "",
        "",
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

#[derive(Deserialize)]
struct ReviewReq {
    status: String,
}

async fn review_project(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<ReviewReq>,
) -> Response {
    if session.user.role < Role::Teacher {
        return err(StatusCode::FORBIDDEN, "staff only");
    }
    let p = match project_access(&s, &session, &id).await {
        Ok((p, _)) => p,
        Err(r) => return r,
    };
    if p.status != "submitted" {
        return err(StatusCode::BAD_REQUEST, "not submitted");
    }
    let status = req.status.trim();
    if status != "reviewed" && status != "draft" {
        return err(StatusCode::BAD_REQUEST, "status: reviewed|draft");
    }
    if let Err(e) =
        s.db.set_project_status(&id, status, p.submitted_at, &session.user.id)
            .await
    {
        return db_resp(e);
    }
    if status == "draft" {
        if let Err(e) = s.db.set_project_submission_export(&id, "").await {
            return db_resp(e);
        }
    }
    s.audit(
        "project",
        &session.user,
        if status == "reviewed" {
            "project_review"
        } else {
            "project_return"
        },
        &p.display_name,
        "",
        "",
    )
    .await;
    if p.owner_id != session.user.id {
        s.notify(
            &p.owner_id,
            "review",
            json!({
                "project": p.id,
                "projectName": p.display_name,
                "from": session.user.username,
                "status": status,
            }),
        )
        .await;
    }
    Json(json!({"ok": true, "status": status})).into_response()
}

async fn final_cut_recipients(s: &Arc<AppState>, student: &User) -> Vec<String> {
    let mut out = std::collections::HashSet::new();
    if !student.class_id.is_empty() {
        if let Ok(class) = s.db.class_by_id(&student.class_id).await {
            if let Ok(owner) = s.db.user_by_id(&class.owner_id).await {
                if owner.role >= Role::Teacher {
                    out.insert(owner.id);
                }
            }
            if let Ok(teachers) = s.db.class_teachers(&student.class_id).await {
                for teacher in teachers {
                    if teacher.role >= Role::Teacher {
                        out.insert(teacher.id);
                    }
                }
            }
        }
    }
    if out.is_empty() && !student.created_by.is_empty() {
        if let Ok(creator) = s.db.user_by_id(&student.created_by).await {
            if creator.role >= Role::Teacher {
                out.insert(creator.id);
            }
        }
    }
    out.remove(&student.id);
    out.into_iter().collect()
}

#[derive(Default, Deserialize)]
struct FinalCutReq {
    #[serde(default, rename = "exportPath")]
    export_path: String,
}

async fn final_cut_project(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<FinalCutReq>,
) -> Response {
    let p = match owned_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if p.final_state == "approved" {
        return err(StatusCode::FORBIDDEN, "final cut already approved");
    }
    let withdrawing = p.final_state == "final";
    if !withdrawing && !p.final_state.is_empty() {
        return err(StatusCode::BAD_REQUEST, "bad final cut state");
    }
    let owner = match s.db.user_by_id(&p.owner_id).await {
        Ok(u) => u,
        Err(e) => return db_resp(e),
    };
    let assigned =
        s.db.assignment_for_project(&id)
            .await
            .ok()
            .flatten()
            .is_some();
    let export_required = assigned || staff_reviewed_account(&s, &owner).await;
    let (state, at, export_path, reviewed_by, action) = if withdrawing {
        (
            String::new(),
            0,
            String::new(),
            String::new(),
            "final_cut_withdraw",
        )
    } else {
        let path = match review_export_path(&s, &p, &req.export_path, export_required).await {
            Ok(path) => path,
            Err(r) => return r,
        };
        (
            "final".to_string(),
            AppState::now(),
            path,
            String::new(),
            "final_cut_mark",
        )
    };
    if let Err(e) =
        s.db.set_project_final(&id, &state, at, &export_path, &reviewed_by)
            .await
    {
        return db_resp(e);
    }
    s.audit("project", &session.user, action, &p.display_name, "", "")
        .await;
    if !withdrawing {
        for teacher in final_cut_recipients(&s, &owner).await {
            s.notify(
                &teacher,
                "final_cut",
                json!({
                    "project": p.id,
                    "projectName": p.display_name,
                    "from": session.user.username,
                    "exportPath": export_path,
                }),
            )
            .await;
        }
    }
    Json(json!({"ok": true, "finalState": state, "exportPath": export_path})).into_response()
}

#[derive(Deserialize)]
struct FinalReviewReq {
    status: String,
}

async fn review_final_cut(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<FinalReviewReq>,
) -> Response {
    if session.user.role < Role::Teacher {
        return err(StatusCode::FORBIDDEN, "staff only");
    }
    let p = match project_access(&s, &session, &id).await {
        Ok((p, _)) => p,
        Err(r) => return r,
    };
    if p.final_state != "final" {
        return err(StatusCode::BAD_REQUEST, "no final cut waiting");
    }
    let status = req.status.trim();
    if status != "approved" && status != "draft" {
        return err(StatusCode::BAD_REQUEST, "status: approved|draft");
    }
    let approved = status == "approved";
    let (state, at, export, reviewer) = if approved {
        (
            "approved",
            p.final_at,
            p.final_export_path.as_str(),
            session.user.id.as_str(),
        )
    } else {
        ("", 0, "", "")
    };
    if let Err(e) =
        s.db.set_project_final(&id, state, at, export, reviewer)
            .await
    {
        return db_resp(e);
    }
    s.audit(
        "project",
        &session.user,
        if approved {
            "final_cut_review"
        } else {
            "final_cut_return"
        },
        &p.display_name,
        "",
        "",
    )
    .await;
    if p.owner_id != session.user.id {
        s.notify(
            &p.owner_id,
            "final_review",
            json!({
                "project": p.id,
                "projectName": p.display_name,
                "from": session.user.username,
                "status": status,
            }),
        )
        .await;
    }
    Json(json!({"ok": true, "finalState": state})).into_response()
}

async fn turned_in_review(State(s): State<Arc<AppState>>, session: Session) -> Response {
    if let Some(r) = page_disabled(&s.db, "review").await {
        return r;
    }
    if session.user.role < Role::Teacher {
        return err(StatusCode::FORBIDDEN, "staff only");
    }
    match s.db.turned_in_review(&session.user).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn final_cut_review(State(s): State<Arc<AppState>>, session: Session) -> Response {
    if let Some(r) = page_disabled(&s.db, "review").await {
        return r;
    }
    if session.user.role < Role::Teacher {
        return err(StatusCode::FORBIDDEN, "staff only");
    }
    match s.db.final_cut_review(&session.user).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

// ---------- assignments ----------

#[derive(Deserialize)]
struct AssignReq {
    #[serde(default)]
    students: Vec<String>,
    #[serde(default = "yes", rename = "allowWithdraw")]
    allow_withdraw: bool,
    #[serde(default, rename = "maxSubmissions")]
    max_submissions: i64,
    #[serde(default, rename = "dueAt")]
    due_at: i64,
    #[serde(default)]
    hidden: bool,
    #[serde(default)]
    locked: bool,
}

fn yes() -> bool {
    true
}

/// Hand out per-student copies of a project as an assignment.
async fn assign_project(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<AssignReq>,
) -> Response {
    if session.user.role < Role::Teacher {
        return err(StatusCode::FORBIDDEN, "staff only");
    }
    let src = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if s.db
        .assignment_for_project(&id)
        .await
        .unwrap_or(None)
        .is_some()
    {
        return err(StatusCode::BAD_REQUEST, "already an assignment copy");
    }
    if s.db.assignment_for_source(&id).await.is_ok() {
        return err(StatusCode::CONFLICT, "already assigned");
    }
    if req.students.is_empty() || req.students.len() > 200 {
        return err(StatusCode::BAD_REQUEST, "students: 1-200 ids");
    }
    if req.max_submissions < 0 || req.due_at < 0 {
        return err(StatusCode::BAD_REQUEST, "invalid options");
    }
    let mut seen = std::collections::HashSet::new();
    let mut students = Vec::new();
    for sid in &req.students {
        if !seen.insert(sid.clone()) {
            continue;
        }
        let st = match s.db.user_by_id(sid).await {
            Ok(u) => u,
            Err(_) => return err(StatusCode::NOT_FOUND, "unknown user"),
        };
        if st.role != Role::Student {
            return err(StatusCode::BAD_REQUEST, "students only");
        }
        if !can_see_db(&s, &session.user, &st).await {
            return err(StatusCode::NOT_FOUND, "unknown user");
        }
        students.push(st);
    }
    let aid = model::new_id();
    let assignment = Assignment {
        id: aid.clone(),
        project_id: src.id.clone(),
        teacher_id: session.user.id.clone(),
        allow_withdraw: req.allow_withdraw,
        max_submissions: req.max_submissions,
        due_at: req.due_at,
        hidden: req.hidden,
        locked: req.locked,
        created_at: AppState::now(),
    };
    let mut copies = Vec::new();
    let mut made = Vec::new();
    let mut failed = Vec::new();
    for st in students {
        let name: String = format!("{}-{}", src.name, st.username)
            .chars()
            .take(58)
            .collect();
        let who = if st.display_name.is_empty() {
            &st.username
        } else {
            &st.display_name
        };
        let display: String = format!("{} - {}", src.display_name, who)
            .chars()
            .take(100)
            .collect();
        match clone_project(&s, &src, &st, name, display).await {
            Ok(p) => {
                copies.push(AssignmentCopy {
                    project_id: p.id.clone(),
                    assignment_id: aid.clone(),
                    student_id: st.id.clone(),
                    submissions: 0,
                });
                made.push(p);
            }
            Err(_) => failed.push(st.username.clone()),
        }
    }
    if let Err(e) = s.db.create_assignment(&assignment, &copies).await {
        return db_resp(e);
    }
    s.audit(
        "project",
        &session.user,
        "project_assign",
        &src.display_name,
        &format!("{} students", copies.len()),
        "",
    )
    .await;
    for (p, cp) in made.iter().zip(copies.iter()) {
        auto_share_apply(&s, p, &session.user).await;
        s.notify(
            &cp.student_id,
            "assign",
            json!({
                "assignment": aid,
                "project": p.id,
                "projectName": p.display_name,
                "from": session.user.username,
                "dueAt": req.due_at,
            }),
        )
        .await;
    }
    Json(json!({"assignment": assignment, "copies": made, "failed": failed})).into_response()
}

/// Assignment info for a project: submissions for staff on the source, the
/// caller's own copy state on a student copy.
async fn project_assignment(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    if let Ok(Some((a, c))) = s.db.assignment_for_project(&id).await {
        let mine = c.student_id == session.user.id;
        let student_user = s.db.user_by_id(&c.student_id).await.ok();
        let staff = session.user.role == Role::Owner
            || (session.user.role >= Role::Teacher
                && (s
                    .db
                    .user_in_subtree(&session.user, &c.student_id)
                    .await
                    .unwrap_or(false)
                    || match &student_user {
                        Some(st) => {
                            s.db.teaches_member(&session.user, st)
                                .await
                                .unwrap_or(false)
                        }
                        None => false,
                    }));
        if !mine && !staff {
            return err(StatusCode::NOT_FOUND, "not found");
        }
        if mine && a.hidden {
            return err(StatusCode::NOT_FOUND, "not found");
        }
        return Json(json!({
            "assignment": a,
            "copy": c,
        }))
        .into_response();
    }
    if let Ok(a) = s.db.assignment_for_source(&id).await {
        if session.user.role < Role::Teacher {
            return err(StatusCode::FORBIDDEN, "staff only");
        }
        if project_access(&s, &session, &id).await.is_err() {
            return err(StatusCode::NOT_FOUND, "not found");
        }
        let subs = match s.db.submissions(&a.id).await {
            Ok(v) => v,
            Err(e) => return db_resp(e),
        };
        return Json(json!({
            "assignment": a,
            "submissions": subs,
        }))
        .into_response();
    }
    err(StatusCode::NOT_FOUND, "not an assignment")
}

/// Revealed assignments assigned to the caller (student view).
async fn my_assignments(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match s.db.assignments_for_student(&session.user.id).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct AssignmentPatch {
    #[serde(rename = "allowWithdraw")]
    allow_withdraw: Option<bool>,
    #[serde(rename = "maxSubmissions")]
    max_submissions: Option<i64>,
    #[serde(rename = "dueAt")]
    due_at: Option<i64>,
    hidden: Option<bool>,
    locked: Option<bool>,
}

async fn assignment_editable(
    s: &Arc<AppState>,
    session: &Session,
    id: &str,
) -> Result<Assignment, Response> {
    let a = match s.db.assignment(id).await {
        Ok(a) => a,
        Err(e) => return Err(db_resp(e)),
    };
    if a.teacher_id != session.user.id && session.user.role != Role::Owner {
        return Err(err(StatusCode::FORBIDDEN, "not your assignment"));
    }
    Ok(a)
}

async fn update_assignment(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<AssignmentPatch>,
) -> Response {
    let mut a = match assignment_editable(&s, &session, &id).await {
        Ok(a) => a,
        Err(r) => return r,
    };
    if let Some(v) = req.allow_withdraw {
        a.allow_withdraw = v;
    }
    if let Some(v) = req.max_submissions {
        if v < 0 {
            return err(StatusCode::BAD_REQUEST, "maxSubmissions >= 0");
        }
        a.max_submissions = v;
    }
    if let Some(v) = req.due_at {
        if v < 0 {
            return err(StatusCode::BAD_REQUEST, "dueAt >= 0");
        }
        a.due_at = v;
    }
    if let Some(v) = req.hidden {
        a.hidden = v;
    }
    if let Some(v) = req.locked {
        a.locked = v;
    }
    if let Err(e) = s.db.update_assignment(&a).await {
        return db_resp(e);
    }
    s.audit(
        "assignment",
        &session.user,
        "assignment_update",
        &a.id,
        "",
        "",
    )
    .await;
    Json(json!(a)).into_response()
}

/// Unlink an assignment: copies stay as ordinary student projects.
async fn delete_assignment(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let a = match assignment_editable(&s, &session, &id).await {
        Ok(a) => a,
        Err(r) => return r,
    };
    if let Err(e) = s.db.delete_assignment(&a.id).await {
        return db_resp(e);
    }
    s.audit(
        "assignment",
        &session.user,
        "assignment_delete",
        &a.id,
        "",
        "",
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

#[derive(Deserialize)]
struct FileQuery {
    #[serde(default)]
    path: String,
    #[serde(default)]
    dl: bool,
    #[serde(default)]
    done: bool,
    #[serde(rename = "clientId", default)]
    client_id: String,
    #[serde(default)]
    base: String,
    start: Option<u64>,
    end: Option<u64>,
}

async fn list_files(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Query(q): Query<FileQuery>,
) -> Response {
    let p = match read_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let rel = q.path.trim_matches('/');
    if rel.is_empty() {
        let out: Vec<files::FileEntry> = files::ROOT_FOLDERS
            .iter()
            .map(|f| files::FileEntry {
                name: f.to_string(),
                path: f.to_string(),
                kind: "dir".into(),
                size: 0,
                modified: 0,
                rev: String::new(),
                sha256: String::new(),
            })
            .collect();
        return Json(json!(out)).into_response();
    }
    let key = match files::clean_rel_key(rel) {
        Ok(k) => k,
        Err(e) => return fs_resp(e),
    };
    match crate::cas::list_entries(&s, &p, &key).await {
        Ok(out) => Json(json!(out)).into_response(),
        Err(e) => err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    }
}

/// One flat listing of the whole project tree: the desktop client's sync
/// engine diffs it against its local checkout instead of walking folders.
async fn project_manifest(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let p = match read_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    match crate::cas::project_entries(&s, &p).await {
        Ok(out) => Json(json!(out)).into_response(),
        Err(e) => err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    }
}

const DEFAULT_BACKUP_COUNT: usize = 5;
const MAX_BACKUP_COUNT: usize = 20;

async fn backup_limit(s: &Arc<AppState>) -> usize {
    s.db.setting_get("backup_count")
        .await
        .ok()
        .flatten()
        .and_then(|v| v.parse::<usize>().ok())
        .filter(|v| (1..=MAX_BACKUP_COUNT).contains(v))
        .unwrap_or(DEFAULT_BACKUP_COUNT)
}

async fn list_backups(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let p = match read_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    match crate::cas::project_entries(&s, &p).await {
        Ok(entries) => {
            let paths: Vec<_> = entries
                .iter()
                .filter(|e| {
                    e.kind == "file"
                        && e.path.starts_with("Backups/")
                        && e.path.matches('/').count() == 1
                })
                .filter_map(|e| e.path.strip_prefix("Backups/"))
                .collect();
            Json(json!({"backups": paths, "limit": backup_limit(&s).await})).into_response()
        }
        Err(e) => err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    }
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct BackupReq {
    app: String,
    path: String,
    #[serde(default)]
    replace_oldest: bool,
}

async fn create_backup(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<BackupReq>,
) -> Response {
    let p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if !matches!(req.app.as_str(), "filmcraft" | "scriptcraft" | "deckcraft") {
        return err(StatusCode::BAD_REQUEST, "unknown editor");
    }
    let path = match files::clean_rel_key(&req.path) {
        Ok(path) => path,
        Err(e) => return fs_resp(e),
    };
    let ext = key_ext(&path).unwrap_or_default();
    let allowed = match req.app.as_str() {
        "filmcraft" => path == "project.fcproj",
        "scriptcraft" => path.starts_with("Script/") && matches!(ext.as_str(), "fountain" | "fdx"),
        "deckcraft" => {
            path.starts_with("Boards/")
                && matches!(ext.as_str(), "deckcraft" | "pptx" | "potx" | "ppsx")
        }
        _ => false,
    };
    if !allowed {
        return err(StatusCode::BAD_REQUEST, "document does not match editor");
    }
    let source = match crate::cas::read_key(&s, &p, &path).await {
        Ok(v) => v,
        Err(e) => return err(StatusCode::NOT_FOUND, &e),
    };
    let backup_root = "Backups";
    let entries = match crate::cas::project_entries(&s, &p).await {
        Ok(v) => v,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    };
    let backups: Vec<(String, i64)> = entries
        .iter()
        .filter(|e| {
            e.kind == "file" && e.path.starts_with("Backups/") && e.path.matches('/').count() == 1
        })
        .map(|e| (e.path.clone(), e.modified))
        .collect();
    let limit = backup_limit(&s).await;
    if backups.len() >= limit && !req.replace_oldest {
        return (
            StatusCode::CONFLICT,
            Json(json!({"error":"backup limit reached", "limit":limit})),
        )
            .into_response();
    }
    let remove_count = backups.len().saturating_add(1).saturating_sub(limit);
    if remove_count > 0 {
        let mut oldest = backups.iter().collect::<Vec<_>>();
        oldest.sort_by_key(|f| f.1);
        for (backup, _) in oldest.into_iter().take(remove_count) {
            let _ = s.db.file_ref_delete(&p.id, backup).await;
            if let Err(e) = s.blobs.delete(&blob_key(&p.dir, backup)).await {
                if e != "not found" {
                    return err(StatusCode::INTERNAL_SERVER_ERROR, &e);
                }
            }
        }
    }
    let name = path.rsplit('/').next().unwrap_or("project");
    let stem = name.rsplit_once('.').map(|v| v.0).unwrap_or(name);
    let project = p
        .display_name
        .chars()
        .map(|c| {
            if c.is_alphanumeric() || c == '-' || c == '_' {
                c
            } else {
                '-'
            }
        })
        .collect::<String>();
    let snapshot = format!(
        "{backup_root}/{project}-{stem}-{}-{}-{}.{}",
        req.app,
        backup_datetime(AppState::now()),
        &model::new_id()[..8],
        ext
    );
    let tmp = crate::cas::tmp_path(&s, "backup");
    if let Some(parent) = tmp.parent() {
        let _ = tokio::fs::create_dir_all(parent).await;
    }
    let copied = crate::cas::copy_blob_to_hashed_spool(&s, &source, &tmp).await;
    let stored = match copied {
        Ok((hash, size)) => {
            crate::cas::store_hashed_spool(&s, &p, &snapshot, &tmp, &hash, size).await
        }
        Err(e) => Err(e),
    };
    let _ = tokio::fs::remove_file(&tmp).await;
    if let Err(e) = stored {
        return err(StatusCode::INTERNAL_SERVER_ERROR, &e);
    }
    Json(json!({"ok":true, "backup":snapshot, "replaced":backups.len() >= limit})).into_response()
}

fn backup_datetime(unix: i64) -> String {
    let days = unix.div_euclid(86400);
    let seconds = unix.rem_euclid(86400);
    let z = days + 719468;
    let era = z.div_euclid(146097);
    let doe = z - era * 146097;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    let mut year = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let day = doy - (153 * mp + 2) / 5 + 1;
    let month = mp + if mp < 10 { 3 } else { -9 };
    year += if month <= 2 { 1 } else { 0 };
    format!(
        "{year:04}{month:02}{day:02}-{:02}{:02}{:02}",
        seconds / 3600,
        seconds / 60 % 60,
        seconds % 60
    )
}

/// The blob's current rev, or None when it does not exist. Lists the parent
/// prefix so no extra backend call shape is needed.
async fn blob_rev(s: &AppState, project: &Project, key: &str) -> Result<Option<String>, String> {
    if let Some(f) =
        s.db.file_ref(&project.id, key)
            .await
            .map_err(|e| e.to_string())?
    {
        return Ok(Some(f.rev));
    }
    let full = blob_key(&project.dir, key);
    let parent = full.rsplit_once('/').map(|(p, _)| p).unwrap_or("");
    let (_, objects) = s.blobs.list(parent).await?;
    Ok(objects.into_iter().find(|o| o.key == full).map(|o| o.rev))
}

/// `base` is the rev the client last synced. `"none"` means the file must
/// not exist yet. An empty base skips the check (legacy callers).
async fn check_base(
    s: &AppState,
    project: &Project,
    key: &str,
    base: &str,
) -> Result<(), Response> {
    if base.is_empty() {
        return Ok(());
    }
    let cur = blob_rev(s, project, key)
        .await
        .map_err(|e| err(StatusCode::INTERNAL_SERVER_ERROR, &e))?;
    let ok = match (cur.as_deref(), base) {
        (None, "none") => true,
        (Some(r), b) => r == b,
        _ => false,
    };
    if ok {
        Ok(())
    } else {
        Err((
            StatusCode::CONFLICT,
            Json(json!({"error": "stale", "rev": cur})),
        )
            .into_response())
    }
}

/// Lock kind guarding `key`: ScriptCraft owns Script/, DeckCraft owns
/// Boards/, everything else falls under FilmCraft's "edit".
fn write_lock_kind(key: &str) -> &'static str {
    if key.starts_with("Script/") {
        "script"
    } else if key.starts_with("Boards/") {
        "deck"
    } else {
        "edit"
    }
}

/// Reject a write made by a client that lost the edit lock for this file's
/// domain. Legacy writes may still create or edit unlocked files, but they
/// cannot bypass an active lock by omitting clientId.
async fn check_write_lock(
    s: &AppState,
    project_id: &str,
    key: &str,
    client_id: &str,
) -> Result<(), Response> {
    match s.db.lock_get(project_id, write_lock_kind(key)).await {
        Ok(l) if l.expires_at > AppState::now() && l.holder != client_id => {
            Err(err(StatusCode::CONFLICT, "lock lost"))
        }
        Ok(_) | Err(DbError::NotFound) => Ok(()),
        Err(e) => Err(db_resp(e)),
    }
}

async fn quota_exceeded(s: &AppState, owner_id: &str, incoming: u64) -> bool {
    let owner = match s.db.user_by_id(owner_id).await {
        Ok(u) => u,
        Err(_) => return false,
    };
    if owner.quota_bytes <= 0 {
        return false;
    }
    let used = match s.db.projects_by_owner(&owner.id).await {
        Ok(ps) => {
            let mut n = 0u64;
            for p in ps {
                n = n.saturating_add(crate::cas::usage_project(s, &p).await);
            }
            n
        }
        Err(_) => 0,
    };
    used.saturating_add(incoming) > owner.quota_bytes as u64
}

async fn project_usage(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    match read_project(&s, &session, &id).await {
        Ok(p) => {
            let bytes = crate::cas::usage_project(&s, &p).await;
            Json(json!({"bytes": bytes})).into_response()
        }
        Err(r) => r,
    }
}

async fn account_usage(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    match require_manager(&s, &session, &id).await {
        Ok(t) => {
            let bytes = crate::cas::usage_owner(&s, &t).await;
            Json(json!({"bytes": bytes})).into_response()
        }
        Err(r) => r,
    }
}

async fn upload_file(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Query(q): Query<FileQuery>,
    headers: HeaderMap,
    body: Body,
) -> Response {
    let p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let len = match headers
        .get(header::CONTENT_LENGTH)
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.parse::<u64>().ok())
    {
        Some(v) => v,
        None => return err(StatusCode::BAD_REQUEST, "file size required"),
    };
    let _inflight = match crate::auth::UploadPermit::new(&s, &session.user.id, len) {
        Ok(v) => v,
        Err(r) => return r,
    };
    if let Some(r) = storage_gate(&s).await {
        return r;
    }
    let key = match files::clean_rel_key(&q.path) {
        Ok(k) => k,
        Err(e) => return fs_resp(e),
    };
    if !files::upload_allowed(&key) {
        return err(StatusCode::UNSUPPORTED_MEDIA_TYPE, "unsupported file type");
    }
    if let Err(r) = check_write_lock(&s, &id, &key, &q.client_id).await {
        return r;
    }
    if let Err(r) = check_base(&s, &p, &key, &q.base).await {
        return r;
    }
    let _quota = match crate::auth::QuotaPermit::new(&s, &p.owner_id, len).await {
        Ok(v) => v,
        Err(r) => return r,
    };
    let (tmp, written, hash) = match spool_body(&s, body, s.cfg.max_upload).await {
        Ok(v) => v,
        Err(r) => return r,
    };
    if let Err(r) = sniff_spool(&tmp, &key).await {
        return r;
    }
    let put = crate::cas::store_hashed_spool(&s, &p, &key, &tmp, &hash, written).await;
    let _ = tokio::fs::remove_file(&tmp).await;
    if let Err(e) = put {
        return err(StatusCode::INTERNAL_SERVER_ERROR, &e);
    }
    crate::proxies::spawn_generate(s.clone(), p.dir.clone(), key.clone());
    s.audit(
        "project",
        &session.user,
        "upload",
        &p.display_name,
        &q.path,
        "",
    )
    .await;
    Json(json!({"ok": true, "size": written})).into_response()
}

#[derive(Deserialize)]
struct UploadStart {
    path: String,
    size: u64,
    #[serde(default, rename = "clientId")]
    client_id: String,
    #[serde(default)]
    base: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct InstantUploadReq {
    path: String,
    sha256: String,
    size: u64,
    #[serde(default, rename = "clientId")]
    client_id: String,
    #[serde(default)]
    base: String,
}

async fn instant_upload(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    parts: axum::http::request::Parts,
    Json(req): Json<InstantUploadReq>,
) -> Response {
    if link_throttle(&s, client_ip(&s, &parts)) {
        return err(StatusCode::TOO_MANY_REQUESTS, "rate limited");
    }
    let p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let key = match files::clean_rel_key(&req.path) {
        Ok(k) => k,
        Err(e) => return fs_resp(e),
    };
    if !files::upload_allowed(&key) {
        return err(StatusCode::UNSUPPORTED_MEDIA_TYPE, "unsupported file type");
    }
    if let Err(r) = check_write_lock(&s, &id, &key, &req.client_id).await {
        return r;
    }
    if let Err(r) = check_base(&s, &p, &key, &req.base).await {
        return r;
    }
    let _quota = match crate::auth::QuotaPermit::new(&s, &p.owner_id, req.size).await {
        Ok(v) => v,
        Err(r) => return r,
    };
    match crate::cas::instant_reference(&s, &p, &key, &req.sha256, req.size, &session.user.id).await
    {
        Ok(true) => {
            crate::proxies::spawn_generate(s.clone(), p.dir.clone(), key.clone());
            Json(json!({"stored": true, "size": req.size})).into_response()
        }
        Ok(false) => Json(json!({"stored": false, "uploadRequired": true})).into_response(),
        Err(e) => err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    }
}

#[derive(Deserialize)]
struct ChunkQuery {
    offset: u64,
}

fn chunk_upload(s: &AppState, session: &Session, uid: &str) -> Option<ChunkUpload> {
    s.chunk_uploads
        .lock()
        .unwrap()
        .get(uid)
        .filter(|u| u.user == session.user.id)
        .cloned()
}

async fn upload_start(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(b): Json<UploadStart>,
) -> Response {
    let p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if let Some(r) = storage_gate(&s).await {
        return r;
    }
    let key = match files::clean_rel_key(&b.path) {
        Ok(k) => k,
        Err(e) => return fs_resp(e),
    };
    if !files::upload_allowed(&key) {
        return err(StatusCode::UNSUPPORTED_MEDIA_TYPE, "unsupported file type");
    }
    if let Err(r) = check_write_lock(&s, &id, &key, &b.client_id).await {
        return r;
    }
    if let Err(r) = check_base(&s, &p, &key, &b.base).await {
        return r;
    }
    if b.size == 0 {
        return err(StatusCode::BAD_REQUEST, "file size required");
    }
    if !crate::auth::upload_try_start(&s, &session.user.id) {
        return err(StatusCode::TOO_MANY_REQUESTS, "too many uploads in flight");
    }
    if !crate::auth::quota_try_reserve(&s, &p.owner_id, b.size).await {
        crate::auth::upload_finish(&s, &session.user.id);
        return err(StatusCode::PAYLOAD_TOO_LARGE, "storage quota exceeded");
    }
    let uid = model::new_id();
    let tmp = s.cfg.data_dir.join("tmp").join(format!("chunk-{uid}"));
    let _ = tokio::fs::create_dir_all(tmp.parent().unwrap()).await;
    if let Err(e) = tokio::fs::File::create(&tmp).await {
        crate::auth::quota_release(&s, &p.owner_id, b.size);
        crate::auth::upload_finish(&s, &session.user.id);
        return err(StatusCode::INTERNAL_SERVER_ERROR, &e.to_string());
    }
    s.chunk_uploads.lock().unwrap().insert(
        uid.clone(),
        ChunkUpload {
            project: p.id,
            dir: p.dir,
            display_name: p.display_name,
            user: session.user.id,
            key,
            client_id: b.client_id,
            owner: p.owner_id,
            size: b.size,
            tmp,
            received: 0,
            touched: AppState::now(),
            hasher: Sha256::new(),
            base: b.base,
            write: Arc::new(tokio::sync::Mutex::new(())),
        },
    );
    Json(json!({"id": uid})).into_response()
}

fn chunk_remove(s: &AppState, uid: &str) -> Option<ChunkUpload> {
    let u = s.chunk_uploads.lock().unwrap().remove(uid)?;
    crate::auth::quota_release(s, &u.owner, u.size);
    crate::auth::upload_finish(s, &u.user);
    Some(u)
}

async fn media_token(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    if let Err(r) = edit_project(&s, &session, &id).await {
        return r;
    }
    let token = model::new_token();
    let expires = AppState::now() + 24 * 3600;
    if let Err(e) =
        s.db.create_media_token(&model::token_hash(&token), &session.user.id, &id, expires)
            .await
    {
        return err(
            StatusCode::INTERNAL_SERVER_ERROR,
            &format!("media token: {e}"),
        );
    }
    Json(json!({"token": token, "expiresAt": expires})).into_response()
}

async fn upload_status(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(uid): Path<String>,
) -> Response {
    match chunk_upload(&s, &session, &uid) {
        Some(u) => Json(json!({"received": u.received})).into_response(),
        None => err(StatusCode::NOT_FOUND, "unknown upload"),
    }
}

async fn upload_chunk(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(uid): Path<String>,
    Query(q): Query<ChunkQuery>,
    headers: HeaderMap,
    body: Body,
) -> Response {
    let first = match chunk_upload(&s, &session, &uid) {
        Some(u) => u,
        None => return err(StatusCode::NOT_FOUND, "unknown upload"),
    };
    let write = first.write.clone();
    let _write_guard = write.lock().await;
    let u = match chunk_upload(&s, &session, &uid) {
        Some(u) => u,
        None => return err(StatusCode::NOT_FOUND, "unknown upload"),
    };
    if let Some(r) = storage_gate(&s).await {
        return r;
    }
    if q.offset != u.received {
        return (StatusCode::CONFLICT, Json(json!({"received": u.received}))).into_response();
    }
    if headers
        .get(header::CONTENT_LENGTH)
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.parse::<u64>().ok())
        .unwrap_or(0)
        > s.cfg.max_upload
    {
        return err(StatusCode::PAYLOAD_TOO_LARGE, "chunk too large");
    }
    let mut f = match tokio::fs::OpenOptions::new()
        .append(true)
        .open(&u.tmp)
        .await
    {
        Ok(f) => f,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e.to_string()),
    };
    let mut stream = body.into_data_stream();
    let mut n: u64 = 0;
    let mut failed = false;
    let first = u.received == 0;
    let mut head: Vec<u8> = Vec::new();
    let mut bad_type = false;
    let mut hasher = u.hasher.clone();
    while let Some(c) = stream.next().await {
        match c {
            Ok(b) => {
                if first && head.len() < 512 {
                    head.extend_from_slice(&b[..(512 - head.len()).min(b.len())]);
                    if head.len() >= 512 && !files::sniff_ok(&u.key, &head) {
                        bad_type = true;
                        break;
                    }
                }
                n += b.len() as u64;
                hasher.update(&b);
                if n > s.cfg.max_upload
                    || u.received + n > u.size
                    || tokio::io::AsyncWriteExt::write_all(&mut f, &b)
                        .await
                        .is_err()
                {
                    failed = true;
                    break;
                }
            }
            Err(_) => {
                failed = true;
                break;
            }
        }
    }
    if tokio::io::AsyncWriteExt::flush(&mut f).await.is_err() {
        failed = true;
    }
    if first && !bad_type && head.len() < 512 && !files::sniff_ok(&u.key, &head) {
        bad_type = true;
    }
    if bad_type {
        drop(f);
        let _ = tokio::fs::remove_file(&u.tmp).await;
        chunk_remove(&s, &uid);
        return err(
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            files::type_reject_message(&u.key),
        );
    }
    if failed {
        let _ = f.set_len(u.received).await;
        return err(StatusCode::PAYLOAD_TOO_LARGE, "chunk too large");
    }
    let mut m = s.chunk_uploads.lock().unwrap();
    if let Some(v) = m.get_mut(&uid) {
        v.received += n;
        v.touched = AppState::now();
        v.hasher = hasher;
    }
    Json(json!({"received": u.received + n})).into_response()
}

async fn upload_complete(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(uid): Path<String>,
) -> Response {
    let first = match chunk_upload(&s, &session, &uid) {
        Some(u) => u,
        None => return err(StatusCode::NOT_FOUND, "unknown upload"),
    };
    let write = first.write.clone();
    let _write_guard = write.lock().await;
    let u = match chunk_upload(&s, &session, &uid) {
        Some(u) => u,
        None => return err(StatusCode::NOT_FOUND, "unknown upload"),
    };
    if let Err(r) = check_write_lock(&s, &u.project, &u.key, &u.client_id).await {
        return r;
    }
    if u.received != u.size {
        return (
            StatusCode::CONFLICT,
            Json(json!({"received": u.received, "size": u.size})),
        )
            .into_response();
    }
    if let Err(r) = sniff_spool(&u.tmp, &u.key).await {
        chunk_remove(&s, &uid);
        return r;
    }
    let project = match s.db.project_by_id(&u.project).await {
        Ok(p) => p,
        Err(e) => return db_resp(e),
    };
    if let Err(r) = check_base(&s, &project, &u.key, &u.base).await {
        let _ = tokio::fs::remove_file(&u.tmp).await;
        chunk_remove(&s, &uid);
        return r;
    }
    let digest = hex::encode(u.hasher.finalize());
    let put =
        crate::cas::store_hashed_spool(&s, &project, &u.key, &u.tmp, &digest, u.received).await;
    let _ = tokio::fs::remove_file(&u.tmp).await;
    chunk_remove(&s, &uid);
    if let Err(e) = put {
        return err(StatusCode::INTERNAL_SERVER_ERROR, &e);
    }
    crate::proxies::spawn_generate(s.clone(), u.dir.clone(), u.key.clone());
    s.audit(
        "project",
        &session.user,
        "upload",
        &u.display_name,
        &u.key,
        "",
    )
    .await;
    tracing::info!(
        "upload complete project={} path={} bytes={}",
        u.project,
        u.key,
        u.received
    );
    Json(json!({"ok": true, "size": u.received})).into_response()
}

async fn upload_cancel(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(uid): Path<String>,
) -> Response {
    let first = match chunk_upload(&s, &session, &uid) {
        Some(u) => u,
        None => return err(StatusCode::NOT_FOUND, "unknown upload"),
    };
    let write = first.write.clone();
    let _write_guard = write.lock().await;
    let u = match chunk_upload(&s, &session, &uid) {
        Some(u) => u,
        None => return err(StatusCode::NOT_FOUND, "unknown upload"),
    };
    let _ = tokio::fs::remove_file(&u.tmp).await;
    chunk_remove(&s, &uid);
    Json(json!({"ok": true})).into_response()
}

/// Check a spooled upload's first bytes against the type its extension
/// claims. Removes the spool file on rejection.
async fn sniff_spool(tmp: &std::path::Path, key: &str) -> Result<(), Response> {
    use tokio::io::AsyncReadExt;
    let mut head = [0u8; 512];
    let mut n = 0;
    {
        let mut f = match tokio::fs::File::open(tmp).await {
            Ok(f) => f,
            Err(e) => return Err(fs_resp(e.into())),
        };
        while n < head.len() {
            match f.read(&mut head[n..]).await {
                Ok(0) => break,
                Ok(m) => n += m,
                Err(e) => return Err(fs_resp(e.into())),
            }
        }
    }
    if files::sniff_ok(key, &head[..n]) {
        Ok(())
    } else {
        let _ = tokio::fs::remove_file(tmp).await;
        Err(err(
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            files::type_reject_message(key),
        ))
    }
}

/// Spool a request body to a temp file with a size cap. Returns the temp path
/// and bytes written; the caller moves or deletes the file.
async fn spool_body(
    s: &AppState,
    body: Body,
    max: u64,
) -> Result<(std::path::PathBuf, u64, String), Response> {
    let tmp = s
        .cfg
        .data_dir
        .join("tmp")
        .join(format!("up-{}", model::new_id()));
    let _ = tokio::fs::create_dir_all(tmp.parent().unwrap()).await;
    let mut f = tokio::fs::File::create(&tmp)
        .await
        .map_err(|e| fs_resp(e.into()))?;
    let mut stream = body.into_data_stream();
    let mut written: u64 = 0;
    let mut hasher = Sha256::new();
    let mut failed: Option<Response> = None;
    while let Some(chunk) = stream.next().await {
        match chunk {
            Ok(b) => {
                written += b.len() as u64;
                if written > max {
                    failed = Some(err(StatusCode::PAYLOAD_TOO_LARGE, "file too large"));
                    break;
                }
                hasher.update(&b);
                if let Err(e) = tokio::io::AsyncWriteExt::write_all(&mut f, &b).await {
                    failed = Some(fs_resp(e.into()));
                    break;
                }
            }
            Err(e) => {
                failed = Some(err(StatusCode::BAD_REQUEST, &e.to_string()));
                break;
            }
        }
    }
    if let Err(e) = tokio::io::AsyncWriteExt::flush(&mut f).await {
        if failed.is_none() {
            failed = Some(fs_resp(e.into()));
        }
    }
    drop(f);
    if let Some(r) = failed {
        let _ = tokio::fs::remove_file(&tmp).await;
        return Err(r);
    }
    Ok((tmp, written, hex::encode(hasher.finalize())))
}

#[derive(Deserialize)]
struct PathReq {
    path: String,
    #[serde(default, rename = "clientId")]
    client_id: String,
}

async fn mkdir(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<PathReq>,
) -> Response {
    let p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if let Ok(k) = files::clean_rel_key(&req.path) {
        if let Err(r) = check_write_lock(&s, &id, &k, &req.client_id).await {
            return r;
        }
    }
    match files::clean_rel_key(&req.path) {
        Ok(k) => match s.blobs.mkdir(&blob_key(&p.dir, &k)).await {
            Ok(()) => {
                s.audit("project", &session.user, "mkdir", &p.display_name, &k, "")
                    .await;
                Json(json!({"ok": true})).into_response()
            }
            Err(e) => err(StatusCode::INTERNAL_SERVER_ERROR, &e),
        },
        Err(e) => fs_resp(e),
    }
}

#[derive(Deserialize)]
struct MoveReq {
    from: String,
    to: String,
    #[serde(default, rename = "clientId")]
    client_id: String,
    #[serde(default)]
    base: String,
}

async fn move_file(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<MoveReq>,
) -> Response {
    let p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let (fk, tk) = match (
        files::clean_rel_key(&req.from),
        files::clean_rel_key(&req.to),
    ) {
        (Ok(a), Ok(b)) => (a, b),
        _ => return err(StatusCode::BAD_REQUEST, "bad path"),
    };
    if fk == tk || tk.starts_with(&format!("{fk}/")) {
        return err(StatusCode::BAD_REQUEST, "bad path");
    }
    if let Err(r) = check_write_lock(&s, &id, &fk, &req.client_id).await {
        return r;
    }
    if let Err(r) = check_write_lock(&s, &id, &tk, &req.client_id).await {
        return r;
    }
    if let Err(r) = check_base(&s, &p, &fk, &req.base).await {
        return r;
    }
    if let Err(e) = crate::cas::migrate_project(&s, &p).await {
        return err(StatusCode::INTERNAL_SERVER_ERROR, &e);
    }
    let logical_file = matches!(s.db.file_ref(&p.id, &fk).await, Ok(Some(_)));
    if logical_file {
        if let Some(from_ext) = key_ext(&fk) {
            if key_ext(&tk).as_deref() != Some(from_ext.as_str()) {
                return err(StatusCode::BAD_REQUEST, "extension change is not allowed");
            }
        }
    }
    let moved = match s.db.file_ref_move_prefix(&p.id, &fk, &tk).await {
        Ok(n) => n,
        Err(crate::store::DbError::Conflict) => return err(StatusCode::CONFLICT, "exists"),
        Err(e) => return db_resp(e),
    };
    if moved > 0 {
        let old = blob_key(&p.dir, &fk);
        let _ = s.blobs.rename(&old, &blob_key(&p.dir, &tk)).await;
        if let Some(old_proxy) = crate::proxies::proxy_key(&fk) {
            let _ = s.db.file_ref_delete(&p.id, &old_proxy).await;
            let _ = s.blobs.delete(&blob_key(&p.dir, &old_proxy)).await;
        }
        crate::proxies::spawn_generate(s.clone(), p.dir.clone(), tk.clone());
        s.audit(
            "project",
            &session.user,
            "move",
            &p.display_name,
            &format!("{} -> {}", req.from, req.to),
            "",
        )
        .await;
        return Json(json!({"ok": true})).into_response();
    }
    if let Some(from_ext) = key_ext(&fk) {
        if s.blobs.head(&blob_key(&p.dir, &fk)).await.is_ok()
            && key_ext(&tk).as_deref() != Some(from_ext.as_str())
        {
            return err(StatusCode::BAD_REQUEST, "extension change is not allowed");
        }
    }
    match s
        .blobs
        .rename(&blob_key(&p.dir, &fk), &blob_key(&p.dir, &tk))
        .await
    {
        Ok(()) => {
            if let Some(old_proxy) = crate::proxies::proxy_key(&fk) {
                let _ = s.blobs.delete(&blob_key(&p.dir, &old_proxy)).await;
            }
            crate::proxies::spawn_generate(s.clone(), p.dir.clone(), tk.clone());
            s.audit(
                "project",
                &session.user,
                "move",
                &p.display_name,
                &format!("{} -> {}", req.from, req.to),
                "",
            )
            .await;
            Json(json!({"ok": true})).into_response()
        }
        Err(e) if e == "exists" => err(StatusCode::CONFLICT, &e),
        Err(e) => err(StatusCode::BAD_REQUEST, &e),
    }
}
async fn delete_file(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Query(q): Query<FileQuery>,
) -> Response {
    let p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let key = match files::clean_rel_key(&q.path) {
        Ok(k) if k.split('/').count() > 1 => k,
        _ => return err(StatusCode::FORBIDDEN, "cannot delete root folder"),
    };
    if let Err(r) = check_write_lock(&s, &id, &key, &q.client_id).await {
        return r;
    }
    if let Err(r) = check_base(&s, &p, &key, &q.base).await {
        return r;
    }
    let refs = match s.db.file_ref_delete_prefix(&p.id, &key).await {
        Ok(v) => v,
        Err(e) => return db_resp(e),
    };
    let removed = refs.len();
    let legacy = s.blobs.delete(&blob_key(&p.dir, &key)).await;
    if removed == 0 && legacy.as_ref().err().map(String::as_str) == Some("not found") {
        return err(StatusCode::NOT_FOUND, "not found");
    }
    if let Err(e) = legacy {
        if e != "not found" {
            return err(StatusCode::INTERNAL_SERVER_ERROR, &e);
        }
    }
    if let Some(proxy) = crate::proxies::proxy_key(&key) {
        let _ = s.db.file_ref_delete(&p.id, &proxy).await;
        let _ = s.blobs.delete(&blob_key(&p.dir, &proxy)).await;
    }
    if let Some(original) = crate::proxies::proxy_original(&key) {
        crate::proxies::spawn_generate(s.clone(), p.dir.clone(), original);
    }
    s.audit(
        "project",
        &session.user,
        "delete_file",
        &p.display_name,
        &q.path,
        "",
    )
    .await;
    Json(json!({"ok": true})).into_response()
}
async fn download(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Query(q): Query<FileQuery>,
    headers: HeaderMap,
) -> Response {
    let p = match read_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let key = match files::clean_rel_key(&q.path) {
        Ok(k) => k,
        Err(e) => return fs_resp(e),
    };
    if key == files::PROJECT_FILE && q.start.is_none() && !headers.contains_key(header::RANGE) {
        return serve_project_document(&s, &p.dir).await;
    }
    let range = q.start.map(|a| (a, q.end.unwrap_or(u64::MAX)));
    let object = match crate::cas::read_key(&s, &p, &key).await {
        Ok(k) => k,
        Err(e) => return err(StatusCode::NOT_FOUND, &e),
    };
    serve_blob(&s, &object, &key, &headers, q.dl, range).await
}

async fn serve_project_document(s: &Arc<AppState>, dir: &str) -> Response {
    use tokio::io::AsyncReadExt;
    let legacy_key = blob_key(dir, files::PROJECT_FILE);
    let project = match s
        .db
        .project_by_id(dir.rsplit('/').next().unwrap_or(dir))
        .await
    {
        Ok(p) => p,
        Err(_) => {
            let (_, stream) = match s.blobs.get(&legacy_key).await {
                Ok(v) => v,
                Err(e) => return err(StatusCode::NOT_FOUND, &e),
            };
            let mut reader = tokio_util::io::StreamReader::new(stream);
            let mut bytes = Vec::new();
            if reader.read_to_end(&mut bytes).await.is_err() {
                return err(StatusCode::INTERNAL_SERVER_ERROR, "read failed");
            }
            let bytes = crate::proxies::attach_document(s, dir, &bytes).await;
            return Response::builder()
                .header(header::CONTENT_TYPE, "application/json")
                .header(header::CONTENT_LENGTH, bytes.len())
                .body(Body::from(bytes))
                .unwrap_or_else(|_| err(StatusCode::INTERNAL_SERVER_ERROR, "download"));
        }
    };
    let key = crate::cas::read_key(s, &project, files::PROJECT_FILE)
        .await
        .unwrap_or(legacy_key);
    let (_, stream) = match s.blobs.get(&key).await {
        Ok(v) => v,
        Err(e) => return err(StatusCode::NOT_FOUND, &e),
    };
    let mut reader = tokio_util::io::StreamReader::new(stream);
    let mut bytes = Vec::new();
    if reader.read_to_end(&mut bytes).await.is_err() {
        return err(StatusCode::INTERNAL_SERVER_ERROR, "read failed");
    }
    let bytes = crate::proxies::attach_document(s, dir, &bytes).await;
    Response::builder()
        .header(header::CONTENT_TYPE, "application/json")
        .header(header::CONTENT_LENGTH, bytes.len())
        .body(Body::from(bytes))
        .unwrap_or_else(|_| err(StatusCode::INTERNAL_SERVER_ERROR, "download"))
}

fn thumb_key(dir: &str, rel: &str, size: u64) -> String {
    let mut h: u64 = 0xcbf29ce484222325;
    for b in rel.as_bytes() {
        h = (h ^ *b as u64).wrapping_mul(0x100000001b3);
    }
    format!("{dir}.thumbs/{h:016x}-{size:x}.jpg")
}

async fn make_thumb(s: &Arc<AppState>, src: &str, dst: &str) -> Result<(), String> {
    use tokio::io::AsyncWriteExt;
    let (_, stream) = s.blobs.get(src).await?;
    let mut reader = tokio_util::io::StreamReader::new(stream);
    let tmp = std::env::temp_dir().join(format!("wfm-thumb-{}", rand::random::<u64>()));
    {
        let mut f = tokio::fs::File::create(&tmp)
            .await
            .map_err(|e| e.to_string())?;
        tokio::io::copy(&mut reader, &mut f)
            .await
            .map_err(|e| e.to_string())?;
        f.flush().await.map_err(|e| e.to_string())?;
    }
    let out = tmp.with_extension("jpg");
    let st = tokio::time::timeout(
        std::time::Duration::from_secs(30),
        tokio::process::Command::new(&s.cfg.ffmpeg)
            .arg("-y")
            .arg("-loglevel")
            .arg("error")
            .arg("-i")
            .arg(&tmp)
            .arg("-frames:v")
            .arg("1")
            .arg("-vf")
            .arg("scale=320:-2")
            .arg("-q:v")
            .arg("4")
            .arg(&out)
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .status(),
    )
    .await
    .map_err(|_| "thumbnail timed out".to_string())?
    .map_err(|e| e.to_string())?;
    let _ = tokio::fs::remove_file(&tmp).await;
    if !st.success() {
        let _ = tokio::fs::remove_file(&out).await;
        return Err("thumbnail failed".into());
    }
    let bytes = tokio::fs::read(&out).await.map_err(|e| e.to_string())?;
    let _ = tokio::fs::remove_file(&out).await;
    let len = bytes.len() as u64;
    let mut cur = std::io::Cursor::new(bytes);
    s.blobs.put(dst, len, &mut cur).await
}

#[derive(Deserialize)]
struct ZipQuery {
    paths: String,
}

async fn collect_zip(s: &Arc<AppState>, p: &Project, rel: &str, out: &mut Vec<(String, String)>) {
    if let Ok(entries) = crate::cas::project_entries(s, p).await {
        let prefix = format!("{rel}/");
        for e in entries {
            if e.kind == "file" && (e.path == rel || e.path.starts_with(&prefix)) {
                if let Ok(key) = crate::cas::read_key(s, p, &e.path).await {
                    out.push((e.path, key));
                }
            }
        }
    }
}
async fn zip_download(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Query(q): Query<ZipQuery>,
) -> Response {
    let p = match read_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let mut entries: Vec<(String, String)> = Vec::new();
    for raw in q.paths.split(',') {
        let rel = match files::clean_rel_key(raw.trim()) {
            Ok(k) => k,
            Err(e) => return fs_resp(e),
        };
        collect_zip(&s, &p, &rel, &mut entries).await;
    }
    let mut seen = std::collections::HashSet::new();
    entries.retain(|(path, _)| seen.insert(path.clone()));
    if entries.is_empty() {
        return err(StatusCode::NOT_FOUND, "nothing to zip");
    }
    let blobs = s.blobs.clone();
    let stream: std::pin::Pin<
        Box<dyn futures::Stream<Item = Result<Bytes, std::io::Error>> + Send>,
    > = Box::pin(async_stream::try_stream! {
        let mut recs: Vec<crate::zip::Rec> = Vec::with_capacity(entries.len());
        let mut off: u64 = 0;
        for (name, key) in entries {
            let size = blobs
                .head(&key)
                .await
                .map_err(std::io::Error::other)?;
            let h = crate::zip::local_header(&name, size);
            let rec_off = off;
            off += h.len() as u64 + size + 24;
            yield Bytes::from(h);
            let (_, mut data) = blobs
                .get(&key)
                .await
                .map_err(|e| std::io::Error::other(e))?;
            let mut crc = crc32fast::Hasher::new();
            while let Some(chunk) = data.next().await {
                let b = chunk.map_err(|e| std::io::Error::other(e))?;
                crc.update(&b);
                yield b;
            }
            let c = crc.finalize();
            let dd = crate::zip::data_desc(c, size);
            yield Bytes::from(dd);
            recs.push(crate::zip::Rec { name, crc: c, size, offset: rec_off });
        }
        let cd_off = off;
        yield Bytes::from(crate::zip::end(&recs, cd_off));
    });
    Response::builder()
        .header(header::CONTENT_TYPE, "application/zip")
        .header(
            header::CONTENT_DISPOSITION,
            format!("attachment; filename=\"{}.zip\"", p.name),
        )
        .body(Body::from_stream(stream))
        .unwrap_or_else(|_| err(StatusCode::INTERNAL_SERVER_ERROR, "zip"))
}

async fn thumb(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Query(q): Query<FileQuery>,
) -> Response {
    let p = match read_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let key = match files::clean_rel_key(&q.path) {
        Ok(k) if files::thumbable(&k) => k,
        _ => return err(StatusCode::NOT_FOUND, "no thumbnail"),
    };
    let source_key = match crate::cas::read_key(&s, &p, &key).await {
        Ok(k) => k,
        Err(_) => return err(StatusCode::NOT_FOUND, "not found"),
    };
    let size = match s.blobs.head(&source_key).await {
        Ok(v) => v,
        Err(_) => return err(StatusCode::NOT_FOUND, "not found"),
    };
    if size > 1024 * 1024 * 1024 {
        return err(StatusCode::NOT_FOUND, "source too large");
    }
    let tk = thumb_key(&p.dir, &key, size);
    if s.blobs.head(&tk).await.is_err() {
        let leader = s.thumb_jobs.lock().unwrap().insert(tk.clone());
        if !leader {
            for _ in 0..50 {
                tokio::time::sleep(std::time::Duration::from_millis(100)).await;
                if s.blobs.head(&tk).await.is_ok() || !s.thumb_jobs.lock().unwrap().contains(&tk) {
                    break;
                }
            }
            if s.blobs.head(&tk).await.is_err() {
                return err(StatusCode::SERVICE_UNAVAILABLE, "thumbnail busy");
            }
        } else {
            if crate::auth::write_throttle(
                &s,
                &format!("thumb:{}", session.user.id),
                20,
                std::time::Duration::from_secs(60),
            ) {
                s.thumb_jobs.lock().unwrap().remove(&tk);
                return err(StatusCode::TOO_MANY_REQUESTS, "rate limited");
            }
            let permit = match s.thumb_permits.clone().acquire_owned().await {
                Ok(p) => p,
                Err(_) => {
                    s.thumb_jobs.lock().unwrap().remove(&tk);
                    return err(StatusCode::SERVICE_UNAVAILABLE, "thumbnail busy");
                }
            };
            let made = make_thumb(&s, &source_key, &tk).await;
            drop(permit);
            s.thumb_jobs.lock().unwrap().remove(&tk);
            if let Err(e) = made {
                return err(StatusCode::NOT_FOUND, &e);
            }
        }
    }
    serve_blob(&s, &tk, "thumb.jpg", &HeaderMap::new(), false, None).await
}

async fn serve_blob(
    s: &Arc<AppState>,
    key: &str,
    name: &str,
    headers: &HeaderMap,
    attachment: bool,
    range: Option<(u64, u64)>,
) -> Response {
    let size = match s.blobs.head(key).await {
        Ok(v) => v,
        Err(_) => return err(StatusCode::NOT_FOUND, "not found"),
    };
    // A `start`/`end` query pair asks for a range without the `Range` header, which some
    // browsers cannot send on fetch and some proxies drop.
    let (start, end, partial) = match range.map(|(a, b)| (a, b.min(size.saturating_sub(1)))) {
        Some((a, b)) if a <= b => (a, b, true),
        Some(_) => return range_unsatisfiable(size),
        None => match headers.get(header::RANGE).and_then(|v| v.to_str().ok()) {
            Some(r) => match parse_range(r, size) {
                Some((a, b)) => (a, b, true),
                None => return range_unsatisfiable(size),
            },
            None => (0u64, size.saturating_sub(1), false),
        },
    };
    if size == 0 {
        let mut r = Response::new(Body::empty());
        *r.status_mut() = StatusCode::OK;
        return r;
    }
    let (_, end, stream) = match s.blobs.get_range(key, start, end).await {
        Ok(v) => v,
        Err(e) => return err(StatusCode::NOT_FOUND, &e),
    };
    let mime = mime_guess::from_path(name)
        .first_or_octet_stream()
        .to_string();
    let len = end.saturating_sub(start) + 1;
    let status = if partial {
        StatusCode::PARTIAL_CONTENT
    } else {
        StatusCode::OK
    };
    let mut r = Response::new(Body::from_stream(stream));
    *r.status_mut() = status;
    let h = r.headers_mut();
    h.insert(header::CONTENT_TYPE, HeaderValue::from_str(&mime).unwrap());
    h.insert(
        header::CONTENT_LENGTH,
        HeaderValue::from_str(&len.to_string()).unwrap(),
    );
    h.insert(header::ACCEPT_RANGES, HeaderValue::from_static("bytes"));
    h.insert(
        header::CONTENT_SECURITY_POLICY,
        HeaderValue::from_static("sandbox"),
    );
    if partial {
        h.insert(
            header::CONTENT_RANGE,
            HeaderValue::from_str(&format!("bytes {start}-{end}/{size}")).unwrap(),
        );
    }
    if attachment {
        let fname = name.rsplit('/').next().unwrap_or(name);
        let safe: String = fname
            .chars()
            .map(|c| {
                if c.is_ascii_alphanumeric() || "._- ".contains(c) {
                    c
                } else {
                    '_'
                }
            })
            .collect();
        let encoded =
            percent_encoding::utf8_percent_encode(fname, percent_encoding::NON_ALPHANUMERIC)
                .to_string();
        h.insert(
            header::CONTENT_DISPOSITION,
            HeaderValue::from_str(&format!(
                "attachment; filename=\"{safe}\"; filename*=UTF-8''{encoded}"
            ))
            .unwrap(),
        );
    }
    r
}

fn range_unsatisfiable(size: u64) -> Response {
    Response::builder()
        .status(StatusCode::RANGE_NOT_SATISFIABLE)
        .header(header::CONTENT_RANGE, format!("bytes */{size}"))
        .body(Body::empty())
        .unwrap_or_else(|_| err(StatusCode::INTERNAL_SERVER_ERROR, "range"))
}

fn parse_range(v: &str, size: u64) -> Option<(u64, u64)> {
    if size == 0 {
        return None;
    }
    let v = v.strip_prefix("bytes=")?;
    let (a, b) = v.split_once('-')?;
    let last = size - 1;
    let (start, end) = if a.is_empty() {
        let n: u64 = b.parse().ok()?;
        (size.saturating_sub(n), last)
    } else {
        let s: u64 = a.parse().ok()?;
        let e = if b.is_empty() { last } else { b.parse().ok()? };
        (s, e.min(last))
    };
    if start > end {
        return None;
    }
    Some((start, end))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::{HashMap, HashSet};
    use std::sync::{Mutex, RwLock};

    fn state(dir: &std::path::Path) -> Arc<AppState> {
        Arc::new(AppState {
            cfg: crate::config::Config {
                addr: String::new(),
                data_dir: dir.to_path_buf(),
                web_dir: None,
                filmcraft_dir: None,
                scriptcraft_dir: None,
                deckcraft_dir: None,
                max_upload: u64::MAX,
                secure_cookies: false,
                enforce_https: None,
                cors_origins: vec![],
                filmcraft_cli: String::new(),
                ffmpeg: String::new(),
                db_url: None,
                session_ttl: 86400,
                audit_days: 0,
                lock_ttl: 45,
                worker: None,
                media_kind: "local".into(),
                media_path: None,
                s3_endpoint: String::new(),
                s3_region: String::new(),
                s3_bucket: String::new(),
                s3_access: String::new(),
                s3_secret: String::new(),
                s3_prefix: String::new(),
                trusted_proxies: vec![],
                media_nodes: vec![],
                media_mode: "spread".into(),
                youtube_client_id: String::new(),
                youtube_client_secret: String::new(),
                youtube_redirect_uri: String::new(),
                youtube_token_key: String::new(),
                youtube_api_base: String::new(),
                youtube_oauth_base: String::new(),
                youtube_upload_base: String::new(),
                dev: None,
            },
            db: futures::executor::block_on(crate::store::sqlite::connect(":memory:")).unwrap(),
            blobs: Arc::new(crate::blobs::LocalBlobs::new(dir.join("blobs"))),
            logins: Mutex::new(HashMap::new()),
            link_hits: Mutex::new(HashMap::new()),
            cancels: Mutex::new(HashSet::new()),
            inspect_cache: Mutex::new(HashMap::new()),
            chunk_uploads: Mutex::new(HashMap::new()),
            handoffs: Mutex::new(HashMap::new()),
            update_check: Mutex::new(None),
            downloads: Mutex::new(None),
            proxy_jobs: Mutex::new(HashSet::new()),
            provider_states: Mutex::new(HashMap::new()),
            quota_reserved: Mutex::new(HashMap::new()),
            upload_inflight: Mutex::new(HashMap::new()),
            thumb_jobs: Mutex::new(HashSet::new()),
            thumb_permits: Arc::new(tokio::sync::Semaphore::new(2)),
            write_hits: Mutex::new(HashMap::new()),
            trusted: RwLock::new(vec![]),
            enforce_https: std::sync::atomic::AtomicBool::new(false),
        })
    }

    fn user(role: Role) -> User {
        User {
            id: model::new_id(),
            username: model::new_id(),
            display_name: "u".into(),
            role,
            role_name: role.as_str().into(),
            student_id: String::new(),
            note: String::new(),
            disabled: false,
            avatar: String::new(),
            quota_bytes: 0,
            created_by: String::new(),
            class_id: String::new(),
            lineage: "/".into(),
            created_at: AppState::now(),
            last_login: 0,
        }
    }

    fn project(owner: &User) -> Project {
        Project {
            id: model::new_id(),
            owner_id: owner.id.clone(),
            name: "p".into(),
            display_name: "p".into(),
            dir: format!("d/{}", model::new_id()),
            folder_id: String::new(),
            created_at: AppState::now(),
            last_activity: AppState::now(),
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
        }
    }

    fn session(u: &User) -> Session {
        Session {
            user: u.clone(),
            csrf: "c".into(),
            token_hash: "t".into(),
        }
    }

    fn render_node(name: &str) -> model::RenderNode {
        model::RenderNode {
            id: model::new_id(),
            name: name.into(),
            disabled: false,
            disabled_at: 0,
            created_at: AppState::now(),
            last_seen: 0,
            internal: false,
            formats: vec![],
            formats_error: String::new(),
            formats_at: 0,
        }
    }

    fn done_render(project: &Project, user: &User, output: &str, status: &str) -> RenderJob {
        RenderJob {
            id: model::new_id(),
            project_id: project.id.clone(),
            user_id: user.id.clone(),
            status: status.into(),
            status_text: String::new(),
            mode: "server".into(),
            spec: "{}".into(),
            output_name: output.into(),
            output_path: String::new(),
            output_id: String::new(),
            progress: 1.0,
            error: String::new(),
            worker: "local-0".into(),
            attempts: 1,
            created_at: AppState::now(),
            finished_at: AppState::now(),
        }
    }

    async fn put_export(s: &Arc<AppState>, project: &Project, path: &str, bytes: &[u8]) {
        let hash = hex::encode(Sha256::digest(bytes));
        let key = crate::cas::object_key(&hash);
        let disk = s.cfg.data_dir.join("blobs").join(&key);
        std::fs::create_dir_all(disk.parent().unwrap()).unwrap();
        std::fs::write(disk, bytes).unwrap();
        s.db.file_ref_put(&project.id, path, &hash, bytes.len() as u64, 1, "r1", false)
            .await
            .unwrap();
    }

    fn configure_youtube(s: &mut Arc<AppState>) {
        let state = Arc::get_mut(s).unwrap();
        state.cfg.youtube_client_id = "client".into();
        state.cfg.youtube_client_secret = "secret".into();
        state.cfg.youtube_token_key = "test-key".into();
    }

    fn patch_body(template: Option<bool>) -> Json<UpdateProjectReq> {
        Json(UpdateProjectReq {
            display_name: None,
            folder_id: None,
            pinned: None,
            template,
        })
    }

    #[tokio::test]
    async fn template_flag_is_staff_only() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);

        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let r = update_project(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            patch_body(Some(true)),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        assert!(!s.db.project_by_id(&p.id).await.unwrap().template);

        let teacher = user(Role::Teacher);
        let p = project(&teacher);
        s.db.create_project(&p).await.unwrap();
        let r = update_project(
            State(s.clone()),
            session(&teacher),
            Path(p.id.clone()),
            patch_body(Some(true)),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s.db.project_by_id(&p.id).await.unwrap().template);
    }

    #[tokio::test]
    async fn students_can_still_patch_other_fields() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);

        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let r = update_project(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(UpdateProjectReq {
                display_name: Some("new name".into()),
                folder_id: None,
                pinned: Some(true),
                template: None,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let p = s.db.project_by_id(&p.id).await.unwrap();
        assert_eq!(p.display_name, "new name");
        assert!(p.pinned);
    }

    fn upload_req(path: &str, body: &'static [u8]) -> (Query<FileQuery>, HeaderMap, Body) {
        let mut headers = HeaderMap::new();
        headers.insert(
            header::CONTENT_LENGTH,
            HeaderValue::from_str(&body.len().to_string()).unwrap(),
        );
        (
            Query(FileQuery {
                path: path.into(),
                dl: false,
                done: false,
                client_id: String::new(),
                base: String::new(),
                start: None,
                end: None,
            }),
            headers,
            Body::from(body),
        )
    }

    #[tokio::test]
    async fn clear_avatar_removes_key_and_blob() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);

        let key = "avatars/u/x.png".to_string();
        let mut u = user(Role::Student);
        u.avatar = key.clone();
        s.db.create_user(&u, "h").await.unwrap();
        s.blobs.put(&key, 4, &mut &b"test"[..]).await.unwrap();

        let r = delete_avatar(State(s.clone()), session(&u)).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s.db.user_by_id(&u.id).await.unwrap().avatar.is_empty());
        assert!(s.blobs.head(&key).await.is_err());

        let blank = user(Role::Student);
        let r = delete_avatar(State(s.clone()), session(&blank)).await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND);
    }

    #[tokio::test]
    async fn upload_rejects_bad_types_and_fakes() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);

        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();

        let (q, h, b) = upload_req("Raw/run.exe", b"MZ\x90\x00exe");
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::UNSUPPORTED_MEDIA_TYPE);
        assert!(s
            .blobs
            .head(&format!("{}/Raw/run.exe", p.dir))
            .await
            .is_err());

        // An allowed extension whose bytes do not match is refused too.
        let (q, h, b) = upload_req("Raw/fake.mp4", b"MZ\x90\x00exe");
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::UNSUPPORTED_MEDIA_TYPE);
        assert!(s
            .blobs
            .head(&format!("{}/Raw/fake.mp4", p.dir))
            .await
            .is_err());

        let (q, h, b) = upload_req("Raw/clip.mp4", b"\x00\x00\x00\x18ftypisomrest");
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let (q, h, b) = upload_req("Images/renamed.png", b"\xff\xd8\xff\xe0jpegrest");
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s
            .db
            .file_ref(&p.id, "Images/renamed.png")
            .await
            .unwrap()
            .is_some());
        let (q, h, b) = upload_req(
            "Raw/phone.MOV",
            b"\x00\x00\x00\x08wide\x00\x00\x00\x14ftypqt  ",
        );
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let f =
            s.db.file_ref(&p.id, "Raw/phone.MOV")
                .await
                .unwrap()
                .unwrap();
        assert_eq!(f.size, 20);
        assert_eq!(
            s.blobs
                .head(&crate::cas::object_key(&f.hash))
                .await
                .unwrap(),
            20
        );
        let (q, h, b) = upload_req("Raw/bad.mov", b"this is not a movie");
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::UNSUPPORTED_MEDIA_TYPE);
        assert!(s
            .blobs
            .head(&format!("{}/Raw/bad.mov", p.dir))
            .await
            .is_err());
        let clip = s.db.file_ref(&p.id, "Raw/clip.mp4").await.unwrap().unwrap();
        assert_eq!(clip.size, 16);
        assert_eq!(
            s.blobs
                .head(&crate::cas::object_key(&clip.hash))
                .await
                .unwrap(),
            16
        );

        // The managed doc paths the host editors write to work end to end.
        let (q, h, b) = upload_req("Script/script.fountain", b"Title: T\n\nINT. ROOM");
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    #[test]
    fn write_lock_domains() {
        assert_eq!(write_lock_kind("Script/script.fountain"), "script");
        assert_eq!(write_lock_kind("Script/notes/t.txt"), "script");
        assert_eq!(write_lock_kind("Boards/boards.deckcraft"), "deck");
        assert_eq!(write_lock_kind("project.fcproj"), "edit");
        assert_eq!(write_lock_kind("Raw/a.mp4"), "edit");
        assert_eq!(write_lock_kind("Exports/cut.mp4"), "edit");
    }

    #[tokio::test]
    async fn manifest_lists_everything_with_revs() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);

        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();

        let put = |key: &str, body: &'static [u8]| {
            let s = s.clone();
            let pdir = p.dir.clone();
            let key = key.to_string();
            async move {
                let mut c = std::io::Cursor::new(body);
                s.blobs
                    .put(&format!("{pdir}/{key}"), body.len() as u64, &mut c)
                    .await
                    .unwrap();
            }
        };
        put("project.fcproj", b"{\"format\":\"filmcraft.project\"}").await;
        put("Raw/clip.mp4", b"\x00\x00\x00\x18ftypisomrest").await;
        put("Script/script.fountain", b"Title: T\n\nINT. ROOM").await;

        let r = project_manifest(State(s.clone()), session(&student), Path(p.id.clone())).await;
        assert_eq!(r.status(), StatusCode::OK);
        let body = axum::body::to_bytes(r.into_body(), usize::MAX)
            .await
            .unwrap();
        let list: Vec<Value> = serde_json::from_slice(&body).unwrap();
        let paths: Vec<&str> = list.iter().filter_map(|e| e["path"].as_str()).collect();
        assert_eq!(
            paths,
            vec![
                "Raw",
                "Raw/clip.mp4",
                "Script",
                "Script/script.fountain",
                "project.fcproj"
            ]
        );
        assert_eq!(list[0]["type"].as_str(), Some("dir"));
        for e in list.iter().filter(|e| e["type"].as_str() == Some("file")) {
            assert!(!e["rev"].as_str().unwrap_or_default().is_empty());
        }
    }

    #[tokio::test]
    async fn render_lock_blocks_filmcraft_edit_lock() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        s.db.lock_acquire(
            &p.id,
            "render",
            "job-1",
            &student.username,
            AppState::now() + 60,
            AppState::now(),
            false,
        )
        .await
        .unwrap();
        let r = lock_acquire(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(LockReq {
                kind: "edit".into(),
                client_id: "editor-1".into(),
                force: true,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::CONFLICT);
    }

    #[tokio::test]
    async fn base_precondition_guards_writes() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);

        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();

        // A write claiming a base on a file that does not exist is stale.
        let (mut q, h, b) = upload_req("Raw/clip.mp4", b"\x00\x00\x00\x18ftypisomrest");
        q.base = "deadbeef-10".into();
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h.clone(),
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::CONFLICT);

        // `base=none` allows the create.
        let (mut q, h, b) = upload_req("Raw/clip.mp4", b"\x00\x00\x00\x18ftypisomrest");
        q.base = "none".into();
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);

        let rev = blob_rev(&s, &p, "Raw/clip.mp4").await.unwrap().unwrap();

        // Rewriting with the right base works; with a stale one it is refused.
        let (mut q, h, b) = upload_req("Raw/clip.mp4", b"\x00\x00\x00\x18ftypisomv2");
        q.base = "wrong".into();
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::CONFLICT);

        let (mut q, h, b) = upload_req("Raw/clip.mp4", b"\x00\x00\x00\x18ftypisomv2");
        q.base = rev;
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn lock_holder_blocks_other_writers() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);

        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        s.db.lock_acquire(
            &p.id,
            "script",
            "web-tab-1",
            &student.username,
            AppState::now() + 60,
            AppState::now(),
            false,
        )
        .await
        .unwrap();

        // Another client writing into Script/ is refused; the holder is not.
        let (mut q, h, b) = upload_req("Script/script.fountain", b"Title: T\n\nINT. ROOM");
        q.client_id = "native-run-9".into();
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h.clone(),
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::CONFLICT);

        let (q, h, b) = upload_req("Script/script.fountain", b"Title: T\n\nINT. ROOM");
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::CONFLICT);

        let (mut q, h, b) = upload_req("Script/script.fountain", b"Title: T\n\nINT. ROOM");
        q.client_id = "web-tab-1".into();
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);

        // A different lock kind does not guard Raw/ writes.
        let (mut q, h, b) = upload_req("Raw/clip.mp4", b"\x00\x00\x00\x18ftypisomrest");
        q.client_id = "native-run-9".into();
        let r = upload_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    #[test]
    fn file_extensions_compare_case_insensitively() {
        assert_eq!(key_ext("dir/KDR_9751.MOV"), Some("mov".to_string()));
        assert_eq!(key_ext("a/b/clip.mp4"), Some("mp4".to_string()));
        assert_eq!(key_ext("dir/noext"), None);
        assert_eq!(key_ext("archive.tar.gz"), Some("gz".to_string()));
    }

    #[test]
    fn semver_parses_tags() {
        assert_eq!(parse_semver("v1.2.3"), Some((1, 2, 3)));
        assert_eq!(parse_semver("1.5"), Some((1, 5, 0)));
        assert_eq!(parse_semver("V2.0.1-rc1"), Some((2, 0, 1)));
        assert_eq!(parse_semver("nightly"), None);
        assert_eq!(parse_semver("1"), None);
        assert_eq!(parse_semver("1.2.3.4"), None);
        assert_eq!(parse_semver("1.x.3"), None);
    }

    #[test]
    fn downloads_payload_marks_desktop_builds_pending() {
        let pending = downloads_payload(
            "1.2.3",
            &json!({
                "tag_name": "v1.2.3",
                "assets": {"links": [
                    {"name": "wfm-1.2.3-android.apk", "direct_asset_url": "https://x/apk"}
                ]},
            }),
        );
        assert_eq!(pending["desktopBuildsPending"], true);
        assert_eq!(pending["assets"].as_array().unwrap().len(), 1);

        let ready = downloads_payload(
            "1.2.3",
            &json!({
                "tag_name": "v1.2.3",
                "assets": {"links": [
                    {"name": "wfm-desktop-1.2.3-linux-x86_64.tar.gz", "url": "/linux"}
                ]},
            }),
        );
        assert_eq!(ready["desktopBuildsPending"], false);
        assert_eq!(ready["assets"][0]["url"], "/linux");
    }

    #[test]
    fn pending_downloads_payload_uses_the_server_version() {
        let payload = pending_downloads_payload();
        assert_eq!(payload["tag"], format!("v{}", env!("CARGO_PKG_VERSION")));
        assert_eq!(payload["assets"].as_array().unwrap().len(), 0);
        assert_eq!(payload["desktopBuildsPending"], true);
    }

    #[tokio::test]
    async fn missing_downloads_release_is_pending_without_hiding_upstream_errors() {
        async fn missing() -> StatusCode {
            StatusCode::NOT_FOUND
        }
        async fn broken() -> StatusCode {
            StatusCode::BAD_GATEWAY
        }
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let app = Router::new()
            .route("/missing", get(missing))
            .route("/broken", get(broken));
        tokio::spawn(async move {
            axum::serve(listener, app).await.unwrap();
        });

        let payload = fetch_downloads_from(&format!("http://{addr}/missing"))
            .await
            .unwrap();
        assert_eq!(payload["desktopBuildsPending"], true);
        assert!(fetch_downloads_from(&format!("http://{addr}/broken"))
            .await
            .is_err());
    }

    #[test]
    fn handoff_destinations() {
        assert_eq!(
            handoff_to("/filmcraft/wfm.html?project=p1").as_deref(),
            Some("/filmcraft/wfm.html?project=p1")
        );
        assert_eq!(handoff_to("/").as_deref(), Some("/"));
        assert_eq!(handoff_to("https://evil.example"), None);
        assert_eq!(handoff_to("//evil.example"), None);
        assert_eq!(handoff_to(""), None);
        assert_eq!(handoff_to(&"/".repeat(2001)), None);
    }

    #[test]
    fn reserved_names() {
        assert!(reserved_worker_name("device"));
        assert!(reserved_worker_name("DEVICE"));
        assert!(reserved_worker_name("local-0"));
        assert!(reserved_worker_name("Local-9"));
        assert!(!reserved_worker_name("render-node-1"));
        assert!(!reserved_worker_name("localnode"));
        assert!(!reserved_worker_name("device-2"));
    }

    #[tokio::test]
    async fn internal_node_capacity_and_delete_protection() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);

        assert!(!server_render_capacity(&s).await);
        s.db.node_set_disabled(model::INTERNAL_NODE_ID, false)
            .await
            .unwrap();
        assert!(server_render_capacity(&s).await);

        let admin = user(Role::Admin);
        let r = delete_node(
            State(s.clone()),
            session(&admin),
            Path(model::INTERNAL_NODE_ID.to_string()),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        assert!(
            s.db.node_by_id(model::INTERNAL_NODE_ID)
                .await
                .unwrap()
                .internal
        );
    }

    #[tokio::test]
    async fn isrendering_is_unauthenticated_and_reports_running_renders() {
        use tower::ServiceExt;

        async fn check(s: Arc<AppState>) -> bool {
            let req = axum::http::Request::builder()
                .method("GET")
                .uri("/api/isrendering")
                .body(Body::empty())
                .unwrap();
            let r = router(s).oneshot(req).await.unwrap();
            assert_eq!(r.status(), StatusCode::OK);
            body_json(r).await.as_bool().unwrap()
        }

        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();

        assert!(!check(s.clone()).await);
        let job = done_render(&p, &student, "export", "queued");
        s.db.job_create(&job).await.unwrap();
        assert!(!check(s.clone()).await);
        assert!(s
            .db
            .job_claim(&job.id, "node", AppState::now() + 90)
            .await
            .unwrap());
        assert!(check(s.clone()).await);
        s.db.job_finish(&job.id, "node", "done", "", AppState::now(), "", "")
            .await
            .unwrap();
        assert!(!check(s.clone()).await);
    }

    #[tokio::test]
    async fn render_requires_a_sequence() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let r = create_render(
            State(s),
            session(&student),
            Path(p.id),
            Json(RenderReq {
                mode: "client".into(),
                sequence: 0,
                output: "export".into(),
                params: json!({}),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
    }

    #[tokio::test]
    async fn render_finish_records_the_exact_output_revision() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_export(&s, &p, "Exports/final.mp4", b"video").await;
        let mut job = done_render(&p, &student, "final", "running");
        job.mode = "client".into();
        job.worker = "client".into();
        s.db.job_create(&job).await.unwrap();

        let r = render_finish(
            State(s.clone()),
            session(&student),
            Path(job.id.clone()),
            Json(json!({"error": ""})),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let stored = s.db.job_by_id(&job.id).await.unwrap();
        assert_eq!(stored.output_path, "Exports/final.mp4");
        assert_eq!(stored.output_id, "r1");
        assert!(render::output_for_job(&s, &p, &stored)
            .await
            .unwrap()
            .is_some());

        let hash = hex::encode(Sha256::digest(b"replacement"));
        s.db.file_ref_put(&p.id, "Exports/final.mp4", &hash, 11, 2, "r2", false)
            .await
            .unwrap();
        assert!(render::output_for_job(&s, &p, &stored)
            .await
            .unwrap()
            .is_none());
    }

    #[tokio::test]
    async fn untracked_duplicate_outputs_only_resolve_for_the_newest_render() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_export(&s, &p, "Exports/final.mp4", b"video").await;
        let mut older = done_render(&p, &student, "final", "done");
        older.created_at = 10;
        let mut newer = done_render(&p, &student, "final", "done");
        newer.created_at = 20;
        s.db.job_create(&older).await.unwrap();
        s.db.job_create(&newer).await.unwrap();

        assert!(render::output_for_job(&s, &p, &older)
            .await
            .unwrap()
            .is_none());
        assert!(render::output_for_job(&s, &p, &newer)
            .await
            .unwrap()
            .is_some());
    }

    #[tokio::test]
    async fn my_renders_are_scoped_and_include_project_names() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let other = user(Role::Student);
        let own_project = project(&student);
        let other_project = project(&other);
        s.db.create_project(&own_project).await.unwrap();
        s.db.create_project(&other_project).await.unwrap();
        for (owner, project) in [(&student, &own_project), (&other, &other_project)] {
            s.db.job_create(&RenderJob {
                id: model::new_id(),
                project_id: project.id.clone(),
                user_id: owner.id.clone(),
                status: "done".into(),
                status_text: String::new(),
                mode: "client".into(),
                spec: "{}".into(),
                output_name: "export".into(),
                output_path: String::new(),
                output_id: String::new(),
                progress: 1.0,
                error: String::new(),
                worker: "client".into(),
                attempts: 0,
                created_at: AppState::now(),
                finished_at: AppState::now(),
            })
            .await
            .unwrap();
        }
        let r = list_my_renders(
            State(s),
            session(&student),
            Query(ListRendersQuery {
                offset: 0,
                limit: None,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(r).await;
        let jobs = v.as_array().unwrap();
        assert_eq!(jobs.len(), 1);
        assert_eq!(jobs[0]["projectId"], json!(own_project.id));
        assert_eq!(jobs[0]["userId"], json!(student.id));
        assert_eq!(jobs[0]["projectName"], json!("p"));
    }

    #[tokio::test]
    async fn youtube_connection_oauth_state_and_disconnect_are_scoped() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut s = state(&dir);
        configure_youtube(&mut s);
        let student = user(Role::Student);
        s.db.create_user(&student, "h").await.unwrap();

        let missing = provider_refresh(
            State(s.clone()),
            session(&student),
            Path("tiktok".into()),
        )
        .await;
        assert_eq!(missing.status(), StatusCode::NOT_FOUND);
        let refreshed = provider_refresh(
            State(s.clone()),
            session(&student),
            Path(crate::youtube::KIND.into()),
        )
        .await;
        assert_eq!(refreshed.status(), StatusCode::OK);
        let r = youtube_connection(State(s.clone()), session(&student)).await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(r).await;
        assert_eq!(v["configured"], true);
        assert_eq!(v["connected"], false);

        let conn = model::ProviderAccount {
            user_id: student.id.clone(),
            id: "account-1".into(),
            provider: crate::youtube::KIND.into(),
            access_token_enc: "encrypted-access".into(),
            refresh_token_enc: "encrypted-refresh".into(),
            expires_at: 1,
            scope: "scope".into(),
            external_id: "cid".into(),
            external_title: "Channel".into(),
            avatar_url: String::new(),
            connected_at: 1,
            updated_at: 1,
        };
        s.db.provider_account_put(&conn).await.unwrap();
        let r = youtube_connection(State(s.clone()), session(&student)).await;
        let v = body_json(r).await;
        assert_eq!(v["connected"], true);
        assert_eq!(v["channelTitle"], "Channel");
        assert_eq!(v["accounts"][0]["avatarUrl"], "");
        assert!(!v.to_string().contains("encrypted-access"));
        assert!(!v.to_string().contains("encrypted-refresh"));

        let r = youtube_disconnect(State(s.clone()), session(&student)).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s
            .db
            .provider_accounts_for(&student.id, crate::youtube::KIND)
            .await
            .unwrap()
            .is_empty());
        let audit =
            s.db.audit_list(
                "account",
                None,
                &AuditFilter {
                    action: "youtube_disconnected".into(),
                    limit: 10,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(audit.len(), 1);

        let r = youtube_connect(State(s.clone()), session(&student), HeaderMap::new()).await;
        assert_eq!(r.status(), StatusCode::TEMPORARY_REDIRECT);
        let location = r.headers()[header::LOCATION].to_str().unwrap().to_string();
        assert!(location.starts_with("https://accounts.google.com/o/oauth2/v2/auth?"));
        assert!(location.contains("access_type=offline"));
        assert!(location.contains("prompt=consent"));
        let oauth_state = location
            .split("state=")
            .nth(1)
            .unwrap()
            .split('&')
            .next()
            .unwrap()
            .to_string();

        let bad = youtube_callback(
            State(s.clone()),
            session(&student),
            HeaderMap::new(),
            Query(YouTubeCallbackQuery {
                code: "code".into(),
                state: "wrong".into(),
                error: String::new(),
            }),
        )
        .await;
        assert_eq!(bad.status(), StatusCode::BAD_REQUEST);

        let other = user(Role::Student);
        let wrong_user = youtube_callback(
            State(s.clone()),
            session(&other),
            HeaderMap::new(),
            Query(YouTubeCallbackQuery {
                code: "code".into(),
                state: oauth_state.clone(),
                error: String::new(),
            }),
        )
        .await;
        assert_eq!(wrong_user.status(), StatusCode::BAD_REQUEST);

        let r = youtube_connect(State(s.clone()), session(&student), HeaderMap::new()).await;
        let location = r.headers()[header::LOCATION].to_str().unwrap().to_string();
        let oauth_state = location
            .split("state=")
            .nth(1)
            .unwrap()
            .split('&')
            .next()
            .unwrap()
            .to_string();
        let r = youtube_callback(
            State(s.clone()),
            session(&student),
            HeaderMap::new(),
            Query(YouTubeCallbackQuery {
                code: "code".into(),
                state: oauth_state,
                error: String::new(),
            }),
        )
        .await;
        assert!(r.status().is_redirection());
        let audit =
            s.db.audit_list(
                "account",
                None,
                &AuditFilter {
                    action: "youtube_connect_failed".into(),
                    limit: 10,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(audit.len(), 1);
    }

    #[tokio::test]
    async fn youtube_upload_creation_enforces_ownership_metadata_and_files() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut s = state(&dir);
        configure_youtube(&mut s);
        let student = user(Role::Student);
        let other = user(Role::Student);
        s.db.create_user(&student, "h").await.unwrap();
        s.db.create_user(&other, "h").await.unwrap();
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_export(&s, &p, "Exports/final.mp4", b"video").await;
        let render = done_render(&p, &student, "final", "done");
        s.db.job_create(&render).await.unwrap();

        let bad = create_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(render.id.clone()),
            Json(YouTubeUploadReq {
                title: "x".repeat(101),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(bad.status(), StatusCode::BAD_REQUEST);
        let bad = create_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(render.id.clone()),
            Json(YouTubeUploadReq {
                title: "final".into(),
                description: String::new(),
                privacy: "school".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(bad.status(), StatusCode::BAD_REQUEST);

        let forbidden = create_youtube_upload(
            State(s.clone()),
            session(&other),
            Path(render.id.clone()),
            Json(YouTubeUploadReq {
                title: "final".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(forbidden.status(), StatusCode::FORBIDDEN);

        let created = create_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(render.id.clone()),
            Json(YouTubeUploadReq {
                title: String::new(),
                description: "description".into(),
                privacy: "unlisted".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(created.status(), StatusCode::OK);
        let v = body_json(created).await;
        assert_eq!(v["title"], "final");
        assert_eq!(v["privacy"], "unlisted");
        assert_eq!(v["status"], "queued");
        assert!(v.get("uploadUrlEnc").is_none());
        assert!(!v.to_string().contains("upload_url_enc"));
        let uploads =
            s.db.youtube_uploads_by_user(&student.id, 0, 10)
                .await
                .unwrap();
        assert_eq!(uploads.len(), 1);
        assert_eq!(uploads[0].source_path, "Exports/final.mp4");

        let mut older = done_render(&p, &student, "final", "done");
        older.created_at = 10;
        let mut newer = done_render(&p, &student, "final", "done");
        newer.created_at = 20;
        s.db.job_create(&older).await.unwrap();
        s.db.job_create(&newer).await.unwrap();
        let overwritten = create_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(older.id.clone()),
            Json(YouTubeUploadReq {
                title: "old".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(overwritten.status(), StatusCode::NOT_FOUND);

        let duplicate = create_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(render.id.clone()),
            Json(YouTubeUploadReq {
                title: "again".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(duplicate.status(), StatusCode::CONFLICT);

        let audit =
            s.db.audit_list(
                "project",
                None,
                &AuditFilter {
                    action: "youtube_upload_created".into(),
                    limit: 10,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(audit.len(), 1);
        let listed = list_youtube_uploads(
            State(s.clone()),
            session(&student),
            Query(ListRendersQuery {
                offset: 0,
                limit: None,
            }),
        )
        .await;
        assert_eq!(listed.status(), StatusCode::OK);
        let rows = body_json(listed).await;
        assert_eq!(rows.as_array().unwrap().len(), 1);
        assert!(!rows.to_string().contains("upload_url_enc"));

        let p2 = project(&student);
        s.db.create_project(&p2).await.unwrap();
        put_export(&s, &p2, "Exports/final.srt", b"subtitle").await;
        let unsupported = done_render(&p2, &student, "final", "done");
        s.db.job_create(&unsupported).await.unwrap();
        let r = create_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(unsupported.id.clone()),
            Json(YouTubeUploadReq {
                title: "final".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::UNSUPPORTED_MEDIA_TYPE);

        let p3 = project(&student);
        s.db.create_project(&p3).await.unwrap();
        let missing = done_render(&p3, &student, "missing", "done");
        s.db.job_create(&missing).await.unwrap();
        let r = create_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(missing.id.clone()),
            Json(YouTubeUploadReq {
                title: "missing".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND);

        let p4 = project(&student);
        s.db.create_project(&p4).await.unwrap();
        put_export(&s, &p4, "Exports/running.mp4", b"video").await;
        let running = done_render(&p4, &student, "running", "running");
        s.db.job_create(&running).await.unwrap();
        let r = create_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(running.id.clone()),
            Json(YouTubeUploadReq {
                title: "running".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::CONFLICT);
    }

    async fn mock_youtube_video_get() -> Json<Value> {
        Json(json!({
            "items": [{
                "id": "video-1",
                "snippet": {"categoryId": "22", "tags": ["school"]},
                "status": {"license": "youtube", "embeddable": true}
            }]
        }))
    }

    #[derive(Default)]
    struct YouTubeUpdateMock {
        updates: Mutex<Vec<Value>>,
        thumbnails: Mutex<Vec<(String, String, Vec<u8>)>>,
    }

    async fn mock_youtube_video_put(
        State(mock): State<Arc<YouTubeUpdateMock>>,
        Json(value): Json<Value>,
    ) -> Json<Value> {
        mock.updates.lock().unwrap().push(value.clone());
        Json(value)
    }

    async fn mock_youtube_thumbnail_set(
        State(mock): State<Arc<YouTubeUpdateMock>>,
        Query(q): Query<HashMap<String, String>>,
        headers: HeaderMap,
        body: Bytes,
    ) -> Json<Value> {
        let mime = headers
            .get(header::CONTENT_TYPE)
            .and_then(|v| v.to_str().ok())
            .unwrap_or("")
            .to_string();
        assert_eq!(q.get("uploadType").map(String::as_str), Some("media"));
        mock.thumbnails.lock().unwrap().push((
            q.get("videoId").cloned().unwrap_or_default(),
            mime,
            body.to_vec(),
        ));
        Json(json!({"items": []}))
    }

    async fn youtube_update_mock() -> (String, Arc<YouTubeUpdateMock>) {
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let mock = Arc::new(YouTubeUpdateMock::default());
        let app = Router::new()
            .route(
                "/videos",
                get(mock_youtube_video_get).put(mock_youtube_video_put),
            )
            .route("/thumbnails/set", post(mock_youtube_thumbnail_set))
            .with_state(mock.clone());
        tokio::spawn(async move {
            axum::serve(listener, app).await.unwrap();
        });
        (format!("http://{addr}"), mock)
    }

    async fn mock_content_channels(Query(q): Query<HashMap<String, String>>) -> Json<Value> {
        assert_eq!(q.get("part").map(String::as_str), Some("contentDetails"));
        Json(json!({
            "items": [{"contentDetails": {"relatedPlaylists": {"uploads": "uploads-1"}}}]
        }))
    }

    async fn mock_content_playlist(Query(q): Query<HashMap<String, String>>) -> Json<Value> {
        assert_eq!(q.get("playlistId").map(String::as_str), Some("uploads-1"));
        if q.contains_key("pageToken") {
            return Json(json!({
                "items": [{"contentDetails": {"videoId": "video-2"}}]
            }));
        }
        Json(json!({
            "items": [{"contentDetails": {"videoId": "video-1"}}],
            "nextPageToken": "next"
        }))
    }

    async fn mock_content_videos(Query(q): Query<HashMap<String, String>>) -> Json<Value> {
        assert_eq!(q.get("id").map(String::as_str), Some("video-1,video-2"));
        Json(json!({
            "items": [
                {
                    "id": "video-1",
                    "snippet": {
                        "title": "External one",
                        "description": "Made elsewhere",
                        "publishedAt": "2024-01-02T03:04:05Z"
                    },
                    "status": {"privacyStatus": "unlisted"}
                },
                {
                    "id": "video-2",
                    "snippet": {
                        "title": "External two",
                        "description": "",
                        "publishedAt": "bad-date"
                    },
                    "status": {"privacyStatus": "public"}
                }
            ]
        }))
    }

    async fn youtube_content_mock() -> String {
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let app = Router::new()
            .route("/channels", get(mock_content_channels))
            .route("/playlistItems", get(mock_content_playlist))
            .route("/videos", get(mock_content_videos));
        tokio::spawn(async move {
            axum::serve(listener, app).await.unwrap();
        });
        format!("http://{addr}")
    }

    fn published_youtube_upload(user: &User, project: &Project) -> model::YouTubeUpload {
        model::YouTubeUpload {
            id: model::new_id(),
            user_id: user.id.clone(),
            project_id: project.id.clone(),
            render_id: String::new(),
            account_id: String::new(),
            parent_id: String::new(),
            source_path: "Exports/final.mp4".into(),
            title: "Final".into(),
            description: "Description".into(),
            privacy: "private".into(),
            show_on_wfm: false,
            status: "published".into(),
            progress: 1.0,
            error: String::new(),
            upload_url_enc: String::new(),
            video_id: "video-1".into(),
            thumbnail_mime: String::new(),
            thumbnail_size: 0,
            thumbnail_hash: String::new(),
            attempts: 1,
            created_at: 1,
            updated_at: 1,
            finished_at: 2,
        }
    }

    #[tokio::test]
    async fn content_sync_imports_external_channel_videos_once() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let base = youtube_content_mock().await;
        let mut s = state(&dir);
        configure_youtube(&mut s);
        Arc::get_mut(&mut s).unwrap().cfg.youtube_api_base = base;
        let student = user(Role::Student);
        s.db.create_user(&student, "h").await.unwrap();
        s.db.provider_account_put(&model::ProviderAccount {
            id: "account-1".into(),
            user_id: student.id.clone(),
            provider: crate::youtube::KIND.into(),
            access_token_enc: crate::youtube::encrypt_secret(&s.cfg, "access").unwrap(),
            refresh_token_enc: crate::youtube::encrypt_secret(&s.cfg, "refresh").unwrap(),
            expires_at: AppState::now() + 3600,
            scope: crate::youtube::SCOPE.into(),
            external_id: "channel-1".into(),
            external_title: "Channel One".into(),
            avatar_url: "https://example.test/avatar.jpg".into(),
            connected_at: 1,
            updated_at: 1,
        })
        .await
        .unwrap();

        let r = sync_content_items(State(s.clone()), session(&student)).await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(r).await;
        assert_eq!(v["synced"], 2);
        assert_eq!(v["accounts"][0]["externalTitle"], "Channel One");
        assert_eq!(v["providers"][0]["configured"], true);
        assert_eq!(v["items"].as_array().unwrap().len(), 2);
        let first = v["items"]
            .as_array()
            .unwrap()
            .iter()
            .find(|item| item["videoId"] == "video-1")
            .unwrap();
        assert_eq!(first["title"], "External one");
        assert_eq!(first["privacy"], "unlisted");
        assert_eq!(first["external"], true);
        assert_eq!(first["provider"], "youtube");
        assert_eq!(first["accountTitle"], "Channel One");
        assert_eq!(first["platformUrl"], "https://youtu.be/video-1");
        assert_eq!(first["finishedAt"], 1704164645);
        assert!(!v.to_string().contains("access"));
        assert!(!v.to_string().contains("refresh"));

        let r = sync_content_items(State(s.clone()), session(&student)).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(
            s.db.youtube_uploads_by_user(&student.id, 0, 10)
                .await
                .unwrap()
                .len(),
            2
        );
        let r = list_content(State(s.clone()), session(&student)).await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(r).await;
        assert_eq!(v["items"].as_array().unwrap().len(), 2);

        let other = user(Role::Student);
        let r = list_content(State(s.clone()), session(&other)).await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(r).await;
        assert_eq!(v["items"].as_array().unwrap().len(), 0);
    }

    #[tokio::test]
    async fn youtube_video_update_edits_metadata_and_enforces_ownership() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let (base, youtube_mock) = youtube_update_mock().await;
        let mut s = state(&dir);
        configure_youtube(&mut s);
        Arc::get_mut(&mut s).unwrap().cfg.youtube_api_base = base.clone();
        Arc::get_mut(&mut s).unwrap().cfg.youtube_upload_base = base;
        let student = user(Role::Student);
        let other = user(Role::Student);
        s.db.create_user(&student, "h").await.unwrap();
        s.db.create_user(&other, "h").await.unwrap();
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let conn = model::ProviderAccount {
            user_id: student.id.clone(),
            id: "account-1".into(),
            provider: crate::youtube::KIND.into(),
            access_token_enc: crate::youtube::encrypt_secret(&s.cfg, "access").unwrap(),
            refresh_token_enc: crate::youtube::encrypt_secret(&s.cfg, "refresh").unwrap(),
            expires_at: AppState::now() + 3600,
            scope: crate::youtube::SCOPE.into(),
            external_id: String::new(),
            external_title: String::new(),
            avatar_url: String::new(),
            connected_at: 1,
            updated_at: 1,
        };
        s.db.provider_account_put(&conn).await.unwrap();
        let upload = published_youtube_upload(&student, &p);
        s.db.youtube_upload_create(&upload).await.unwrap();

        let bad = update_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(upload.id.clone()),
            Json(YouTubeUploadReq {
                title: String::new(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(bad.status(), StatusCode::BAD_REQUEST);
        let forbidden = update_youtube_upload(
            State(s.clone()),
            session(&other),
            Path(upload.id.clone()),
            Json(YouTubeUploadReq {
                title: "Other".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(forbidden.status(), StatusCode::FORBIDDEN);

        let mut pending = published_youtube_upload(&student, &p);
        pending.status = "processing".into();
        pending.video_id.clear();
        s.db.youtube_upload_create(&pending).await.unwrap();
        let conflict = update_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(pending.id.clone()),
            Json(YouTubeUploadReq {
                title: "Pending".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(conflict.status(), StatusCode::CONFLICT);
        let pending_thumbnail = update_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(pending.id.clone()),
            Json(YouTubeUploadReq {
                title: "Final".into(),
                description: "Description".into(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: base64::engine::general_purpose::STANDARD
                    .encode([0xff, 0xd8, 0xff, 0xe0]),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(pending_thumbnail.status(), StatusCode::CONFLICT);

        let updated = update_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(upload.id.clone()),
            Json(YouTubeUploadReq {
                title: "  New title  ".into(),
                description: "  New description  ".into(),
                privacy: "unlisted".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(updated.status(), StatusCode::OK);
        let body = body_json(updated).await;
        assert_eq!(body["title"], "New title");
        assert_eq!(body["description"], "New description");
        assert_eq!(body["privacy"], "unlisted");
        let stored = s.db.youtube_upload_by_id(&upload.id).await.unwrap();
        assert_eq!(stored.title, "New title");
        assert_eq!(stored.description, "New description");
        assert_eq!(stored.privacy, "unlisted");
        let sent = youtube_mock.updates.lock().unwrap()[0].clone();
        assert_eq!(sent["id"], "video-1");
        assert_eq!(sent["snippet"]["title"], "New title");
        assert_eq!(sent["snippet"]["categoryId"], "22");
        assert_eq!(sent["snippet"]["tags"], json!(["school"]));
        assert_eq!(sent["status"]["privacyStatus"], "unlisted");
        assert_eq!(sent["status"]["embeddable"], true);

        let sent_before = youtube_mock.updates.lock().unwrap().len();
        let private_share = update_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(upload.id.clone()),
            Json(YouTubeUploadReq {
                title: "New title".into(),
                description: "New description".into(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: Some(true),
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(private_share.status(), StatusCode::BAD_REQUEST);

        let shared = update_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(upload.id.clone()),
            Json(YouTubeUploadReq {
                title: "New title".into(),
                description: "New description".into(),
                privacy: "unlisted".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: Some(true),
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(shared.status(), StatusCode::OK);
        assert!(
            s.db.youtube_upload_by_id(&upload.id)
                .await
                .unwrap()
                .show_on_wfm
        );
        assert_eq!(youtube_mock.updates.lock().unwrap().len(), sent_before);

        let thumb = [0xff, 0xd8, 0xff, 0xe0, 1, 2];
        let thumbnailed = update_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(upload.id.clone()),
            Json(YouTubeUploadReq {
                title: "New title".into(),
                description: "New description".into(),
                privacy: "unlisted".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: base64::engine::general_purpose::STANDARD.encode(thumb),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(thumbnailed.status(), StatusCode::OK);
        let body = body_json(thumbnailed).await;
        assert_eq!(body["thumbnailMime"], "image/jpeg");
        assert_eq!(body["thumbnailSize"], thumb.len() as i64);
        let stored = s.db.youtube_upload_by_id(&upload.id).await.unwrap();
        assert_eq!(stored.thumbnail_mime, "image/jpeg");
        assert_eq!(stored.thumbnail_size, thumb.len() as i64);
        let first_key =
            crate::youtube::thumbnail_key(&upload.id, &hex::encode(Sha256::digest(thumb)));
        assert!(s.blobs.head(&first_key).await.is_ok());
        let sent_thumbnails = youtube_mock.thumbnails.lock().unwrap();
        assert_eq!(sent_thumbnails.len(), 1);
        assert_eq!(sent_thumbnails[0].0, "video-1");
        assert_eq!(sent_thumbnails[0].1, "image/jpeg");
        assert_eq!(sent_thumbnails[0].2, thumb);
        drop(sent_thumbnails);

        let replacement_thumb = [0xff, 0xd8, 0xff, 0xe1, 3, 4];
        let replaced = update_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(upload.id.clone()),
            Json(YouTubeUploadReq {
                title: "New title".into(),
                description: "New description".into(),
                privacy: "unlisted".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: base64::engine::general_purpose::STANDARD.encode(replacement_thumb),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(replaced.status(), StatusCode::OK);
        let replacement_key = crate::youtube::thumbnail_key(
            &upload.id,
            &hex::encode(Sha256::digest(replacement_thumb)),
        );
        assert!(s.blobs.head(&first_key).await.is_err());
        assert_eq!(
            s.blobs.head(&replacement_key).await.unwrap(),
            replacement_thumb.len() as u64
        );
        assert_eq!(youtube_mock.thumbnails.lock().unwrap().len(), 2);

        let videos = list_videos(
            State(s.clone()),
            session(&student),
            Query(ListVideosQuery {
                search: "new title".into(),
                offset: 0,
                limit: Some(10),
            }),
        )
        .await;
        assert_eq!(videos.status(), StatusCode::OK);
        let body = body_json(videos).await;
        assert_eq!(body[0]["id"], upload.id);
        assert_eq!(body[0]["ownerUsername"], student.username);
        assert_eq!(body[0]["projectName"], "p");
        assert_eq!(body[0]["showOnWfm"], true);

        s.db.setting_set("videos_enabled", "false").await.unwrap();
        let disabled = list_videos(
            State(s.clone()),
            session(&student),
            Query(ListVideosQuery {
                search: String::new(),
                offset: 0,
                limit: Some(10),
            }),
        )
        .await;
        assert_eq!(disabled.status(), StatusCode::FORBIDDEN);
        let preserved = update_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(upload.id.clone()),
            Json(YouTubeUploadReq {
                title: "New title".into(),
                description: "New description".into(),
                privacy: "unlisted".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: Some(false),
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(preserved.status(), StatusCode::OK);
        assert!(
            s.db.youtube_upload_by_id(&upload.id)
                .await
                .unwrap()
                .show_on_wfm
        );

        let audit =
            s.db.audit_list(
                "project",
                None,
                &AuditFilter {
                    action: "youtube_video_updated".into(),
                    limit: 10,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(audit.len(), 5);
    }

    #[tokio::test]
    async fn youtube_thumbnail_inputs_are_validated_and_stored() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut s = state(&dir);
        configure_youtube(&mut s);
        let student = user(Role::Student);
        s.db.create_user(&student, "h").await.unwrap();
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_export(&s, &p, "Exports/final.mp4", b"video").await;
        put_export(&s, &p, "Exports/other.mp4", b"video").await;
        let png = b"\x89PNG\r\n\x1a\nthumbnail";
        put_export(&s, &p, "Images/poster.png", png).await;
        put_export(
            &s,
            &p,
            "Images/big.png",
            &vec![0xff; crate::youtube::MAX_THUMBNAIL_SIZE + 1],
        )
        .await;
        let png64 = base64::engine::general_purpose::STANDARD.encode(png);

        for (data, path) in [
            (png64.clone(), "Images/poster.png".into()),
            ("not base64".into(), String::new()),
            (
                base64::engine::general_purpose::STANDARD.encode(b"text"),
                String::new(),
            ),
            (String::new(), "Images/missing.png".into()),
            (String::new(), "../Images/poster.png".into()),
            (String::new(), "Images/big.png".into()),
        ] {
            let rejected = create_youtube_file_upload(
                State(s.clone()),
                session(&student),
                Path(p.id.clone()),
                Json(YouTubeFileUploadReq {
                    path: "Exports/final.mp4".into(),
                    title: "final".into(),
                    description: String::new(),
                    privacy: "private".into(),
                    account_id: String::new(),
                    parent_id: String::new(),
                    show_on_wfm: None,
                    thumbnail_data: data,
                    thumbnail_path: path,
                }),
            )
            .await;
            assert_eq!(rejected.status(), StatusCode::BAD_REQUEST);
        }

        let local = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/final.mp4".into(),
                title: "final".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: png64,
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(local.status(), StatusCode::OK);
        let body = body_json(local).await;
        assert_eq!(body["thumbnailMime"], "image/png");
        assert_eq!(body["thumbnailSize"], png.len() as i64);
        let id = body["id"].as_str().unwrap();
        assert_eq!(
            s.blobs
                .head(&crate::youtube::thumbnail_key(
                    id,
                    &hex::encode(Sha256::digest(png)),
                ))
                .await
                .unwrap(),
            png.len() as u64
        );

        let project_image = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/other.mp4".into(),
                title: "other".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: "Images/poster.png".into(),
            }),
        )
        .await;
        assert_eq!(project_image.status(), StatusCode::OK);
        let body = body_json(project_image).await;
        assert_eq!(body["thumbnailMime"], "image/png");
        assert_eq!(body["thumbnailSize"], png.len() as i64);
    }

    #[tokio::test]
    async fn youtube_upload_creation_selects_a_provider_account() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut s = state(&dir);
        configure_youtube(&mut s);
        let student = user(Role::Student);
        s.db.create_user(&student, "h").await.unwrap();
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_export(&s, &p, "Exports/final.mp4", b"video").await;
        put_export(&s, &p, "Exports/other.mp4", b"video").await;
        let render = done_render(&p, &student, "final", "done");
        s.db.job_create(&render).await.unwrap();
        for id in ["account-one"] {
            s.db.provider_account_put(&model::ProviderAccount {
                id: id.into(),
                user_id: student.id.clone(),
                provider: crate::youtube::KIND.into(),
                access_token_enc: "access".into(),
                refresh_token_enc: "refresh".into(),
                expires_at: 1,
                scope: String::new(),
                external_id: id.into(),
                external_title: id.into(),
                avatar_url: String::new(),
                connected_at: 1,
                updated_at: 1,
            })
            .await
            .unwrap();
        }
        s.db.setting_set("videos_enabled", "false").await.unwrap();
        let created = create_youtube_upload(
            State(s.clone()),
            session(&student),
            Path(render.id.clone()),
            Json(YouTubeUploadReq {
                title: "final".into(),
                description: String::new(),
                privacy: "unlisted".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: Some(true),
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(created.status(), StatusCode::OK);
        let created_body = body_json(created).await;
        assert_eq!(created_body["accountId"], "account-one");
        assert_eq!(created_body["showOnWfm"], false);
        s.db.setting_set("videos_enabled", "true").await.unwrap();

        s.db.provider_account_put(&model::ProviderAccount {
            id: "account-two".into(),
            user_id: student.id.clone(),
            provider: crate::youtube::KIND.into(),
            access_token_enc: "access".into(),
            refresh_token_enc: "refresh".into(),
            expires_at: 1,
            scope: String::new(),
            external_id: "account-two".into(),
            external_title: "account-two".into(),
            avatar_url: String::new(),
            connected_at: 2,
            updated_at: 2,
        })
        .await
        .unwrap();
        for account_id in ["", "missing"] {
            let rejected = create_youtube_file_upload(
                State(s.clone()),
                session(&student),
                Path(p.id.clone()),
                Json(YouTubeFileUploadReq {
                    path: "Exports/other.mp4".into(),
                    title: "other".into(),
                    description: String::new(),
                    privacy: "private".into(),
                    account_id: account_id.into(),
                    parent_id: String::new(),
                    show_on_wfm: None,
                    thumbnail_data: String::new(),
                    thumbnail_path: String::new(),
                }),
            )
            .await;
            assert_eq!(rejected.status(), StatusCode::BAD_REQUEST);
        }
        let selected = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/other.mp4".into(),
                title: "other".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: "account-two".into(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(selected.status(), StatusCode::OK);
        assert_eq!(body_json(selected).await["accountId"], "account-two");
        let other_account = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/other.mp4".into(),
                title: "other account".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: "account-one".into(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(other_account.status(), StatusCode::OK);
        assert_eq!(body_json(other_account).await["accountId"], "account-one");
        let blocked = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/other.mp4".into(),
                title: "again".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: "account-two".into(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(blocked.status(), StatusCode::CONFLICT);
    }

    #[tokio::test]
    async fn youtube_reupload_links_parent_and_copies_the_thumbnail() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut s = state(&dir);
        configure_youtube(&mut s);
        let student = user(Role::Student);
        s.db.create_user(&student, "h").await.unwrap();
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_export(&s, &p, "Exports/final.mp4", b"video").await;
        for id in ["account-one", "account-two"] {
            s.db.provider_account_put(&model::ProviderAccount {
                id: id.into(),
                user_id: student.id.clone(),
                provider: crate::youtube::KIND.into(),
                access_token_enc: "access".into(),
                refresh_token_enc: "refresh".into(),
                expires_at: 1,
                scope: String::new(),
                external_id: id.into(),
                external_title: id.into(),
                avatar_url: String::new(),
                connected_at: 1,
                updated_at: 1,
            })
            .await
            .unwrap();
        }
        let thumb = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
        let original = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/final.mp4".into(),
                title: "original".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: "account-one".into(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: base64::engine::general_purpose::STANDARD.encode(thumb),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(original.status(), StatusCode::OK);
        let original = body_json(original).await;
        let original_id = original["id"].as_str().unwrap().to_string();

        let reupload = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/final.mp4".into(),
                title: "reupload".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: "account-two".into(),
                parent_id: original_id.clone(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(reupload.status(), StatusCode::OK);
        let reupload = body_json(reupload).await;
        assert_eq!(reupload["parentId"], original_id);
        assert_eq!(reupload["thumbnailMime"], "image/png");
        assert_eq!(reupload["thumbnailSize"], thumb.len() as i64);
        let copy_id = reupload["id"].as_str().unwrap();
        let hash = hex::encode(Sha256::digest(thumb));
        assert!(s
            .blobs
            .head(&crate::youtube::thumbnail_key(copy_id, &hash))
            .await
            .is_ok());

        let wrong_source = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/missing.mp4".into(),
                title: "wrong".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: "account-two".into(),
                parent_id: original_id,
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(wrong_source.status(), StatusCode::NOT_FOUND);
    }

    #[tokio::test]
    async fn youtube_file_upload_creation_validates_exports() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut s = state(&dir);
        configure_youtube(&mut s);
        let student = user(Role::Student);
        s.db.create_user(&student, "h").await.unwrap();
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_export(&s, &p, "Exports/final.mp4", b"video").await;
        put_export(&s, &p, "Exports/captions.srt", b"subtitle").await;

        for (path, status) in [
            ("Raw/final.mp4", StatusCode::BAD_REQUEST),
            ("../Exports/final.mp4", StatusCode::BAD_REQUEST),
            ("Exports/captions.srt", StatusCode::UNSUPPORTED_MEDIA_TYPE),
            ("Exports/missing.mp4", StatusCode::NOT_FOUND),
        ] {
            let r = create_youtube_file_upload(
                State(s.clone()),
                session(&student),
                Path(p.id.clone()),
                Json(YouTubeFileUploadReq {
                    path: path.into(),
                    title: String::new(),
                    description: String::new(),
                    privacy: "private".into(),
                    account_id: String::new(),
                    parent_id: String::new(),
                    show_on_wfm: None,
                    thumbnail_data: String::new(),
                    thumbnail_path: String::new(),
                }),
            )
            .await;
            assert_eq!(r.status(), status, "{path}");
        }

        let bad = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/final.mp4".into(),
                title: "x".repeat(101),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(bad.status(), StatusCode::BAD_REQUEST);

        let private_share = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/final.mp4".into(),
                title: String::new(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: Some(true),
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(private_share.status(), StatusCode::BAD_REQUEST);

        let created = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/final.mp4".into(),
                title: String::new(),
                description: "description".into(),
                privacy: "unlisted".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: Some(true),
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(created.status(), StatusCode::OK);
        let v = body_json(created).await;
        assert_eq!(v["title"], "final");
        assert_eq!(v["renderId"], "");
        assert_eq!(v["sourcePath"], "Exports/final.mp4");
        assert_eq!(v["privacy"], "unlisted");
        assert_eq!(v["showOnWfm"], true);

        let duplicate = create_youtube_file_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(YouTubeFileUploadReq {
                path: "Exports/final.mp4".into(),
                title: "again".into(),
                description: String::new(),
                privacy: "private".into(),
                account_id: String::new(),
                parent_id: String::new(),
                show_on_wfm: None,
                thumbnail_data: String::new(),
                thumbnail_path: String::new(),
            }),
        )
        .await;
        assert_eq!(duplicate.status(), StatusCode::CONFLICT);
    }

    #[test]
    fn lock_kinds() {
        for k in ["edit", "render", "docs", "script", "deck"] {
            assert!(lock_kind(k), "{k}");
        }
        for k in ["", "Edit", "doc", "write", "scriptcraft"] {
            assert!(!lock_kind(k), "{k}");
        }
    }

    #[test]
    fn ranges() {
        assert_eq!(parse_range("bytes=0-99", 1000), Some((0, 99)));
        assert_eq!(parse_range("bytes=500-", 1000), Some((500, 999)));
        assert_eq!(parse_range("bytes=-100", 1000), Some((900, 999)));
        assert_eq!(parse_range("bytes=0-9999", 1000), Some((0, 999)));
        assert_eq!(parse_range("bytes=2000-3000", 1000), None);
        assert_eq!(parse_range("garbage", 1000), None);
        assert_eq!(parse_range("bytes=50-20", 1000), None);
        assert_eq!(parse_range("bytes=-100", 0), None);
        assert_eq!(parse_range("bytes=0-", 0), None);
        assert_eq!(parse_range("bytes=0-0", 0), None);
    }

    #[tokio::test]
    async fn shortcut_catalog_selects_app() {
        let u = user(Role::Student);
        for (app, want, not) in [
            (None, "file.newSequence", "ui.save"),
            (Some("filmcraft"), "file.newSequence", "ui.save"),
            (Some("scriptcraft"), "ui.save", "file.newSequence"),
            (Some("deckcraft"), "format.bold", "ui.save"),
            (Some("bogus"), "file.newSequence", "ui.save"),
        ] {
            let r = shortcut_catalog(
                session(&u),
                Query(CatalogQuery {
                    app: app.map(str::to_string),
                }),
            )
            .await;
            let b = axum::body::to_bytes(r.into_body(), usize::MAX)
                .await
                .unwrap();
            let s = String::from_utf8_lossy(&b);
            assert!(s.contains(want), "{app:?} should serve {want}");
            assert!(!s.contains(not), "{app:?} should not serve {not}");
        }
    }

    async fn prefs_get(s: &Arc<AppState>, u: &User) -> Value {
        let r = get_preferences(State(s.clone()), session(u)).await;
        let b = axum::body::to_bytes(r.into_body(), usize::MAX)
            .await
            .unwrap();
        serde_json::from_slice(&b).unwrap_or(json!({}))
    }

    fn pref_body(pairs: &[(&str, Value)]) -> Json<PreferencesReq> {
        Json(PreferencesReq(serde_json::Map::from_iter(
            pairs.iter().map(|(k, v)| (k.to_string(), v.clone())),
        )))
    }

    #[tokio::test]
    async fn preferences_round_trip_and_merge() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let u = user(Role::Student);

        assert_eq!(prefs_get(&s, &u).await, json!({}));

        put_preferences(
            State(s.clone()),
            session(&u),
            pref_body(&[
                ("chunkMb", json!(100)),
                ("theme", json!(2)),
                ("streamerMode", json!(true)),
            ]),
        )
        .await;
        assert_eq!(
            prefs_get(&s, &u).await,
            json!({"chunkMb": 100, "theme": 2, "streamerMode": true})
        );

        put_preferences(
            State(s.clone()),
            session(&u),
            pref_body(&[("locale", json!("en_GB"))]),
        )
        .await;
        assert_eq!(
            prefs_get(&s, &u).await,
            json!({"chunkMb": 100, "theme": 2, "locale": "en_GB", "streamerMode": true})
        );

        put_preferences(
            State(s.clone()),
            session(&u),
            pref_body(&[("theme", Value::Null)]),
        )
        .await;
        assert_eq!(
            prefs_get(&s, &u).await,
            json!({"chunkMb": 100, "theme": null, "locale": "en_GB", "streamerMode": true})
        );
    }

    #[tokio::test]
    async fn preferences_reject_bad_keys_and_values() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let u = user(Role::Student);

        let r = put_preferences(
            State(s.clone()),
            session(&u),
            pref_body(&[("bogus", json!(1))]),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        assert_eq!(prefs_get(&s, &u).await, json!({}));

        let r = put_preferences(
            State(s.clone()),
            session(&u),
            pref_body(&[("chunkMb", json!(0))]),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);

        let r = put_preferences(
            State(s.clone()),
            session(&u),
            pref_body(&[("theme", json!(9))]),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);

        let r = put_preferences(
            State(s.clone()),
            session(&u),
            pref_body(&[("streamerMode", json!("yes"))]),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);

        let r = put_preferences(
            State(s.clone()),
            session(&u),
            pref_body(&[("chunkMb", json!(4096))]),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);

        let r = put_preferences(
            State(s.clone()),
            session(&u),
            pref_body(&[("chunkMb", json!(4097))]),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        assert_eq!(prefs_get(&s, &u).await, json!({"chunkMb": 4096}));
    }

    #[tokio::test]
    async fn preferences_are_per_user() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let a = user(Role::Student);
        let b = user(Role::Student);

        put_preferences(
            State(s.clone()),
            session(&a),
            pref_body(&[("chunkMb", json!(64)), ("streamerMode", json!(true))]),
        )
        .await;
        assert_eq!(
            prefs_get(&s, &a).await,
            json!({"chunkMb": 64, "streamerMode": true})
        );
        assert_eq!(prefs_get(&s, &b).await, json!({}));
    }

    fn progress_test_item(
        id: &str,
        title: &str,
        done: bool,
        children: Vec<ProgressItem>,
    ) -> ProgressItem {
        ProgressItem {
            id: id.into(),
            title: title.into(),
            done,
            children,
        }
    }

    #[tokio::test]
    async fn progress_template_defaults_and_roundtrip() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let u = user(Role::Student);

        let r = get_progress_template(State(s.clone()), session(&u)).await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(r).await;
        assert_eq!(v["items"].as_array().unwrap().len(), 4);
        assert!(!v["items"][0]["children"].as_array().unwrap().is_empty());

        let items = vec![progress_test_item(
            "",
            "Make the film",
            true,
            vec![progress_test_item("", "Export it", true, vec![])],
        )];
        let r = put_progress_template(State(s.clone()), session(&u), Json(ProgressBody { items }))
            .await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(r).await;
        assert_eq!(v["items"][0]["title"], "Make the film");
        assert_eq!(v["items"][0]["done"], false);
        assert_eq!(v["items"][0]["children"][0]["done"], false);
        assert!(!v["items"][0]["id"].as_str().unwrap().is_empty());

        let other = user(Role::Student);
        let r = get_progress_template(State(s.clone()), session(&other)).await;
        let v = body_json(r).await;
        assert_eq!(v["items"].as_array().unwrap().len(), 4);
    }

    #[tokio::test]
    async fn progress_validation_rejects_bad_trees() {
        let mut empty_title = vec![progress_test_item("", " ", false, vec![])];
        assert_eq!(
            validate_progress_items(&mut empty_title, true)
                .unwrap_err()
                .status(),
            StatusCode::BAD_REQUEST
        );

        let mut long_title = vec![progress_test_item("", &"x".repeat(101), false, vec![])];
        assert_eq!(
            validate_progress_items(&mut long_title, true)
                .unwrap_err()
                .status(),
            StatusCode::BAD_REQUEST
        );

        let mut duplicate_ids = vec![
            progress_test_item("same", "One", false, vec![]),
            progress_test_item("same", "Two", false, vec![]),
        ];
        assert_eq!(
            validate_progress_items(&mut duplicate_ids, true)
                .unwrap_err()
                .status(),
            StatusCode::BAD_REQUEST
        );

        let mut bad_id = vec![progress_test_item("bad/id", "One", false, vec![])];
        assert_eq!(
            validate_progress_items(&mut bad_id, true)
                .unwrap_err()
                .status(),
            StatusCode::BAD_REQUEST
        );

        let mut deep = progress_test_item("", "leaf", false, vec![]);
        for _ in 0..6 {
            deep = progress_test_item("", "level", false, vec![deep]);
        }
        let mut deep_items = vec![deep];
        assert_eq!(
            validate_progress_items(&mut deep_items, true)
                .unwrap_err()
                .status(),
            StatusCode::BAD_REQUEST
        );

        let mut many = vec![progress_test_item("", "x", false, vec![]); 201];
        assert_eq!(
            validate_progress_items(&mut many, true)
                .unwrap_err()
                .status(),
            StatusCode::BAD_REQUEST
        );
    }

    #[tokio::test]
    async fn project_progress_edits_and_toggles_cascade() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let owner = user(Role::Student);
        let p = project(&owner);
        s.db.create_project(&p).await.unwrap();

        let r = get_project_progress(State(s.clone()), session(&owner), Path(p.id.clone())).await;
        assert_eq!(body_json(r).await["items"].as_array().unwrap().len(), 0);

        let items = vec![progress_test_item(
            "root",
            "Plan",
            false,
            vec![
                progress_test_item("a", "Script", false, vec![]),
                progress_test_item("b", "Boards", false, vec![]),
            ],
        )];
        let r = put_project_progress(
            State(s.clone()),
            session(&owner),
            Path(p.id.clone()),
            Json(ProgressBody { items }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);

        let r = set_progress_item_done(
            State(s.clone()),
            session(&owner),
            Path((p.id.clone(), "root".into())),
            Json(ProgressDoneReq { done: true }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(r).await;
        assert_eq!(v["items"][0]["done"], true);
        assert_eq!(v["items"][0]["children"][0]["done"], true);
        assert_eq!(v["items"][0]["children"][1]["done"], true);

        let r = set_progress_item_done(
            State(s.clone()),
            session(&owner),
            Path((p.id.clone(), "a".into())),
            Json(ProgressDoneReq { done: false }),
        )
        .await;
        let v = body_json(r).await;
        assert_eq!(v["items"][0]["done"], false);
        assert_eq!(v["items"][0]["children"][0]["done"], false);
        assert_eq!(v["items"][0]["children"][1]["done"], true);

        let r = set_progress_item_done(
            State(s.clone()),
            session(&owner),
            Path((p.id.clone(), "a".into())),
            Json(ProgressDoneReq { done: true }),
        )
        .await;
        let v = body_json(r).await;
        assert_eq!(v["items"][0]["done"], true);

        let r = set_progress_item_done(
            State(s.clone()),
            session(&owner),
            Path((p.id.clone(), "missing".into())),
            Json(ProgressDoneReq { done: true }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND);

        let outsider = user(Role::Student);
        let r = put_project_progress(
            State(s.clone()),
            session(&outsider),
            Path(p.id.clone()),
            Json(ProgressBody { items: vec![] }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);

        let empty_project = project(&owner);
        s.db.create_project(&empty_project).await.unwrap();
        let r = set_progress_item_done(
            State(s.clone()),
            session(&owner),
            Path((empty_project.id.clone(), "a".into())),
            Json(ProgressDoneReq { done: true }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND);

        s.db.set_project_status(&p.id, "submitted", 1, "")
            .await
            .unwrap();
        let r = set_progress_item_done(
            State(s.clone()),
            session(&owner),
            Path((p.id.clone(), "a".into())),
            Json(ProgressDoneReq { done: true }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
    }

    #[tokio::test]
    async fn created_projects_copy_the_accounts_progress_template() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let u = user(Role::Student);
        let items = vec![progress_test_item(
            "custom",
            "Classroom cut",
            false,
            vec![progress_test_item("custom-child", "Review", false, vec![])],
        )];
        let r = put_progress_template(State(s.clone()), session(&u), Json(ProgressBody { items }))
            .await;
        assert_eq!(r.status(), StatusCode::OK);

        let r = create_project(
            State(s.clone()),
            session(&u),
            Json(CreateProjectReq {
                name: "seeded".into(),
                display_name: "Seeded".into(),
                folder_id: String::new(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(r).await;
        let project_id = v["id"].as_str().unwrap();
        let stored =
            s.db.project_progress_get(project_id)
                .await
                .unwrap()
                .unwrap();
        let items = parse_progress_body(&stored);
        assert_eq!(items[0].title, "Classroom cut");
        assert_eq!(items[0].children[0].title, "Review");

        let mut checked = parse_progress_body(&stored);
        checked[0].done = true;
        checked[0].children[0].done = true;
        s.db.project_progress_set(project_id, &progress_body(&checked), AppState::now())
            .await
            .unwrap();
        copy_or_seed_project_progress(&s, project_id, "copied-progress", &u.id)
            .await
            .unwrap();
        let copied = parse_progress_body(
            &s.db
                .project_progress_get("copied-progress")
                .await
                .unwrap()
                .unwrap(),
        );
        assert_eq!(copied[0].title, "Classroom cut");
        assert!(!copied[0].done);
        assert!(!copied[0].children[0].done);
    }

    fn school(s: &Arc<AppState>) -> (User, User, User, User, User, User) {
        let owner = user(Role::Owner);
        let mut teacher = user(Role::Teacher);
        teacher.created_by = owner.id.clone();
        teacher.lineage = format!("/{}/", owner.id);
        let mut teacher2 = user(Role::Teacher);
        teacher2.created_by = owner.id.clone();
        teacher2.lineage = teacher.lineage.clone();
        let mut student = user(Role::Student);
        student.created_by = teacher.id.clone();
        student.lineage = format!("{}{}/", teacher.lineage, teacher.id);
        student.class_id = futures::executor::block_on(s.db.unmanaged_class(&teacher))
            .unwrap()
            .id;
        let mut classmate = user(Role::Student);
        classmate.created_by = teacher.id.clone();
        classmate.lineage = student.lineage.clone();
        classmate.class_id = student.class_id.clone();
        let mut outsider = user(Role::Student);
        outsider.created_by = teacher2.id.clone();
        outsider.lineage = format!("{}{}/", teacher2.lineage, teacher2.id);
        outsider.class_id = futures::executor::block_on(s.db.unmanaged_class(&teacher2))
            .unwrap()
            .id;
        for u in [&owner, &teacher, &teacher2, &student, &classmate, &outsider] {
            futures::executor::block_on(s.db.create_user(u, "h")).unwrap();
        }
        (owner, teacher, teacher2, student, classmate, outsider)
    }

    #[tokio::test]
    async fn teacher_status_cascade_is_permission_checked() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (owner, teacher, teacher2, student, classmate, _outsider) = school(&s);
        for (token, uid) in [
            ("teacher-session", teacher.id.as_str()),
            ("student-session", student.id.as_str()),
        ] {
            s.db.create_session(token, uid, "csrf", 99, "", "")
                .await
                .unwrap();
        }

        let r = cascade_count(
            State(s.clone()),
            session(&teacher2),
            Path(teacher.id.clone()),
            Query(CascadeCountQuery { disabled: true }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = cascade_count(
            State(s.clone()),
            session(&owner),
            Path(student.id.clone()),
            Query(CascadeCountQuery { disabled: true }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        let r = cascade_count(
            State(s.clone()),
            session(&owner),
            Path(teacher.id.clone()),
            Query(CascadeCountQuery { disabled: true }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(body(r).await.contains("\"count\":2"));

        let r = set_status(
            State(s.clone()),
            session(&owner),
            Path(student.id.clone()),
            Json(StatusReq {
                disabled: true,
                cascade: true,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        assert!(!s.db.user_by_id(&student.id).await.unwrap().disabled);

        let r = set_status(
            State(s.clone()),
            session(&owner),
            Path(teacher.id.clone()),
            Json(StatusReq {
                disabled: true,
                cascade: false,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(!s.db.user_by_id(&student.id).await.unwrap().disabled);
        assert!(!s.db.user_by_id(&classmate.id).await.unwrap().disabled);

        let r = set_status(
            State(s.clone()),
            session(&owner),
            Path(teacher.id.clone()),
            Json(StatusReq {
                disabled: true,
                cascade: true,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s.db.user_by_id(&teacher.id).await.unwrap().disabled);
        assert!(s.db.user_by_id(&student.id).await.unwrap().disabled);
        assert!(s.db.user_by_id(&classmate.id).await.unwrap().disabled);
        assert!(s.db.session_user("teacher-session", 1).await.is_err());
        assert!(s.db.session_user("student-session", 1).await.is_err());

        let r = cascade_count(
            State(s.clone()),
            session(&owner),
            Path(teacher.id.clone()),
            Query(CascadeCountQuery { disabled: false }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(body(r).await.contains("\"count\":2"));
        let r = set_status(
            State(s.clone()),
            session(&owner),
            Path(teacher.id.clone()),
            Json(StatusReq {
                disabled: false,
                cascade: true,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(!s.db.user_by_id(&teacher.id).await.unwrap().disabled);
        assert!(!s.db.user_by_id(&student.id).await.unwrap().disabled);
        assert!(!s.db.user_by_id(&classmate.id).await.unwrap().disabled);

        let rows =
            s.db.audit_list(
                "account",
                None,
                &AuditFilter {
                    limit: 100,
                    ..AuditFilter::default()
                },
            )
            .await
            .unwrap();
        assert!(rows
            .iter()
            .any(|r| r.action == "disable_cascade" && r.target == student.username));
        assert!(rows
            .iter()
            .any(|r| r.action == "enable_cascade" && r.target == classmate.username));
    }

    #[tokio::test]
    async fn share_only_reaches_visible_users() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, teacher2, student, classmate, outsider) = school(&s);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let share = |to: &User| {
            Json(ShareReq {
                username: to.username.clone(),
                level: "view".into(),
            })
        };
        for (to, want) in [
            (&outsider, StatusCode::NOT_FOUND),
            (&teacher2, StatusCode::NOT_FOUND),
            (&teacher, StatusCode::OK),
            (&classmate, StatusCode::OK),
        ] {
            let r = create_share(
                State(s.clone()),
                session(&student),
                Path(p.id.clone()),
                share(to),
            )
            .await;
            assert_eq!(r.status(), want, "share to {}", to.username);
        }
    }

    #[tokio::test]
    async fn share_targets_returns_the_visibility_set() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (owner, teacher, teacher2, student, classmate, outsider) = school(&s);
        let body = |r: Response| async move {
            String::from_utf8_lossy(
                &axum::body::to_bytes(r.into_body(), usize::MAX)
                    .await
                    .unwrap(),
            )
            .to_string()
        };
        let t = body(share_targets(State(s.clone()), session(&student)).await).await;
        for u in [&teacher, &classmate, &owner] {
            assert!(t.contains(&u.username), "student sees {}", u.username);
        }
        for u in [&teacher2, &outsider] {
            assert!(!t.contains(&u.username), "student hides {}", u.username);
        }
        let t = body(share_targets(State(s.clone()), session(&teacher)).await).await;
        assert!(t.contains(&student.username) && t.contains(&owner.username));
        assert!(
            !t.contains(&teacher2.username),
            "a teacher's peers stay hidden"
        );
        assert!(
            !t.contains(&outsider.username),
            "other trees' students stay hidden"
        );
    }

    async fn body_json(r: Response) -> Value {
        serde_json::from_slice(
            &axum::body::to_bytes(r.into_body(), usize::MAX)
                .await
                .unwrap(),
        )
        .unwrap()
    }

    fn class_req(name: &str) -> Json<ClassReq> {
        Json(ClassReq { name: name.into() })
    }

    fn move_class(class_id: &str) -> Json<UpdateAccountReq> {
        Json(UpdateAccountReq {
            username: None,
            name: None,
            role: None,
            student_id: None,
            note: None,
            quota_bytes: None,
            class_id: Some(class_id.into()),
        })
    }

    #[tokio::test]
    async fn classes_crud_scoped_to_the_owner() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, teacher2, student, _classmate, _outsider) = school(&s);
        let r = create_class(State(s.clone()), session(&student), class_req("x")).await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = create_class(State(s.clone()), session(&teacher), class_req("!!")).await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        let r = create_class(State(s.clone()), session(&teacher), class_req("Period 1")).await;
        assert_eq!(r.status(), StatusCode::OK);
        let cid = body_json(r).await["id"].as_str().unwrap().to_string();
        let r = create_class(State(s.clone()), session(&teacher), class_req("Period 1")).await;
        assert_eq!(
            r.status(),
            StatusCode::CONFLICT,
            "names are unique per owner"
        );

        let v = body_json(list_classes(State(s.clone()), session(&teacher)).await).await;
        let mine = v.as_array().unwrap();
        assert!(mine.iter().any(|c| c["id"] == json!(cid)));
        let v = body_json(list_classes(State(s.clone()), session(&teacher2)).await).await;
        assert!(
            !v.as_array().unwrap().iter().any(|c| c["id"] == json!(cid)),
            "other teachers' classes stay hidden"
        );
        let v = body_json(list_classes(State(s.clone()), session(&student)).await).await;
        let v = v.as_array().unwrap();
        assert_eq!(v.len(), 1, "a student sees only their own class");
        assert_eq!(v[0]["id"], json!(student.class_id));

        for (who, want) in [
            (&teacher2, StatusCode::FORBIDDEN),
            (&student, StatusCode::FORBIDDEN),
        ] {
            let r = rename_class(
                State(s.clone()),
                session(who),
                Path(cid.clone()),
                class_req("nope"),
            )
            .await;
            assert_eq!(r.status(), want);
            let r = delete_class(State(s.clone()), session(who), Path(cid.clone())).await;
            assert_eq!(r.status(), want);
        }
        let r = rename_class(
            State(s.clone()),
            session(&teacher),
            Path(cid.clone()),
            class_req("Period 2"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn class_moves_gate_sharing() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (owner, teacher, teacher2, student, classmate, outsider) = school(&s);
        let r = create_class(State(s.clone()), session(&teacher), class_req("Period 1")).await;
        let cid = body_json(r).await["id"].as_str().unwrap().to_string();

        let r = update_account(
            State(s.clone()),
            session(&teacher),
            Path(student.id.clone()),
            move_class(&cid),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let student = s.db.user_by_id(&student.id).await.unwrap();
        assert_eq!(student.class_id, cid);

        let t = body_json(share_targets(State(s.clone()), session(&student)).await).await;
        let t = t.to_string();
        assert!(t.contains(&teacher.username), "staff stay visible");
        assert!(
            !t.contains(&classmate.username),
            "former classmates in other classes stay hidden"
        );
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let r = create_share(
            State(s.clone()),
            session(&student),
            Path(p.id),
            Json(ShareReq {
                username: classmate.username.clone(),
                level: "view".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND, "cross-class shares fail");

        let r = update_account(
            State(s.clone()),
            session(&teacher),
            Path(student.id.clone()),
            move_class(&outsider.class_id),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::FORBIDDEN,
            "cannot move a student into another teacher's class"
        );
        let r = update_account(
            State(s.clone()),
            session(&owner),
            Path(teacher2.id.clone()),
            move_class(&cid),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::BAD_REQUEST,
            "teachers do not join classes"
        );

        let r = delete_class(State(s.clone()), session(&teacher), Path(cid)).await;
        assert_eq!(r.status(), StatusCode::OK);
        let student = s.db.user_by_id(&student.id).await.unwrap();
        let unmanaged = s.db.unmanaged_class(&teacher).await.unwrap();
        assert_eq!(student.class_id, unmanaged.id, "members land in unmanaged");

        let r = delete_class(
            State(s.clone()),
            session(&teacher),
            Path(unmanaged.id.clone()),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::BAD_REQUEST,
            "unmanaged cannot be deleted"
        );
        let r = rename_class(
            State(s.clone()),
            session(&teacher),
            Path(unmanaged.id),
            class_req("x"),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::BAD_REQUEST,
            "unmanaged cannot be renamed"
        );
    }

    #[tokio::test]
    async fn co_teachers_run_the_class() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, teacher2, student, _classmate, _outsider) = school(&s);
        let r = create_class(State(s.clone()), session(&teacher), class_req("Period 1")).await;
        let cid = body_json(r).await["id"].as_str().unwrap().to_string();

        let r = add_class_teacher(
            State(s.clone()),
            session(&teacher),
            Path(cid.clone()),
            Json(CoTeacherReq {
                username: teacher2.username.clone(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);

        let v = body_json(list_classes(State(s.clone()), session(&teacher2)).await).await;
        assert!(
            v.as_array().unwrap().iter().any(|c| c["id"] == json!(cid)),
            "co-taught classes are listed"
        );
        let r = list_class_teachers(State(s.clone()), session(&teacher2), Path(cid.clone())).await;
        assert_eq!(r.status(), StatusCode::OK);

        let r = update_account(
            State(s.clone()),
            session(&teacher),
            Path(student.id.clone()),
            move_class(&cid),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let student = s.db.user_by_id(&student.id).await.unwrap();

        let accounts = body_json(list_accounts(State(s.clone()), session(&teacher2)).await).await;
        assert!(
            accounts
                .as_array()
                .unwrap()
                .iter()
                .any(|a| a["id"] == json!(student.id)),
            "co-teachers manage the roster"
        );
        let t = body_json(share_targets(State(s.clone()), session(&teacher2)).await)
            .await
            .to_string();
        assert!(t.contains(&student.username), "members are share targets");

        let r = update_account(
            State(s.clone()),
            session(&teacher2),
            Path(student.id.clone()),
            Json(UpdateAccountReq {
                username: None,
                name: Some("Renamed".into()),
                role: None,
                student_id: None,
                note: None,
                quota_bytes: None,
                class_id: None,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK, "co-teachers edit members");

        let r = rename_class(
            State(s.clone()),
            session(&teacher2),
            Path(cid.clone()),
            class_req("nope"),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::FORBIDDEN,
            "co-teachers do not rename"
        );
        let r = delete_class(State(s.clone()), session(&teacher2), Path(cid.clone())).await;
        assert_eq!(
            r.status(),
            StatusCode::FORBIDDEN,
            "co-teachers do not delete"
        );
        let r = add_class_teacher(
            State(s.clone()),
            session(&teacher2),
            Path(cid.clone()),
            Json(CoTeacherReq {
                username: "whoever".into(),
            }),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::FORBIDDEN,
            "co-teachers do not add co-teachers"
        );
        let r = remove_class_teacher(
            State(s.clone()),
            session(&teacher2),
            Path((cid.clone(), teacher2.id.clone())),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::FORBIDDEN,
            "co-teachers do not remove themselves"
        );

        let r = create_share(
            State(s.clone()),
            session(&student),
            Path({
                let p = project(&student);
                s.db.create_project(&p).await.unwrap();
                p.id
            }),
            Json(ShareReq {
                username: teacher2.username.clone(),
                level: "view".into(),
            }),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::OK,
            "students can share work with their co-teacher"
        );
    }

    async fn put_clip(s: Arc<AppState>, student: &User, project: &Project, path: &'static str) {
        let (q, h, b) = upload_req(path, b"\x00\x00\x00\x18ftypisomrest");
        let r = upload_file(
            State(s),
            session(student),
            Path(project.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn duplicate_uploads_share_one_canonical_object() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let a = project(&student);
        let b = project(&student);
        s.db.create_project(&a).await.unwrap();
        s.db.create_project(&b).await.unwrap();

        put_clip(s.clone(), &student, &a, "Raw/clip.mp4").await;
        put_clip(s.clone(), &student, &b, "Raw/copy.mp4").await;

        let fa = s.db.file_ref(&a.id, "Raw/clip.mp4").await.unwrap().unwrap();
        let fb = s.db.file_ref(&b.id, "Raw/copy.mp4").await.unwrap().unwrap();
        assert_eq!(fa.hash, fb.hash);
        assert_eq!(fa.size, fb.size);
        assert_ne!(fa.rev, fb.rev);
        let object = s.db.cas_object(&fa.hash).await.unwrap().unwrap();
        assert_eq!(object.refs, 2);
        assert_eq!(
            s.blobs
                .head(&crate::cas::object_key(&fa.hash))
                .await
                .unwrap(),
            fa.size
        );
        assert!(s
            .blobs
            .head(&format!("{}/Raw/clip.mp4", a.dir))
            .await
            .is_err());
    }

    #[tokio::test]
    async fn deletion_is_reference_safe_across_users() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let a_user = user(Role::Student);
        let b_user = user(Role::Student);
        let a = project(&a_user);
        let b = project(&b_user);
        s.db.create_project(&a).await.unwrap();
        s.db.create_project(&b).await.unwrap();
        put_clip(s.clone(), &a_user, &a, "Raw/clip.mp4").await;
        put_clip(s.clone(), &b_user, &b, "Raw/clip.mp4").await;
        let f = s.db.file_ref(&a.id, "Raw/clip.mp4").await.unwrap().unwrap();
        assert_eq!(s.db.cas_object(&f.hash).await.unwrap().unwrap().refs, 2);

        purge_project(&s, &a).await;
        let object = s.db.cas_object(&f.hash).await.unwrap().unwrap();
        assert_eq!(object.refs, 1);
        assert_eq!(
            s.blobs
                .head(&crate::cas::object_key(&f.hash))
                .await
                .unwrap(),
            f.size
        );
        assert!(s
            .db
            .file_ref(&b.id, "Raw/clip.mp4")
            .await
            .unwrap()
            .is_some());
    }

    #[tokio::test]
    async fn concurrent_duplicate_uploads_converge_on_one_object() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let a = project(&student);
        let b = project(&student);
        s.db.create_project(&a).await.unwrap();
        s.db.create_project(&b).await.unwrap();

        let (qa, ha, ba) = upload_req("Raw/a.mp4", b"\x00\x00\x00\x18ftypisomrest");
        let (qb, hb, bb) = upload_req("Raw/b.mp4", b"\x00\x00\x00\x18ftypisomrest");
        let (ra, rb) = tokio::join!(
            upload_file(
                State(s.clone()),
                session(&student),
                Path(a.id.clone()),
                qa,
                ha,
                ba
            ),
            upload_file(
                State(s.clone()),
                session(&student),
                Path(b.id.clone()),
                qb,
                hb,
                bb
            ),
        );
        assert_eq!(ra.status(), StatusCode::OK);
        assert_eq!(rb.status(), StatusCode::OK);
        let fa = s.db.file_ref(&a.id, "Raw/a.mp4").await.unwrap().unwrap();
        let fb = s.db.file_ref(&b.id, "Raw/b.mp4").await.unwrap().unwrap();
        assert_eq!(fa.hash, fb.hash);
        assert_eq!(s.db.cas_object(&fa.hash).await.unwrap().unwrap().refs, 2);
    }

    #[tokio::test]
    async fn account_deletion_leaves_independent_references_readable() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let owner = user(Role::Owner);
        let mut a_user = user(Role::Student);
        let mut b_user = user(Role::Student);
        a_user.lineage = format!("/{}/", owner.id);
        b_user.lineage = format!("/{}/", owner.id);
        for u in [&owner, &a_user, &b_user] {
            s.db.create_user(u, "h").await.unwrap();
        }
        let a = project(&a_user);
        let b = project(&b_user);
        s.db.create_project(&a).await.unwrap();
        s.db.create_project(&b).await.unwrap();
        put_clip(s.clone(), &a_user, &a, "Raw/clip.mp4").await;
        put_clip(s.clone(), &b_user, &b, "Raw/clip.mp4").await;
        let f = s.db.file_ref(&b.id, "Raw/clip.mp4").await.unwrap().unwrap();

        let pass_hash = auth::hash_password("password1").unwrap();
        s.db.set_password(&owner.id, &pass_hash).await.unwrap();
        let r = delete_account(
            State(s.clone()),
            session(&owner),
            Path(a_user.id.clone()),
            Json(DeleteAccountReq {
                password: "password1".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(s.db.cas_object(&f.hash).await.unwrap().unwrap().refs, 1);
        let key = crate::cas::read_key(&s, &b, "Raw/clip.mp4").await.unwrap();
        let (len, mut stream) = s.blobs.get(&key).await.unwrap();
        assert_eq!(len, f.size);
        let mut bytes = Vec::new();
        while let Some(chunk) = stream.next().await {
            bytes.extend_from_slice(&chunk.unwrap());
        }
        assert_eq!(bytes, b"\x00\x00\x00\x18ftypisomrest");
    }

    #[tokio::test]
    async fn moves_and_project_copies_copy_references() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_clip(s.clone(), &student, &p, "Raw/clip.mp4").await;
        let before = s.db.file_ref(&p.id, "Raw/clip.mp4").await.unwrap().unwrap();

        let r = move_file(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(MoveReq {
                from: "Raw/clip.mp4".into(),
                to: "Raw/A-Roll/clip.mp4".into(),
                client_id: String::new(),
                base: String::new(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let moved =
            s.db.file_ref(&p.id, "Raw/A-Roll/clip.mp4")
                .await
                .unwrap()
                .unwrap();
        assert_eq!(moved.hash, before.hash);
        assert_eq!(
            s.db.cas_object(&before.hash).await.unwrap().unwrap().refs,
            1
        );

        let copy = clone_project(&s, &p, &student, "copy".into(), "copy".into())
            .await
            .unwrap();
        let copied =
            s.db.file_ref(&copy.id, "Raw/A-Roll/clip.mp4")
                .await
                .unwrap()
                .unwrap();
        assert_eq!(copied.hash, before.hash);
        assert_eq!(
            s.db.cas_object(&before.hash).await.unwrap().unwrap().refs,
            2
        );
    }

    #[tokio::test]
    async fn chunked_upload_total_is_not_capped_by_the_request_limit() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut s = state(&dir);
        Arc::get_mut(&mut s).unwrap().cfg.max_upload = 16;
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();

        let start = upload_start(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(UploadStart {
                path: "Raw/chunked.mp4".into(),
                size: 32,
                client_id: String::new(),
                base: String::new(),
            }),
        )
        .await;
        assert_eq!(start.status(), StatusCode::OK);
        let body = axum::body::to_bytes(start.into_body(), usize::MAX)
            .await
            .unwrap();
        let uid = serde_json::from_slice::<Value>(&body).unwrap()["id"]
            .as_str()
            .unwrap()
            .to_string();
        for (offset, bytes) in [
            (0, &b"\x00\x00\x00\x18ftypisomrest"[..]),
            (16, &b"restxxxxxxxxxxxx"[..]),
        ] {
            let chunk = upload_chunk(
                State(s.clone()),
                session(&student),
                Path(uid.clone()),
                Query(ChunkQuery { offset }),
                HeaderMap::new(),
                Body::from(bytes),
            )
            .await;
            assert_eq!(chunk.status(), StatusCode::OK);
        }
        let done = upload_complete(State(s.clone()), session(&student), Path(uid)).await;
        assert_eq!(done.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn instant_upload_size_is_not_capped_by_the_request_limit() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut s = state(&dir);
        Arc::get_mut(&mut s).unwrap().cfg.max_upload = 16;
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let (parts, _) = axum::http::Request::builder()
            .body(())
            .unwrap()
            .into_parts();

        let r = instant_upload(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            parts,
            Json(InstantUploadReq {
                path: "Raw/clip.mp4".into(),
                sha256: "0".repeat(64),
                size: 32,
                client_id: String::new(),
                base: String::new(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(body_json(r).await["uploadRequired"], true);
    }

    #[tokio::test]
    async fn chunk_requests_stay_capped_without_a_length_header() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut s = state(&dir);
        Arc::get_mut(&mut s).unwrap().cfg.max_upload = 16;
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let (r, uid) = start_chunk(s.clone(), &student, &p, "Raw/clip.mp4", 32).await;
        assert_eq!(r.status(), StatusCode::OK);

        let chunk = upload_chunk(
            State(s.clone()),
            session(&student),
            Path(uid.clone()),
            Query(ChunkQuery { offset: 0 }),
            HeaderMap::new(),
            Body::from(&b"\x00\x00\x00\x18ftypisomrestx"[..]),
        )
        .await;
        assert_eq!(chunk.status(), StatusCode::PAYLOAD_TOO_LARGE);
        assert_eq!(
            chunk_upload(&s, &session(&student), &uid).unwrap().received,
            0
        );
        let r = upload_cancel(State(s.clone()), session(&student), Path(uid)).await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn direct_and_chunked_uploads_have_the_same_digest() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_clip(s.clone(), &student, &p, "Raw/direct.mp4").await;

        let start = upload_start(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(UploadStart {
                path: "Raw/chunked.mp4".into(),
                size: 16,
                client_id: String::new(),
                base: String::new(),
            }),
        )
        .await;
        assert_eq!(start.status(), StatusCode::OK);
        let body = axum::body::to_bytes(start.into_body(), usize::MAX)
            .await
            .unwrap();
        let uid = serde_json::from_slice::<Value>(&body).unwrap()["id"]
            .as_str()
            .unwrap()
            .to_string();
        let chunk = upload_chunk(
            State(s.clone()),
            session(&student),
            Path(uid.clone()),
            Query(ChunkQuery { offset: 0 }),
            HeaderMap::new(),
            Body::from(&b"\x00\x00\x00\x18ftypisomrest"[..]),
        )
        .await;
        assert_eq!(chunk.status(), StatusCode::OK);
        let done = upload_complete(State(s.clone()), session(&student), Path(uid)).await;
        assert_eq!(done.status(), StatusCode::OK);

        let direct =
            s.db.file_ref(&p.id, "Raw/direct.mp4")
                .await
                .unwrap()
                .unwrap();
        let chunked =
            s.db.file_ref(&p.id, "Raw/chunked.mp4")
                .await
                .unwrap()
                .unwrap();
        assert_eq!(direct.hash, chunked.hash);
        assert_eq!(
            s.db.cas_object(&direct.hash).await.unwrap().unwrap().refs,
            2
        );
    }

    #[tokio::test]
    async fn chunked_upload_rechecks_base_at_completion() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();

        let start = upload_start(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(UploadStart {
                path: "Raw/chunked.mp4".into(),
                size: 16,
                client_id: String::new(),
                base: "none".into(),
            }),
        )
        .await;
        let body = axum::body::to_bytes(start.into_body(), usize::MAX)
            .await
            .unwrap();
        let uid = serde_json::from_slice::<Value>(&body).unwrap()["id"]
            .as_str()
            .unwrap()
            .to_string();
        let chunk = upload_chunk(
            State(s.clone()),
            session(&student),
            Path(uid.clone()),
            Query(ChunkQuery { offset: 0 }),
            HeaderMap::new(),
            Body::from(&b"\x00\x00\x00\x18ftypisomrest"[..]),
        )
        .await;
        assert_eq!(chunk.status(), StatusCode::OK);
        put_clip(s.clone(), &student, &p, "Raw/chunked.mp4").await;
        let done = upload_complete(State(s.clone()), session(&student), Path(uid)).await;
        assert_eq!(done.status(), StatusCode::CONFLICT);
    }

    async fn start_chunk(
        s: Arc<AppState>,
        student: &User,
        project: &Project,
        path: &str,
        size: u64,
    ) -> (Response, String) {
        let r = upload_start(
            State(s),
            session(student),
            Path(project.id.clone()),
            Json(UploadStart {
                path: path.into(),
                size,
                client_id: String::new(),
                base: String::new(),
            }),
        )
        .await;
        let status = r.status();
        if status != StatusCode::OK {
            return (r, String::new());
        }
        let body = axum::body::to_bytes(r.into_body(), usize::MAX)
            .await
            .unwrap();
        let uid = serde_json::from_slice::<Value>(&body).unwrap()["id"]
            .as_str()
            .unwrap()
            .to_string();
        (StatusCode::OK.into_response(), uid)
    }

    #[tokio::test]
    async fn auto_share_ignores_unrelated_project_creators() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let teacher = user(Role::Teacher);
        let invitee = user(Role::Student);
        let mut descendant = user(Role::Student);
        descendant.lineage = format!("/{}/", teacher.id);
        let outsider = user(Role::Student);
        for u in [&teacher, &invitee, &descendant, &outsider] {
            s.db.create_user(u, "h").await.unwrap();
        }
        s.db.auto_share_upsert(&teacher.id, &invitee.id, "edit")
            .await
            .unwrap();
        let rule = s.db.auto_shares_list(&teacher.id).await.unwrap()[0]
            .id
            .clone();
        assert!(s
            .db
            .auto_share_respond(&rule, &invitee.id, "accepted")
            .await
            .unwrap());

        let own = project(&teacher);
        s.db.create_project(&own).await.unwrap();
        auto_share_apply(&s, &own, &teacher).await;
        assert_eq!(
            s.db.share_by(&own.id, &invitee.id).await.unwrap().status,
            "accepted"
        );

        let managed = project(&descendant);
        s.db.create_project(&managed).await.unwrap();
        auto_share_apply(&s, &managed, &descendant).await;
        assert_eq!(
            s.db.share_by(&managed.id, &invitee.id)
                .await
                .unwrap()
                .status,
            "accepted"
        );

        let foreign = project(&outsider);
        s.db.create_project(&foreign).await.unwrap();
        auto_share_apply(&s, &foreign, &outsider).await;
        assert!(s.db.share_by(&foreign.id, &invitee.id).await.is_err());
    }

    #[tokio::test]
    async fn chunk_uploads_reserve_quota_and_release_on_cancel() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let mut student = user(Role::Student);
        student.quota_bytes = 32;
        s.db.create_user(&student, "h").await.unwrap();
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();

        let (r, first) = start_chunk(s.clone(), &student, &p, "Raw/first.mp4", 24).await;
        assert_eq!(r.status(), StatusCode::OK);
        let (r, _) = start_chunk(s.clone(), &student, &p, "Raw/second.mp4", 9).await;
        assert_eq!(r.status(), StatusCode::PAYLOAD_TOO_LARGE);
        assert_eq!(
            s.quota_reserved.lock().unwrap().get(&student.id).copied(),
            Some(24)
        );

        let r = upload_cancel(State(s.clone()), session(&student), Path(first)).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s.quota_reserved.lock().unwrap().is_empty());
        assert!(s.upload_inflight.lock().unwrap().is_empty());
        let (r, second) = start_chunk(s.clone(), &student, &p, "Raw/second.mp4", 9).await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = upload_cancel(State(s.clone()), session(&student), Path(second)).await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn chunk_upload_sessions_are_capped_per_user() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let mut ids = Vec::new();
        for i in 0..4 {
            let (r, uid) = start_chunk(s.clone(), &student, &p, &format!("Raw/{i}.mp4"), 1).await;
            assert_eq!(r.status(), StatusCode::OK);
            ids.push(uid);
        }
        let (r, _) = start_chunk(s.clone(), &student, &p, "Raw/fifth.mp4", 1).await;
        assert_eq!(r.status(), StatusCode::TOO_MANY_REQUESTS);
        for uid in ids {
            upload_cancel(State(s.clone()), session(&student), Path(uid)).await;
        }
        assert!(s.upload_inflight.lock().unwrap().is_empty());
    }

    #[tokio::test]
    async fn chunk_upload_completion_requires_the_declared_size() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let (r, uid) = start_chunk(s.clone(), &student, &p, "Raw/clip.mp4", 32).await;
        assert_eq!(r.status(), StatusCode::OK);
        let chunk = upload_chunk(
            State(s.clone()),
            session(&student),
            Path(uid.clone()),
            Query(ChunkQuery { offset: 0 }),
            HeaderMap::new(),
            Body::from(&b"\x00\x00\x00\x18ftypisomrest"[..]),
        )
        .await;
        assert_eq!(chunk.status(), StatusCode::OK);
        let done = upload_complete(State(s.clone()), session(&student), Path(uid.clone())).await;
        assert_eq!(done.status(), StatusCode::CONFLICT);
        let r = upload_cancel(State(s.clone()), session(&student), Path(uid)).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s.upload_inflight.lock().unwrap().is_empty());
    }

    #[tokio::test]
    async fn media_token_only_reads_the_project_download_endpoint() {
        use axum::extract::FromRequestParts;
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        s.db.create_user(&student, "h").await.unwrap();
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let r = media_token(State(s.clone()), session(&student), Path(p.id.clone())).await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(r).await;
        let token = v["token"].as_str().unwrap();

        let uri = format!("/projects/{}/download?path=Raw/clip.mp4", p.id);
        let req = axum::http::Request::builder()
            .method("GET")
            .uri(uri)
            .header(header::AUTHORIZATION, format!("Bearer {token}"))
            .body(())
            .unwrap();
        let (mut parts, _) = req.into_parts();
        let scoped = Session::from_request_parts(&mut parts, &s).await.unwrap();
        assert_eq!(scoped.user.id, student.id);

        let req = axum::http::Request::builder()
            .method("POST")
            .uri(format!("/api/projects/{}/download", p.id))
            .header(header::AUTHORIZATION, format!("Bearer {token}"))
            .body(())
            .unwrap();
        let (mut parts, _) = req.into_parts();
        assert!(Session::from_request_parts(&mut parts, &s).await.is_err());

        let req = axum::http::Request::builder()
            .method("GET")
            .uri(format!("/api/projects/{}/files", p.id))
            .header(header::AUTHORIZATION, format!("Bearer {token}"))
            .body(())
            .unwrap();
        let (mut parts, _) = req.into_parts();
        assert!(Session::from_request_parts(&mut parts, &s).await.is_err());
    }

    #[tokio::test]
    async fn media_token_download_works_through_the_nested_api_router() {
        use tower::ServiceExt;

        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        s.db.create_user(&student, "h").await.unwrap();
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_clip(s.clone(), &student, &p, "Raw/clip.mp4").await;
        let r = media_token(State(s.clone()), session(&student), Path(p.id.clone())).await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(r).await;
        let token = v["token"].as_str().unwrap();
        let req = axum::http::Request::builder()
            .method("GET")
            .uri(format!(
                "/api/projects/{}/download?path=Raw%2Fclip.mp4",
                p.id
            ))
            .header(header::AUTHORIZATION, format!("Bearer {token}"))
            .header(header::RANGE, "bytes=0-3")
            .body(Body::empty())
            .unwrap();
        let r = router(s.clone()).oneshot(req).await.unwrap();
        assert_eq!(r.status(), StatusCode::PARTIAL_CONTENT);
    }

    #[tokio::test]
    async fn worker_capabilities_are_sanitized_and_stored() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let node = render_node("farm");
        s.db.node_create(&node, "hash").await.unwrap();

        let mut formats = vec![
            RenderFormat {
                id: " h264 ".into(),
                label: " H.264 ".into(),
                extension: " mp4 ".into(),
                video: true,
                audio: true,
                available: true,
                ..Default::default()
            },
            RenderFormat {
                id: "   ".into(),
                ..Default::default()
            },
        ];
        formats.extend((0..70).map(|i| RenderFormat {
            id: format!("format-{i}"),
            label: "l".repeat(150),
            extension: "e".repeat(30),
            ..Default::default()
        }));
        let error = format!(" {}", "x".repeat(600));
        let r = worker_capabilities(
            State(s.clone()),
            NodeSession { node: node.clone() },
            Json(WorkerCapabilitiesReq { formats, error }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(body_json(r).await["ok"], true);

        let saved = s.db.node_by_id(&node.id).await.unwrap();
        assert_eq!(saved.formats.len(), 64);
        assert_eq!(saved.formats[0].id, "h264");
        assert_eq!(saved.formats[0].label, "H.264");
        assert_eq!(saved.formats[0].extension, "mp4");
        assert!(saved.formats[0].available);
        assert_eq!(saved.formats[1].label.len(), 100);
        assert_eq!(saved.formats[1].extension.len(), 20);
        assert_eq!(saved.formats_error.len(), 500);
        assert!(saved.formats_at > 0);
    }

    #[tokio::test]
    async fn server_render_formats_merge_enabled_fresh_nodes() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        s.db.node_set_disabled(model::INTERNAL_NODE_ID, false)
            .await
            .unwrap();
        let internal_formats = vec![
            RenderFormat {
                id: "h264".into(),
                available: false,
                ..Default::default()
            },
            RenderFormat {
                id: "hevc".into(),
                available: false,
                ..Default::default()
            },
        ];
        s.db.node_set_formats(
            model::INTERNAL_NODE_ID,
            &serde_json::to_string(&internal_formats).unwrap(),
            "",
            AppState::now(),
        )
        .await
        .unwrap();

        let now = AppState::now();
        let fresh = render_node("fresh");
        s.db.node_create(&fresh, "fresh-hash").await.unwrap();
        s.db.node_touch(&fresh.id, now + 10).await.unwrap();
        let fresh_formats = vec![
            RenderFormat {
                id: "hevc".into(),
                available: true,
                ..Default::default()
            },
            RenderFormat {
                id: "av1".into(),
                available: false,
                ..Default::default()
            },
        ];
        s.db.node_set_formats(
            &fresh.id,
            &serde_json::to_string(&fresh_formats).unwrap(),
            "",
            now,
        )
        .await
        .unwrap();

        let stale = render_node("stale");
        s.db.node_create(&stale, "stale-hash").await.unwrap();
        s.db.node_touch(&stale.id, now - 500).await.unwrap();
        let disabled = render_node("disabled");
        s.db.node_create(&disabled, "disabled-hash").await.unwrap();
        s.db.node_set_disabled(&disabled.id, true).await.unwrap();
        for n in [&stale, &disabled] {
            s.db.node_set_formats(&n.id, r#"[{"id":"h264","available":true}]"#, "", now)
                .await
                .unwrap();
        }

        let got = server_render_formats(&s).await;
        assert_eq!(
            got.iter().find(|f| f.id == "h264").map(|f| f.available),
            Some(false)
        );
        assert_eq!(
            got.iter().find(|f| f.id == "hevc").map(|f| f.available),
            Some(true)
        );
        assert_eq!(
            got.iter().find(|f| f.id == "av1").map(|f| f.available),
            Some(false)
        );
    }

    #[tokio::test]
    async fn worker_file_is_limited_to_the_job_spec() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_clip(s.clone(), &student, &p, "Raw/clip.mp4").await;
        put_clip(s.clone(), &student, &p, "Raw/secret.mp4").await;
        let spec = RenderSpec {
            sequence: 0,
            output: String::new(),
            params: json!({}),
            media: vec![model::RenderStageFile {
                name: "clip.mp4".into(),
                path: "Raw/clip.mp4".into(),
            }],
        };
        let job = RenderJob {
            id: model::new_id(),
            project_id: p.id.clone(),
            user_id: student.id.clone(),
            status: "queued".into(),
            status_text: String::new(),
            mode: "server".into(),
            spec: serde_json::to_string(&spec).unwrap(),
            output_name: "export".into(),
            output_path: String::new(),
            output_id: String::new(),
            progress: 0.0,
            error: String::new(),
            worker: String::new(),
            attempts: 0,
            created_at: AppState::now(),
            finished_at: 0,
        };
        s.db.job_create(&job).await.unwrap();
        assert!(s
            .db
            .job_claim(&job.id, "node", AppState::now() + 90)
            .await
            .unwrap());
        let node = NodeSession {
            node: model::RenderNode {
                id: model::new_id(),
                name: "node".into(),
                disabled: false,
                disabled_at: 0,
                created_at: 0,
                last_seen: 0,
                internal: false,
                formats: vec![],
                formats_error: String::new(),
                formats_at: 0,
            },
        };
        let r = worker_file(
            State(s.clone()),
            node,
            Path(job.id.clone()),
            Query(WorkerFileQuery {
                path: "Raw/clip.mp4".into(),
            }),
            HeaderMap::new(),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let node = NodeSession {
            node: model::RenderNode {
                id: model::new_id(),
                name: "node".into(),
                disabled: false,
                disabled_at: 0,
                created_at: 0,
                last_seen: 0,
                internal: false,
                formats: vec![],
                formats_error: String::new(),
                formats_at: 0,
            },
        };
        let r = worker_file(
            State(s.clone()),
            node,
            Path(job.id.clone()),
            Query(WorkerFileQuery {
                path: "Raw/secret.mp4".into(),
            }),
            HeaderMap::new(),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);

        let node = NodeSession {
            node: model::RenderNode {
                id: model::new_id(),
                name: "node".into(),
                disabled: false,
                disabled_at: 0,
                created_at: 0,
                last_seen: 0,
                internal: false,
                formats: vec![],
                formats_error: String::new(),
                formats_at: 0,
            },
        };
        let done = worker_complete(
            State(s.clone()),
            node,
            Path(job.id.clone()),
            Query(FileQuery {
                path: String::new(),
                dl: false,
                done: true,
                client_id: String::new(),
                base: String::new(),
                start: None,
                end: None,
            }),
            Body::from(&b"\x00\x00\x00\x18ftypisomrest"[..]),
        )
        .await;
        assert_eq!(done.status(), StatusCode::OK);
        let out = s
            .db
            .file_ref(&p.id, "Exports/export.mp4")
            .await
            .unwrap()
            .unwrap();
        let finished = s.db.job_by_id(&job.id).await.unwrap();
        assert_eq!(finished.output_path, "Exports/export.mp4");
        assert_eq!(finished.output_id, out.rev);
    }

    #[tokio::test]
    async fn blob_responses_sandbox_content_and_reject_bad_ranges() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        s.blobs.put("x.bin", 4, &mut &b"test"[..]).await.unwrap();
        let mut headers = HeaderMap::new();
        headers.insert(header::RANGE, HeaderValue::from_static("bytes=99-100"));
        let r = serve_blob(&s, "x.bin", " report.bin", &headers, true, None).await;
        assert_eq!(r.status(), StatusCode::RANGE_NOT_SATISFIABLE);
        assert_eq!(r.headers()[header::CONTENT_RANGE], "bytes */4");

        let r = serve_blob(&s, "x.bin", "é report.bin", &HeaderMap::new(), true, None).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(r.headers()[header::CONTENT_SECURITY_POLICY], "sandbox");
        let cd = r.headers()[header::CONTENT_DISPOSITION].to_str().unwrap();
        assert!(cd.contains("filename*=UTF-8''"), "{cd}");
        assert!(cd.contains("%C3%A9"), "{cd}");
    }

    #[tokio::test]
    async fn quota_counts_logical_bytes_and_collects_only_unreferenced_objects() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let mut student = user(Role::Student);
        student.quota_bytes = 32;
        s.db.create_user(&student, "h").await.unwrap();
        let a = project(&student);
        let b = project(&student);
        s.db.create_project(&a).await.unwrap();
        s.db.create_project(&b).await.unwrap();
        put_clip(s.clone(), &student, &a, "Raw/clip.mp4").await;
        put_clip(s.clone(), &student, &b, "Raw/copy.mp4").await;
        assert_eq!(crate::cas::usage_project(&s, &a).await, 16);
        assert_eq!(crate::cas::usage_project(&s, &b).await, 16);

        let (q, h, body) = upload_req("Raw/other.mp4", b"\x00\x00\x00\x18ftypisomrest");
        let limited = upload_file(
            State(s.clone()),
            session(&student),
            Path(a.id.clone()),
            q,
            h,
            body,
        )
        .await;
        assert_eq!(limited.status(), StatusCode::PAYLOAD_TOO_LARGE);

        let f = s.db.file_ref(&a.id, "Raw/clip.mp4").await.unwrap().unwrap();
        let key = crate::cas::object_key(&f.hash);
        let removed =
            s.db.file_ref_delete_prefix(&a.id, "Raw/clip.mp4")
                .await
                .unwrap();
        assert_eq!(removed.len(), 1);
        assert_eq!(s.blobs.head(&key).await.unwrap(), 16);
        let removed =
            s.db.file_ref_delete_prefix(&b.id, "Raw/copy.mp4")
                .await
                .unwrap();
        assert_eq!(removed.len(), 1);
        let now = AppState::now();
        s.db.cas_mark_collecting(&f.hash, now - 400).await.unwrap();
        crate::cas::collect_garbage(&s).await;
        assert!(s.blobs.head(&key).await.is_err());
    }

    #[tokio::test]
    async fn legacy_media_backfills_and_instant_hits_are_owner_scoped() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let student = user(Role::Student);
        let other = user(Role::Student);
        let p = project(&student);
        let second = project(&student);
        let foreign = project(&other);
        for project in [&p, &second, &foreign] {
            s.db.create_project(project).await.unwrap();
        }
        let bytes = b"\x00\x00\x00\x18ftypisomrest";
        let legacy = format!("{}/Raw/clip.mp4", p.dir);
        s.blobs
            .put(&legacy, bytes.len() as u64, &mut &bytes[..])
            .await
            .unwrap();

        crate::cas::migrate_project(&s, &p).await.unwrap();
        let migrated = s.db.file_ref(&p.id, "Raw/clip.mp4").await.unwrap().unwrap();
        assert!(s.blobs.head(&legacy).await.is_err());
        assert_eq!(
            s.blobs
                .head(&crate::cas::object_key(&migrated.hash))
                .await
                .unwrap(),
            bytes.len() as u64
        );

        assert!(crate::cas::instant_reference(
            &s,
            &second,
            "Raw/copy.mp4",
            &migrated.hash,
            migrated.size,
            &student.id,
        )
        .await
        .unwrap());
        assert_eq!(
            s.db.cas_object(&migrated.hash).await.unwrap().unwrap().refs,
            2
        );
        assert!(!crate::cas::instant_reference(
            &s,
            &foreign,
            "Raw/copy.mp4",
            &migrated.hash,
            migrated.size,
            &other.id,
        )
        .await
        .unwrap());
        assert_eq!(
            s.db.cas_object(&migrated.hash).await.unwrap().unwrap().refs,
            2
        );
    }

    #[tokio::test]
    async fn new_students_land_in_unmanaged() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, teacher2, student, _classmate, _outsider) = school(&s);
        let unmanaged = student.class_id.clone();
        let account = |username: &str, class_id: &str| {
            Json(CreateAccountReq {
                username: username.into(),
                password: "password1".into(),
                name: "N".into(),
                role: "student".into(),
                student_id: String::new(),
                note: String::new(),
                class_id: class_id.into(),
            })
        };
        let r = create_account(State(s.clone()), session(&teacher), account("newst", "")).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(
            body_json(r).await["classId"],
            json!(unmanaged),
            "students default to the creator's unmanaged class"
        );
        let r = create_class(State(s.clone()), session(&teacher), class_req("Period 1")).await;
        let cid = body_json(r).await["id"].as_str().unwrap().to_string();
        let r = create_account(State(s.clone()), session(&teacher), account("newst2", &cid)).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(body_json(r).await["classId"], json!(cid));

        let mut staff = account("newt", &cid);
        staff.role = "teacher".into();
        let r = create_account(State(s.clone()), session(&teacher), staff).await;
        assert_eq!(r.status(), StatusCode::OK, "owner creates a co-teacher");
        let body = body_json(r).await;
        assert_eq!(
            body["classId"],
            json!(""),
            "co-teachers never become class members"
        );
        assert!(
            s.db.co_teaches(&cid, body["id"].as_str().unwrap())
                .await
                .unwrap(),
            "the new account co-teaches the class"
        );

        let r = list_class_teachers(State(s.clone()), session(&teacher), Path(cid.clone())).await;
        let list = body_json(r).await;
        assert_eq!(list.as_array().unwrap().len(), 1);

        let other = create_class(State(s.clone()), session(&teacher2), class_req("P2")).await;
        let cid2 = body_json(other).await["id"].as_str().unwrap().to_string();
        let mut staff = account("newt2", &cid2);
        staff.role = "teacher".into();
        let r = create_account(State(s.clone()), session(&teacher), staff).await;
        assert_eq!(
            r.status(),
            StatusCode::FORBIDDEN,
            "cannot seed co-teachers into a class owned by someone else"
        );

        let r = add_class_teacher(
            State(s.clone()),
            session(&teacher),
            Path(cid.clone()),
            Json(CoTeacherReq {
                username: "newt".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK, "existing staff can join too");

        let r = remove_class_teacher(
            State(s.clone()),
            session(&teacher2),
            Path((cid.clone(), "whatever".into())),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::FORBIDDEN,
            "only the main teacher manages co-teachers"
        );

        let r = remove_class_teacher(
            State(s.clone()),
            session(&teacher),
            Path((cid.clone(), "nope".into())),
        )
        .await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND);
    }

    #[tokio::test]
    async fn list_projects_includes_shared_and_student_projects() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, _teacher2, student, classmate, outsider) = school(&s);
        let mine = project(&teacher);
        let student_project = project(&student);
        let classmate_project = project(&classmate);
        let shared_project = project(&outsider);
        for p in [&mine, &student_project, &classmate_project, &shared_project] {
            s.db.create_project(p).await.unwrap();
        }
        let now = AppState::now();
        for (p, inviter, level) in [
            (&student_project, &student, "edit"),
            (&shared_project, &outsider, "view"),
        ] {
            s.db.share_upsert(&ProjectShare {
                id: model::new_id(),
                project_id: p.id.clone(),
                inviter_id: inviter.id.clone(),
                invitee_id: teacher.id.clone(),
                level: level.into(),
                status: "accepted".into(),
                created_at: now,
                responded_at: now,
            })
            .await
            .unwrap();
        }
        let text = body(list_projects(State(s.clone()), session(&teacher)).await).await;
        let v: Vec<serde_json::Value> = serde_json::from_str(&text).unwrap();
        assert_eq!(v.len(), 4);
        let get = |id: &str| v.iter().find(|p| p["id"] == json!(id)).unwrap();
        let own = get(&mine.id);
        assert_eq!(own["access"], json!("owner"));
        assert_eq!(own["relationship"], json!("own"));
        let student_row = get(&student_project.id);
        assert_eq!(student_row["access"], json!("edit"));
        assert_eq!(student_row["relationship"], json!("student"));
        assert_eq!(student_row["takeOver"], json!(true));
        assert_eq!(student_row["ownerName"], json!(student.display_name));
        let classmate_row = get(&classmate_project.id);
        assert_eq!(classmate_row["access"], json!("view"));
        assert_eq!(classmate_row["relationship"], json!("student"));
        assert_eq!(classmate_row["takeOver"], json!(true));
        let shared_row = get(&shared_project.id);
        assert_eq!(shared_row["access"], json!("view"));
        assert_eq!(shared_row["relationship"], json!("shared"));
        assert_eq!(shared_row["takeOver"], json!(false));
    }

    #[tokio::test]
    async fn owner_project_list_omits_unshared_student_projects() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (owner, _teacher, _teacher2, student, _classmate, outsider) = school(&s);
        let mine = project(&owner);
        let student_project = project(&student);
        let shared_project = project(&outsider);
        for p in [&mine, &student_project, &shared_project] {
            s.db.create_project(p).await.unwrap();
        }
        let now = AppState::now();
        s.db.share_upsert(&ProjectShare {
            id: model::new_id(),
            project_id: shared_project.id.clone(),
            inviter_id: outsider.id.clone(),
            invitee_id: owner.id.clone(),
            level: "view".into(),
            status: "accepted".into(),
            created_at: now,
            responded_at: now,
        })
        .await
        .unwrap();

        let text = body(list_projects(State(s.clone()), session(&owner)).await).await;
        let v: Vec<serde_json::Value> = serde_json::from_str(&text).unwrap();
        assert_eq!(v.len(), 2);
        assert!(v.iter().any(|p| p["id"] == json!(mine.id)));
        let shared_row = v
            .iter()
            .find(|p| p["id"] == json!(shared_project.id))
            .unwrap();
        assert_eq!(shared_row["relationship"], json!("shared"));
        assert!(!v.iter().any(|p| p["id"] == json!(student_project.id)));
    }

    #[tokio::test]
    async fn account_projects_lists_a_managed_users_projects() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, teacher2, student, _classmate, _outsider) = school(&s);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let r = account_projects(
            State(s.clone()),
            session(&teacher),
            Path(student.id.clone()),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let t = String::from_utf8_lossy(
            &axum::body::to_bytes(r.into_body(), usize::MAX)
                .await
                .unwrap(),
        )
        .to_string();
        let v: Vec<serde_json::Value> = serde_json::from_str(&t).unwrap();
        assert_eq!(v.len(), 1);
        assert_eq!(v[0]["id"], json!(p.id));
        assert_eq!(v[0]["access"], json!("view"));
        assert_eq!(v[0]["takeOver"], json!(true));

        for (who, target) in [
            (&student, &student),
            (&teacher2, &student),
            (&teacher, &teacher),
        ] {
            let r = account_projects(State(s.clone()), session(who), Path(target.id.clone())).await;
            assert_eq!(
                r.status(),
                StatusCode::FORBIDDEN,
                "{} cannot list {}'s projects",
                who.username,
                target.username
            );
        }
    }

    #[tokio::test]
    async fn higher_rank_cannot_alter_foreign_projects() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (owner, _teacher, _t2, student, _classmate, _outsider) = school(&s);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();

        let (q, h, b) = upload_req("Raw/clip.mp4", b"\x00\x00\x00\x18ftypisomrest");
        let r = upload_file(
            State(s.clone()),
            session(&owner),
            Path(p.id.clone()),
            q,
            h,
            b,
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN, "view only");
        let r = update_project(
            State(s.clone()),
            session(&owner),
            Path(p.id.clone()),
            patch_body(None),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = submit_project(
            State(s.clone()),
            session(&owner),
            Path(p.id.clone()),
            Json(SubmitProjectReq {
                export_path: "Exports/final.mp4".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = delete_project(State(s.clone()), session(&owner), Path(p.id.clone())).await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        assert!(s.db.project_by_id(&p.id).await.is_ok());

        // The owner can still read it and take it over explicitly.
        let (_p, level) = project_access(&s, &session(&owner), &p.id).await.unwrap();
        assert_eq!(level, "view");
        let r = take_over_project(State(s.clone()), session(&owner), Path(p.id.clone())).await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = delete_project(State(s.clone()), session(&owner), Path(p.id.clone())).await;
        assert_eq!(
            r.status(),
            StatusCode::OK,
            "yours to delete after take-over"
        );
    }

    #[tokio::test]
    async fn delete_account_route_requires_password_json() {
        use tower::ServiceExt;

        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, _t2, student, _classmate, _outsider) = school(&s);
        let pass_hash = auth::hash_password("password1").unwrap();
        s.db.set_password(&teacher.id, &pass_hash).await.unwrap();
        s.db.create_session(
            &model::token_hash("tok"),
            &teacher.id,
            "csrf",
            AppState::now() + 100,
            "",
            "",
        )
        .await
        .unwrap();
        let req = |body: Body| {
            axum::http::Request::builder()
                .method("DELETE")
                .uri(format!("/api/accounts/{}", student.id))
                .header("cookie", "wfm_session=tok")
                .header("x-csrf-token", "csrf")
                .header("content-type", "application/json")
                .body(body)
                .unwrap()
        };

        let missing = router(s.clone()).oneshot(req(Body::empty())).await.unwrap();
        assert_eq!(missing.status(), StatusCode::BAD_REQUEST);
        assert!(s.db.user_by_id(&student.id).await.is_ok());
        let confirmed = router(s.clone())
            .oneshot(req(Body::from(r#"{"password":"password1"}"#)))
            .await
            .unwrap();
        assert_eq!(confirmed.status(), StatusCode::OK);
        assert!(s.db.user_by_id(&student.id).await.is_err());
    }

    #[tokio::test]
    async fn delete_account_purges_projects_and_folders() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, _t2, student, _classmate, _outsider) = school(&s);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        s.db.create_folder(&Folder {
            id: model::new_id(),
            owner_id: student.id.clone(),
            name: "f".into(),
            parent_id: String::new(),
            created_at: AppState::now(),
        })
        .await
        .unwrap();
        let pass_hash = auth::hash_password("password1").unwrap();
        s.db.set_password(&teacher.id, &pass_hash).await.unwrap();
        let wrong = delete_account(
            State(s.clone()),
            session(&teacher),
            Path(student.id.clone()),
            Json(DeleteAccountReq {
                password: "wrongpass".into(),
            }),
        )
        .await;
        assert_eq!(wrong.status(), StatusCode::FORBIDDEN);
        assert!(s.db.user_by_id(&student.id).await.is_ok());
        let r = delete_account(
            State(s.clone()),
            session(&teacher),
            Path(student.id.clone()),
            Json(DeleteAccountReq {
                password: "password1".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s.db.project_by_id(&p.id).await.is_err());
        assert!(s.db.folders_by_owner(&student.id).await.unwrap().is_empty());
        assert!(s.db.user_by_id(&student.id).await.is_err());
    }

    #[tokio::test]
    async fn folder_order_is_per_owner() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let a = user(Role::Student);
        let b = user(Role::Student);
        let mut ids = vec![];
        for name in ["beta", "alpha"] {
            let r = create_folder(
                State(s.clone()),
                session(&a),
                Json(CreateFolderReq {
                    name: name.into(),
                    parent_id: String::new(),
                }),
            )
            .await;
            assert_eq!(r.status(), StatusCode::OK);
            ids.push(body_json(r).await["id"].as_str().unwrap().to_string());
        }
        let listed = body_json(list_folders(State(s.clone()), session(&a)).await).await;
        assert_eq!(listed[0]["name"], "beta");
        assert_eq!(listed[1]["name"], "alpha");
        let r = reorder_folders(
            State(s.clone()),
            session(&a),
            Json(FolderOrderReq {
                ids: vec!["nope".into(), ids[1].clone(), ids[0].clone()],
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let listed = body_json(list_folders(State(s.clone()), session(&a)).await).await;
        assert_eq!(listed[0]["id"], ids[1]);
        assert_eq!(listed[1]["id"], ids[0]);
        let r = create_folder(
            State(s.clone()),
            session(&b),
            Json(CreateFolderReq {
                name: "other".into(),
                parent_id: String::new(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let other = body_json(r).await["id"].as_str().unwrap().to_string();
        let r = reorder_folders(
            State(s.clone()),
            session(&a),
            Json(FolderOrderReq {
                ids: vec![other.clone()],
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let listed = body_json(list_folders(State(s.clone()), session(&a)).await).await;
        assert_eq!(listed[0]["id"], ids[1]);
        assert_eq!(listed[1]["id"], ids[0]);
        let listed = body_json(list_folders(State(s.clone()), session(&b)).await).await;
        assert_eq!(listed[0]["id"], other);
    }

    #[tokio::test]
    async fn nested_folders_validate_moves_and_delete_reparents() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let owner = user(Role::Student);
        let other = user(Role::Student);
        let make = |name: &str, parent: String| CreateFolderReq {
            name: name.into(),
            parent_id: parent,
        };

        let r = create_folder(
            State(s.clone()),
            session(&owner),
            Json(make("root", String::new())),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let root = body_json(r).await["id"].as_str().unwrap().to_string();
        let r = create_folder(
            State(s.clone()),
            session(&owner),
            Json(make("child", root.clone())),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let body = body_json(r).await;
        let child = body["id"].as_str().unwrap().to_string();
        assert_eq!(body["parentId"], root);
        let r = create_folder(
            State(s.clone()),
            session(&owner),
            Json(make("grand", child.clone())),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let grand = body_json(r).await["id"].as_str().unwrap().to_string();

        let r = create_folder(
            State(s.clone()),
            session(&other),
            Json(make("foreign", String::new())),
        )
        .await;
        let foreign = body_json(r).await["id"].as_str().unwrap().to_string();
        let r = create_folder(
            State(s.clone()),
            session(&owner),
            Json(make("bad", foreign)),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = create_folder(
            State(s.clone()),
            session(&owner),
            Json(make("bad", "missing".into())),
        )
        .await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND);

        let patch = |parent: Option<String>| UpdateFolderReq {
            name: None,
            parent_id: parent,
        };
        let r = update_folder(
            State(s.clone()),
            session(&owner),
            Path(root.clone()),
            Json(UpdateFolderReq {
                name: None,
                parent_id: None,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        let r = update_folder(
            State(s.clone()),
            session(&owner),
            Path(root.clone()),
            Json(patch(Some(root.clone()))),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        let r = update_folder(
            State(s.clone()),
            session(&owner),
            Path(root.clone()),
            Json(patch(Some(grand.clone()))),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);

        let r = update_folder(
            State(s.clone()),
            session(&owner),
            Path(grand.clone()),
            Json(patch(Some(root.clone()))),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(s.db.folder_by_id(&grand).await.unwrap().parent_id, root);
        let r = update_folder(
            State(s.clone()),
            session(&owner),
            Path(child.clone()),
            Json(UpdateFolderReq {
                name: Some("renamed".into()),
                parent_id: None,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(s.db.folder_by_id(&child).await.unwrap().name, "renamed");

        let mut outer = project(&owner);
        outer.folder_id = root.clone();
        let mut nested = project(&owner);
        nested.folder_id = grand.clone();
        s.db.create_project(&outer).await.unwrap();
        s.db.create_project(&nested).await.unwrap();
        let r = delete_folder(State(s.clone()), session(&owner), Path(root.clone())).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(s.db.folder_by_id(&child).await.unwrap().parent_id, "");
        assert_eq!(s.db.folder_by_id(&grand).await.unwrap().parent_id, "");
        assert_eq!(s.db.project_by_id(&outer.id).await.unwrap().folder_id, "");
        assert_eq!(
            s.db.project_by_id(&nested.id).await.unwrap().folder_id,
            grand
        );
    }

    #[tokio::test]
    async fn comment_delete_is_author_or_project_owner_only() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (owner, _teacher, _t2, student, _classmate, _outsider) = school(&s);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        s.db.comment_add("c1", &p.id, &student.id, "hi", "", AppState::now())
            .await
            .unwrap();
        let r = delete_comment(
            State(s.clone()),
            session(&owner),
            Path((p.id.clone(), "c1".into())),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = delete_comment(
            State(s.clone()),
            session(&student),
            Path((p.id.clone(), "c1".into())),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    fn assign_req(students: Vec<String>) -> Json<AssignReq> {
        Json(AssignReq {
            students,
            allow_withdraw: false,
            max_submissions: 1,
            due_at: 0,
            hidden: false,
            locked: false,
        })
    }

    #[tokio::test]
    async fn assign_copies_and_enforces_policies() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, _t2, student, classmate, _out) = school(&s);
        let p = project(&teacher);
        s.db.create_project(&p).await.unwrap();
        put_export(&s, &p, "Exports/final.mp4", b"video").await;

        let r = assign_project(
            State(s.clone()),
            session(&teacher),
            Path(p.id.clone()),
            assign_req(vec![
                student.id.clone(),
                classmate.id.clone(),
                student.id.clone(),
            ]),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let mine = s.db.assignments_for_student(&student.id).await.unwrap();
        assert_eq!(mine.len(), 1, "one copy per student");
        let copy = mine[0].copy.project_id.clone();
        let a = mine[0].assignment.clone();
        assert_eq!(mine[0].status, "draft");
        let cp = fetch_project(&s, &copy).await.unwrap();
        assert_eq!(cp.owner_id, student.id);

        // submissions view for the teacher
        let r = project_assignment(State(s.clone()), session(&teacher), Path(p.id.clone())).await;
        assert_eq!(r.status(), StatusCode::OK);
        let t = body(r).await;
        assert!(t.contains(&student.username) && t.contains(&classmate.username));

        // the student sees their own copy info; classmates do not see each other's
        let r = project_assignment(State(s.clone()), session(&student), Path(copy.clone())).await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = project_assignment(State(s.clone()), session(&classmate), Path(copy.clone())).await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND);

        // submit once, then the cap and withdraw rules bite
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(copy.clone()),
            Json(SubmitProjectReq {
                export_path: "Exports/final.mp4".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(copy.clone()),
            Json(SubmitProjectReq {
                export_path: "Exports/final.mp4".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN, "withdraw disabled");
        s.db.set_project_status(&copy, "draft", 0, "")
            .await
            .unwrap();
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(copy.clone()),
            Json(SubmitProjectReq {
                export_path: "Exports/final.mp4".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN, "submission cap reached");

        // allow withdraw again, submit + withdraw now works
        let r = update_assignment(
            State(s.clone()),
            session(&teacher),
            Path(a.id.clone()),
            Json(AssignmentPatch {
                allow_withdraw: Some(true),
                max_submissions: Some(0),
                due_at: None,
                hidden: None,
                locked: None,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(copy.clone()),
            Json(SubmitProjectReq {
                export_path: "Exports/final.mp4".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(copy.clone()),
            Json(SubmitProjectReq {
                export_path: "Exports/final.mp4".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK, "withdraw allowed now");

        // hidden: the copy vanishes for the student only
        let r = update_assignment(
            State(s.clone()),
            session(&teacher),
            Path(a.id.clone()),
            Json(AssignmentPatch {
                allow_withdraw: None,
                max_submissions: None,
                due_at: None,
                hidden: Some(true),
                locked: None,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = project_assignment(State(s.clone()), session(&student), Path(copy.clone())).await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND);
        let t = body(list_projects(State(s.clone()), session(&student)).await).await;
        assert!(!t.contains(&copy), "hidden copy stays out of the list");
        let r = project_assignment(State(s.clone()), session(&teacher), Path(p.id.clone())).await;
        assert_eq!(r.status(), StatusCode::OK, "staff still see hidden copies");

        // locked: submit and edit are refused
        let _ = update_assignment(
            State(s.clone()),
            session(&teacher),
            Path(a.id.clone()),
            Json(AssignmentPatch {
                allow_withdraw: None,
                max_submissions: None,
                due_at: None,
                hidden: Some(false),
                locked: Some(true),
            }),
        )
        .await;
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(copy.clone()),
            Json(SubmitProjectReq {
                export_path: "Exports/final.mp4".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN, "locked blocks submit");
        match edit_project(&s, &session(&student), &copy).await {
            Err(r) => assert_eq!(r.status(), StatusCode::FORBIDDEN),
            Ok(_) => panic!("locked edit should fail"),
        }

        // delete unlinks; the copy becomes an ordinary project
        let r = delete_assignment(State(s.clone()), session(&teacher), Path(a.id.clone())).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s.db.assignment_for_project(&copy).await.unwrap().is_none());
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(copy.clone()),
            Json(SubmitProjectReq {
                export_path: "Exports/final.mp4".into(),
            }),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::FORBIDDEN,
            "unlinked copies follow the submissions opt-in like any project"
        );
        let r = set_submit_allowed(
            State(s.clone()),
            session(&teacher),
            Path(copy.clone()),
            Json(SubmitAllowedReq { allowed: true }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK, "staff reopen submissions");
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(copy.clone()),
            Json(SubmitProjectReq {
                export_path: "Exports/final.mp4".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK, "opened project submits");
    }

    #[tokio::test]
    async fn assign_validates_targets_and_source() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, teacher2, student, classmate, outsider) = school(&s);
        let p = project(&teacher);
        s.db.create_project(&p).await.unwrap();
        let call = |u: &User, req: Json<AssignReq>| {
            assign_project(State(s.clone()), session(u), Path(p.id.clone()), req)
        };

        assert_eq!(
            call(&student, assign_req(vec![student.id.clone()]))
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            call(&teacher, assign_req(vec![])).await.status(),
            StatusCode::BAD_REQUEST
        );
        assert_eq!(
            call(&teacher, assign_req(vec![teacher2.id.clone()]))
                .await
                .status(),
            StatusCode::BAD_REQUEST,
            "non-student"
        );
        assert_eq!(
            call(&teacher, assign_req(vec![outsider.id.clone()]))
                .await
                .status(),
            StatusCode::NOT_FOUND,
            "invisible student"
        );
        assert_eq!(
            call(&teacher, assign_req(vec!["nope".into()]))
                .await
                .status(),
            StatusCode::NOT_FOUND
        );
        assert_eq!(
            call(&teacher, assign_req(vec![student.id.clone()]))
                .await
                .status(),
            StatusCode::OK
        );
        assert_eq!(
            call(&teacher, assign_req(vec![classmate.id.clone()]))
                .await
                .status(),
            StatusCode::CONFLICT,
            "one assignment per source"
        );

        let aid = s.db.assignment_for_source(&p.id).await.unwrap().id;
        let r = update_assignment(
            State(s.clone()),
            session(&teacher2),
            Path(aid.clone()),
            Json(AssignmentPatch {
                allow_withdraw: None,
                max_submissions: None,
                due_at: None,
                hidden: Some(true),
                locked: None,
            }),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::FORBIDDEN,
            "only the assigning teacher edits"
        );
        let r = my_assignments(State(s.clone()), session(&student)).await;
        assert_eq!(r.status(), StatusCode::OK);
        let t = body(r).await;
        assert!(t.contains(&student.id.as_str()) || t.contains("projectName"));
    }

    #[tokio::test]
    async fn notifications_delete_all_scopes_to_user() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let owner = user(Role::Student);
        let other = user(Role::Student);
        s.db.notify(&owner.id, "one", "{}", 1).await.unwrap();
        s.db.notify(&owner.id, "two", "{}", 2).await.unwrap();
        s.db.notify(&other.id, "other", "{}", 3).await.unwrap();

        let r = notifications_delete_all(State(s.clone()), session(&owner)).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s
            .db
            .notifications_for(&owner.id, 0, 10)
            .await
            .unwrap()
            .is_empty());
        assert_eq!(
            s.db.notifications_for(&other.id, 0, 10)
                .await
                .unwrap()
                .len(),
            1
        );
    }

    fn body(r: Response) -> impl std::future::Future<Output = String> {
        async move {
            String::from_utf8_lossy(
                &axum::body::to_bytes(r.into_body(), usize::MAX)
                    .await
                    .unwrap(),
            )
            .to_string()
        }
    }

    fn account_req(username: &str, role: &str) -> Json<CreateAccountReq> {
        Json(CreateAccountReq {
            username: username.into(),
            password: "password1".into(),
            name: "N".into(),
            role: role.into(),
            student_id: String::new(),
            note: String::new(),
            class_id: String::new(),
        })
    }

    #[tokio::test]
    async fn only_teachers_make_students_and_classes() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (owner, teacher, teacher2, student, _classmate, _outsider) = school(&s);
        let mut admin = user(Role::Admin);
        admin.created_by = owner.id.clone();
        admin.lineage = format!("/{}/", owner.id);
        s.db.create_user(&admin, "h").await.unwrap();
        let mut mod_u = user(Role::Mod);
        mod_u.created_by = admin.id.clone();
        mod_u.lineage = format!("/{}/{}/", owner.id, admin.id);
        s.db.create_user(&mod_u, "h").await.unwrap();

        let r = roles(session(&admin)).await;
        let j = r.0;
        assert!(
            !j["creatable"]
                .as_array()
                .unwrap()
                .contains(&json!("student")),
            "admin cannot offer student creation"
        );
        let r = roles(session(&teacher)).await;
        assert!(r.0["creatable"]
            .as_array()
            .unwrap()
            .contains(&json!("student")));

        let r = create_account(
            State(s.clone()),
            session(&admin),
            account_req("st1", "student"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = create_account(
            State(s.clone()),
            session(&admin),
            account_req("mod1", "mod"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK, "admins still make mods");
        let r = create_invite(
            State(s.clone()),
            session(&admin),
            Json(InviteReq {
                role: "student".into(),
                username: String::new(),
                name: String::new(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = create_class(State(s.clone()), session(&admin), class_req("A")).await;
        assert_eq!(
            r.status(),
            StatusCode::FORBIDDEN,
            "admins cannot make classes"
        );
        let r = create_class(State(s.clone()), session(&teacher), class_req("A")).await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = create_class(State(s.clone()), session(&teacher2), class_req("B")).await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = create_account(
            State(s.clone()),
            session(&mod_u),
            account_req("st2", "student"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = create_account(
            State(s.clone()),
            session(&student),
            account_req("st3", "student"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
    }

    #[tokio::test]
    async fn invites_hide_revoked_and_name_users() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, _teacher2, student, _classmate, _outsider) = school(&s);
        let inv = |username: &str| {
            Json(InviteReq {
                role: "student".into(),
                username: username.into(),
                name: String::new(),
            })
        };
        let r = create_invite(State(s.clone()), session(&teacher), inv("anew")).await;
        let j = body_json(r).await;
        let (code, i1) = (
            j["code"].as_str().unwrap().to_string(),
            j["invite"]["id"].as_str().unwrap().to_string(),
        );
        let r = create_invite(State(s.clone()), session(&teacher), inv("bnew")).await;
        let j = body_json(r).await;
        let hash2 = j["invite"]["codeHash"].as_str().unwrap_or("").to_string();

        let r = list_invites(State(s.clone()), session(&teacher)).await;
        assert_eq!(body_json(r).await.as_array().unwrap().len(), 2);
        let r = revoke_invite(State(s.clone()), session(&teacher), Path(i1)).await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = list_invites(State(s.clone()), session(&teacher)).await;
        let j = body_json(r).await;
        assert_eq!(j.as_array().unwrap().len(), 1, "revoked invites disappear");

        let h =
            s.db.invites_by_creator(&teacher.id)
                .await
                .unwrap()
                .remove(0)
                .code_hash;
        let hash = if hash2.is_empty() { h } else { hash2 };
        assert!(s
            .db
            .invite_use(&hash, &student.id, AppState::now())
            .await
            .unwrap());
        let r = list_invites(State(s.clone()), session(&teacher)).await;
        let j = body_json(r).await;
        assert_eq!(j[0]["usedByUsername"], json!(student.username));
        let _ = code;
    }

    #[tokio::test]
    async fn audit_wipe_is_owner_only() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (owner, teacher, _t2, _st, _cm, _out) = school(&s);
        s.audit("account", &teacher, "x", "y", "", &teacher.lineage)
            .await;
        let q = |scope: &str| {
            Query(AuditQuery {
                scope: scope.into(),
                limit: 200,
                offset: 0,
                action: String::new(),
                actor: String::new(),
                from: 0,
                to: 0,
            })
        };
        let r = wipe_audit(State(s.clone()), session(&teacher), q("account")).await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = wipe_audit(State(s.clone()), session(&owner), q("project")).await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = wipe_audit(State(s.clone()), session(&owner), q("account")).await;
        assert_eq!(r.status(), StatusCode::OK);
        let j = body_json(audit(State(s.clone()), session(&owner), q("account")).await).await;
        let list = j.as_array().unwrap();
        assert!(
            list.iter().all(|e| e["action"] == json!("audit_wipe")),
            "only the wipe record survives"
        );
    }

    #[tokio::test]
    async fn comments_thread_and_reparent() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, _t2, student, _cm, _out) = school(&s);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        let comment = |body: &str, parent: &str| {
            Json(CommentReq {
                body: body.into(),
                parent_id: parent.into(),
            })
        };
        let r = add_comment(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            comment("top", ""),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let j =
            body_json(list_comments(State(s.clone()), session(&student), Path(p.id.clone())).await)
                .await;
        let cid = j[0]["id"].as_str().unwrap().to_string();
        let r = add_comment(
            State(s.clone()),
            session(&teacher),
            Path(p.id.clone()),
            comment("reply", &cid),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = add_comment(
            State(s.clone()),
            session(&teacher),
            Path(p.id.clone()),
            comment("orphan", "missing"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND);
        let j =
            body_json(list_comments(State(s.clone()), session(&student), Path(p.id.clone())).await)
                .await;
        assert_eq!(j.as_array().unwrap().len(), 2);
        assert_eq!(j[1]["parentId"], json!(cid));
        let rid = j[1]["id"].as_str().unwrap().to_string();
        let r = add_comment(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            comment("nested", &rid),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = delete_comment(
            State(s.clone()),
            session(&student),
            Path((p.id.clone(), rid)),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let j =
            body_json(list_comments(State(s.clone()), session(&student), Path(p.id.clone())).await)
                .await;
        assert_eq!(
            j[1]["parentId"],
            json!(cid),
            "children move up to the deleted parent's slot"
        );
    }

    #[tokio::test]
    async fn project_comments_are_rate_limited() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, _teacher, _t2, student, _cm, _out) = school(&s);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        for i in 0..30 {
            let r = add_comment(
                State(s.clone()),
                session(&student),
                Path(p.id.clone()),
                Json(CommentReq {
                    body: format!("comment {i}"),
                    parent_id: String::new(),
                }),
            )
            .await;
            assert_eq!(r.status(), StatusCode::OK);
        }
        let r = add_comment(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(CommentReq {
                body: "too much".into(),
                parent_id: String::new(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::TOO_MANY_REQUESTS);
    }

    #[tokio::test]
    async fn announcements_are_rate_limited() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (owner, _teacher, _t2, _student, _cm, _out) = school(&s);
        for i in 0..4 {
            let r = create_announcement(
                State(s.clone()),
                session(&owner),
                Json(AnnounceReq {
                    title: Some(format!("title {i}")),
                    body: Some("body".into()),
                    comments_enabled: None,
                    reactions_enabled: None,
                }),
            )
            .await;
            assert_eq!(r.status(), StatusCode::OK);
        }
        let r = create_announcement(
            State(s.clone()),
            session(&owner),
            Json(AnnounceReq {
                title: Some("too much".into()),
                body: Some("body".into()),
                comments_enabled: None,
                reactions_enabled: None,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::TOO_MANY_REQUESTS);
    }

    #[tokio::test]
    async fn announcements_roles_toggles_and_moderation() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (owner, teacher, _t2, student, _cm, _out) = school(&s);
        let mut m = user(Role::Mod);
        m.created_by = owner.id.clone();
        m.lineage = format!("/{}/", owner.id);
        s.db.create_user(&m, "h").await.unwrap();
        let mk = |t: &str, b: &str| {
            Json(AnnounceReq {
                title: Some(t.into()),
                body: Some(b.into()),
                comments_enabled: None,
                reactions_enabled: None,
            })
        };
        let r = create_announcement(State(s.clone()), session(&teacher), mk("t", "b")).await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = create_announcement(State(s.clone()), session(&student), mk("t", "b")).await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = create_announcement(State(s.clone()), session(&owner), mk("", "b")).await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        let r =
            create_announcement(State(s.clone()), session(&owner), mk("Term dates", "body")).await;
        assert_eq!(r.status(), StatusCode::OK);
        let j = body_json(r).await;
        let aid = j["id"].as_str().unwrap().to_string();
        let list = body_json(
            list_announcements(
                State(s.clone()),
                session(&student),
                Query(PageQuery {
                    before: None,
                    limit: None,
                }),
            )
            .await,
        )
        .await;
        assert_eq!(list.as_array().unwrap().len(), 1);
        let notifs = s.db.notifications_for(&student.id, 0, 10).await.unwrap();
        assert!(notifs.iter().any(|n| n.kind == "announcement"));
        assert!(s
            .db
            .notifications_for(&owner.id, 0, 10)
            .await
            .unwrap()
            .iter()
            .all(|n| n.kind != "announcement"));

        let react = |e: &str| Json(ReactReq { emoji: e.into() });
        let r = react_announcement(
            State(s.clone()),
            session(&student),
            Path(aid.clone()),
            react("👍"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = react_announcement(
            State(s.clone()),
            session(&teacher),
            Path(aid.clone()),
            react("👍"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let list = body_json(
            list_announcements(
                State(s.clone()),
                session(&student),
                Query(PageQuery {
                    before: None,
                    limit: None,
                }),
            )
            .await,
        )
        .await;
        assert_eq!(list[0]["reactions"][0]["count"], json!(2));
        assert_eq!(list[0]["reactions"][0]["mine"], json!(true));
        let r = react_announcement(
            State(s.clone()),
            session(&student),
            Path(aid.clone()),
            react("👍"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = react_announcement(
            State(s.clone()),
            session(&student),
            Path(aid.clone()),
            react("a really long emoji that nobody would use"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);

        let comment = |b: &str| {
            Json(CommentReq {
                body: b.into(),
                parent_id: String::new(),
            })
        };
        let r = add_ann_comment(
            State(s.clone()),
            session(&student),
            Path(aid.clone()),
            comment("first"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let cj = body_json(r).await;
        let cid = cj["id"].as_str().unwrap().to_string();
        let cs = body_json(
            list_ann_comments(
                State(s.clone()),
                session(&student),
                Path(aid.clone()),
                Query(PageQuery {
                    before: None,
                    limit: None,
                }),
            )
            .await,
        )
        .await;
        assert_eq!(cs.as_array().unwrap().len(), 1);
        let r = edit_ann_comment(
            State(s.clone()),
            session(&teacher),
            Path((aid.clone(), cid.clone())),
            comment("not mine"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND);
        let r = edit_ann_comment(
            State(s.clone()),
            session(&student),
            Path((aid.clone(), cid.clone())),
            comment("edited"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);

        let r = update_announcement(
            State(s.clone()),
            session(&teacher),
            Path(aid.clone()),
            mk("x", "y"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = update_announcement(
            State(s.clone()),
            session(&m),
            Path(aid.clone()),
            Json(AnnounceReq {
                title: None,
                body: None,
                comments_enabled: Some(false),
                reactions_enabled: Some(false),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = add_ann_comment(
            State(s.clone()),
            session(&student),
            Path(aid.clone()),
            comment("blocked"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = react_announcement(
            State(s.clone()),
            session(&student),
            Path(aid.clone()),
            react("🎉"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let cs = body_json(
            list_ann_comments(
                State(s.clone()),
                session(&student),
                Path(aid.clone()),
                Query(PageQuery {
                    before: None,
                    limit: None,
                }),
            )
            .await,
        )
        .await;
        assert_eq!(cs.as_array().unwrap().len(), 1);

        let r = delete_ann_comment(
            State(s.clone()),
            session(&teacher),
            Path((aid.clone(), cid.clone())),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = delete_ann_comment(
            State(s.clone()),
            session(&m),
            Path((aid.clone(), cid.clone())),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = delete_announcement(State(s.clone()), session(&m), Path(aid.clone())).await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn submit_stays_closed_until_staff_open_it() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, _t2, student, _cm, _out) = school(&s);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_export(&s, &p, "Exports/final.mp4", b"video").await;
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(SubmitProjectReq {
                export_path: "Exports/final.mp4".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN, "closed by default");
        let r = set_submit_allowed(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(SubmitAllowedReq { allowed: true }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN, "students cannot open it");
        let r = set_submit_allowed(
            State(s.clone()),
            session(&teacher),
            Path(p.id.clone()),
            Json(SubmitAllowedReq { allowed: true }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(SubmitProjectReq {
                export_path: "Exports/final.mp4".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn final_cut_and_review_inboxes_follow_teachers() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (_owner, teacher, teacher2, student, _cm, outsider) = school(&s);
        let p = project(&student);
        s.db.create_project(&p).await.unwrap();
        put_export(&s, &p, "Exports/final.mp4", b"video").await;
        let final_req = |path: &str| {
            Json(FinalCutReq {
                export_path: path.into(),
            })
        };
        let r = final_cut_project(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            final_req(""),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::BAD_REQUEST,
            "managed students choose an export"
        );
        let r = final_cut_project(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            final_req("Raw/final.mp4"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        let r = final_cut_project(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            final_req("Exports/missing.mp4"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::NOT_FOUND);
        let r = final_cut_project(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            final_req("Exports/final.mp4"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(
            s.db.project_by_id(&p.id).await.unwrap().final_state,
            "final"
        );
        let r = review_final_cut(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            Json(FinalReviewReq {
                status: "approved".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = final_cut_review(State(s.clone()), session(&teacher2)).await;
        assert!(
            !body(r).await.contains(&p.id),
            "unrelated teachers do not see it"
        );
        let r = final_cut_review(State(s.clone()), session(&teacher)).await;
        let text = body(r).await;
        assert!(text.contains(&p.id) && text.contains("Exports/final.mp4"));
        let r = review_final_cut(
            State(s.clone()),
            session(&teacher),
            Path(p.id.clone()),
            Json(FinalReviewReq {
                status: "approved".into(),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(
            s.db.project_by_id(&p.id).await.unwrap().final_state,
            "approved"
        );
        let r = final_cut_project(
            State(s.clone()),
            session(&student),
            Path(p.id.clone()),
            final_req("Exports/final.mp4"),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::FORBIDDEN,
            "approved cuts are locked"
        );

        let solo = user(Role::Student);
        s.db.create_user(&solo, "h").await.unwrap();
        let sp = project(&solo);
        s.db.create_project(&sp).await.unwrap();
        let r = final_cut_project(
            State(s.clone()),
            session(&solo),
            Path(sp.id.clone()),
            final_req(""),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::OK,
            "teacherless accounts keep it personal"
        );
        let r = final_cut_review(State(s.clone()), session(&teacher)).await;
        assert!(!body(r).await.contains(&sp.id));

        let assignment_source = project(&teacher);
        s.db.create_project(&assignment_source).await.unwrap();
        put_export(&s, &assignment_source, "Exports/final.mp4", b"video").await;
        let r = assign_project(
            State(s.clone()),
            session(&teacher),
            Path(assignment_source.id.clone()),
            assign_req(vec![student.id.clone(), outsider.id.clone()]),
        )
        .await;
        assert_eq!(
            r.status(),
            StatusCode::NOT_FOUND,
            "teacher cannot assign the outsider"
        );
        let r = assign_project(
            State(s.clone()),
            session(&teacher),
            Path(assignment_source.id.clone()),
            assign_req(vec![student.id.clone()]),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let copy = s.db.assignments_for_student(&student.id).await.unwrap()[0]
            .copy
            .project_id
            .clone();
        let submit_req = |path: &str| {
            Json(SubmitProjectReq {
                export_path: path.into(),
            })
        };
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(copy.clone()),
            submit_req(""),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        let r = submit_project(
            State(s.clone()),
            session(&student),
            Path(copy.clone()),
            submit_req("Exports/final.mp4"),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = turned_in_review(State(s.clone()), session(&teacher)).await;
        let text = body(r).await;
        assert!(text.contains(&copy) && text.contains("Exports/final.mp4"));
        let r = turned_in_review(State(s.clone()), session(&teacher2)).await;
        assert!(!body(r).await.contains(&copy));
    }

    #[tokio::test]
    async fn storage_stats_is_admin_only() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let (owner, teacher, _t2, student, _cm, _out) = school(&s);
        let r = storage_stats(State(s.clone()), session(&student)).await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = storage_stats(State(s.clone()), session(&teacher)).await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let r = storage_stats(State(s.clone()), session(&owner)).await;
        assert_eq!(r.status(), StatusCode::OK);
        let j = body_json(r).await;
        assert!(j["pools"].as_array().unwrap().len() == 2);
        assert!(j["users"].as_array().is_some());
    }

    fn settings_body(enforce: Option<bool>) -> Json<SettingsReq> {
        Json(SettingsReq {
            trusted_proxies: "10.0.0.0/8".into(),
            backup_count: None,
            enforce_https: enforce,
            storage_gate_mode: None,
            storage_gate_value: None,
            storage_quota_gb: None,
            allow_outdated_clients: None,
            allow_outdated_web_clients: None,
            allow_outdated_desktop_clients: None,
            allow_outdated_mobile_clients: None,
            proxy_jobs: None,
            proxy_policy: None,
            server_logs: None,
            videos_enabled: None,
            pages: None,
        })
    }

    #[tokio::test]
    async fn enforce_https_needs_trusted_proxies() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let owner = user(Role::Owner);

        let r = put_settings(
            State(s.clone()),
            session(&owner),
            Json(SettingsReq {
                trusted_proxies: "".into(),
                backup_count: None,
                enforce_https: Some(true),
                storage_gate_mode: None,
                storage_gate_value: None,
                storage_quota_gb: None,
                allow_outdated_clients: None,
                allow_outdated_web_clients: None,
                allow_outdated_desktop_clients: None,
                allow_outdated_mobile_clients: None,
                proxy_jobs: None,
                proxy_policy: None,
                server_logs: None,
                videos_enabled: None,
                pages: None,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);
        assert!(!s.enforce_https());
        assert_eq!(s.db.setting_get("enforce_https").await.unwrap(), None);

        let r = put_settings(
            State(s.clone()),
            session(&owner),
            Json(SettingsReq {
                trusted_proxies: "".into(),
                backup_count: None,
                enforce_https: Some(false),
                storage_gate_mode: None,
                storage_gate_value: None,
                storage_quota_gb: None,
                allow_outdated_clients: None,
                allow_outdated_web_clients: None,
                allow_outdated_desktop_clients: None,
                allow_outdated_mobile_clients: None,
                proxy_jobs: None,
                proxy_policy: None,
                server_logs: None,
                videos_enabled: None,
                pages: None,
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn enforce_https_setting_roundtrip() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let owner = user(Role::Owner);
        let teacher = user(Role::Teacher);

        let r = get_settings(State(s.clone()), session(&teacher)).await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);

        let r = put_settings(State(s.clone()), session(&owner), settings_body(Some(true))).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s.enforce_https());
        assert!(s.cookies_secure());
        assert_eq!(
            s.db.setting_get("enforce_https").await.unwrap().as_deref(),
            Some("true")
        );
        let v = body_json(get_settings(State(s.clone()), session(&owner)).await).await;
        assert_eq!(v["enforceHttps"], json!(true));
        assert_eq!(v["enforceHttpsLocked"], json!(false));

        let r = put_settings(
            State(s.clone()),
            session(&owner),
            settings_body(Some(false)),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(!s.enforce_https());
        assert!(!s.cookies_secure());
    }

    #[tokio::test]
    async fn enforce_https_flag_pins_the_setting() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut s = state(&dir);
        Arc::get_mut(&mut s).unwrap().cfg.enforce_https = Some(true);
        s.enforce_https
            .store(true, std::sync::atomic::Ordering::Relaxed);
        let owner = user(Role::Owner);

        let r = put_settings(
            State(s.clone()),
            session(&owner),
            settings_body(Some(false)),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
        assert!(s.enforce_https());
        assert_eq!(s.db.setting_get("enforce_https").await.unwrap(), None);
        let v = body_json(get_settings(State(s.clone()), session(&owner)).await).await;
        assert_eq!(v["enforceHttps"], json!(true));
        assert_eq!(v["enforceHttpsLocked"], json!(true));
    }

    #[tokio::test]
    async fn videos_enabled_setting_roundtrip() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let owner = user(Role::Owner);
        let teacher = user(Role::Teacher);
        let student = user(Role::Student);

        let v = body_json(version(State(s.clone())).await.into_response()).await;
        assert_eq!(v["videosEnabled"], json!(true));
        let v = body_json(get_settings(State(s.clone()), session(&owner)).await).await;
        assert_eq!(v["videosEnabled"], json!(true));

        let mut body = settings_body(None);
        body.videos_enabled = Some(false);
        let r = put_settings(State(s.clone()), session(&teacher), body).await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);
        let mut body = settings_body(None);
        body.videos_enabled = Some(false);
        let r = put_settings(State(s.clone()), session(&owner), body).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(
            s.db.setting_get("videos_enabled").await.unwrap().as_deref(),
            Some("false")
        );
        let v = body_json(version(State(s.clone())).await.into_response()).await;
        assert_eq!(v["videosEnabled"], json!(false));
        let v = body_json(get_settings(State(s.clone()), session(&owner)).await).await;
        assert_eq!(v["videosEnabled"], json!(false));
        let r = list_videos(
            State(s.clone()),
            session(&student),
            Query(ListVideosQuery {
                search: String::new(),
                offset: 0,
                limit: Some(10),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);

        let mut body = settings_body(None);
        body.videos_enabled = Some(true);
        let r = put_settings(State(s.clone()), session(&owner), body).await;
        assert_eq!(r.status(), StatusCode::OK);
        let r = list_videos(
            State(s.clone()),
            session(&student),
            Query(ListVideosQuery {
                search: String::new(),
                offset: 0,
                limit: Some(10),
            }),
        )
        .await;
        assert_eq!(r.status(), StatusCode::OK);
    }

    #[tokio::test]
    async fn owner_can_disable_pages() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let owner = user(Role::Owner);
        let teacher = user(Role::Teacher);
        let student = user(Role::Student);

        let v = body_json(version(State(s.clone())).await.into_response()).await;
        for page in PAGE_IDS {
            assert_eq!(v["pages"][page], json!(true));
        }
        let v = body_json(get_settings(State(s.clone()), session(&owner)).await).await;
        assert_eq!(v["pages"]["downloads"], json!(true));

        let parsed: SettingsReq = serde_json::from_str(
            r#"{"trustedProxies":"10.0.0.0/8","pages":{"projects":false}}"#,
        )
        .unwrap();
        let r = put_settings(State(s.clone()), session(&owner), Json(parsed)).await;
        assert_eq!(r.status(), StatusCode::BAD_REQUEST);

        let mut off = std::collections::BTreeMap::new();
        for page in PAGE_IDS {
            off.insert((*page).to_string(), false);
        }
        let mut body = settings_body(None);
        body.pages = Some(off.clone());
        let r = put_settings(State(s.clone()), session(&teacher), body).await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);

        let mut body = settings_body(None);
        body.pages = Some(off);
        let r = put_settings(State(s.clone()), session(&owner), body).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(
            s.db.setting_get("page_home").await.unwrap().as_deref(),
            Some("false")
        );
        assert_eq!(
            s.db.setting_get("videos_enabled").await.unwrap().as_deref(),
            Some("false")
        );
        let v = body_json(version(State(s.clone())).await.into_response()).await;
        assert_eq!(v["pages"]["home"], json!(false));
        assert_eq!(v["videosEnabled"], json!(false));

        let ann = AnnounceReq {
            title: None,
            body: None,
            comments_enabled: None,
            reactions_enabled: None,
        };
        let comment = CommentReq {
            body: "hi".into(),
            parent_id: String::new(),
        };
        assert_eq!(
            list_my_shares(State(s.clone()), session(&student)).await.status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            accept_share(State(s.clone()), session(&student), Path("x".into()))
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            decline_share(State(s.clone()), session(&student), Path("x".into()))
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            delete_share_leave(State(s.clone()), session(&student), Path("x".into()))
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            list_announcements(
                State(s.clone()),
                session(&student),
                Query(PageQuery {
                    before: None,
                    limit: None,
                }),
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            create_announcement(State(s.clone()), session(&owner), Json(ann))
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            update_announcement(
                State(s.clone()),
                session(&owner),
                Path("a".into()),
                Json(AnnounceReq {
                    title: None,
                    body: None,
                    comments_enabled: None,
                    reactions_enabled: None,
                }),
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            delete_announcement(State(s.clone()), session(&owner), Path("a".into()))
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            react_announcement(
                State(s.clone()),
                session(&student),
                Path("a".into()),
                Json(ReactReq { emoji: "ok".into() }),
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            list_ann_comments(
                State(s.clone()),
                session(&student),
                Path("a".into()),
                Query(PageQuery {
                    before: None,
                    limit: None,
                }),
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            add_ann_comment(
                State(s.clone()),
                session(&student),
                Path("a".into()),
                Json(comment),
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            edit_ann_comment(
                State(s.clone()),
                session(&student),
                Path(("a".into(), "c".into())),
                Json(CommentReq {
                    body: "hi".into(),
                    parent_id: String::new(),
                }),
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            delete_ann_comment(
                State(s.clone()),
                session(&student),
                Path(("a".into(), "c".into())),
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            turned_in_review(State(s.clone()), session(&teacher))
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            final_cut_review(State(s.clone()), session(&teacher))
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            get_logs(
                State(s.clone()),
                session(&owner),
                Query(LogsQuery {
                    level: None,
                    after: None,
                }),
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            downloads(State(s.clone()), session(&student)).await.status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            list_videos(
                State(s.clone()),
                session(&student),
                Query(ListVideosQuery {
                    search: String::new(),
                    offset: 0,
                    limit: Some(10),
                }),
            )
            .await
            .status(),
            StatusCode::FORBIDDEN
        );

        let parsed: SettingsReq = serde_json::from_str(
            r#"{"trustedProxies":"10.0.0.0/8","pages":{"shared":true,"announcements":true,"review":true,"logs":true,"downloads":true,"videos":true}}"#,
        )
        .unwrap();
        let r = put_settings(State(s.clone()), session(&owner), Json(parsed)).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(
            list_my_shares(State(s.clone()), session(&student)).await.status(),
            StatusCode::OK
        );
        assert_eq!(
            s.db.setting_get("page_home").await.unwrap().as_deref(),
            Some("false")
        );
        assert_eq!(
            s.db.setting_get("page_manage").await.unwrap().as_deref(),
            Some("false")
        );
        let v = body_json(get_settings(State(s.clone()), session(&owner)).await).await;
        assert_eq!(v["pages"]["home"], json!(false));
        assert_eq!(v["pages"]["shared"], json!(true));
        assert_eq!(v["videosEnabled"], json!(true));
    }

    #[tokio::test]
    async fn allow_outdated_clients_roundtrip() {
        let dir = std::env::temp_dir().join(format!("wfm-api-{}", model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let s = state(&dir);
        let owner = user(Role::Owner);
        let teacher = user(Role::Teacher);

        let v = body_json(version(State(s.clone())).await.into_response()).await;
        assert_eq!(v["allowOutdatedWebClients"], json!(false));
        assert_eq!(v["allowOutdatedDesktopClients"], json!(false));
        assert_eq!(v["allowOutdatedMobileClients"], json!(true));
        assert_eq!(v["allowOutdatedClients"], json!(false));
        let v = body_json(get_settings(State(s.clone()), session(&owner)).await).await;
        assert_eq!(v["allowOutdatedWebClients"], json!(false));
        assert_eq!(v["allowOutdatedDesktopClients"], json!(false));
        assert_eq!(v["allowOutdatedMobileClients"], json!(true));

        let mut body = settings_body(None);
        body.allow_outdated_web_clients = Some(true);
        let r = put_settings(State(s.clone()), session(&teacher), body).await;
        assert_eq!(r.status(), StatusCode::FORBIDDEN);

        let mut body = settings_body(None);
        body.allow_outdated_web_clients = Some(true);
        let r = put_settings(State(s.clone()), session(&owner), body).await;
        assert_eq!(r.status(), StatusCode::OK);
        assert_eq!(
            s.db.setting_get("allow_outdated_web_clients")
                .await
                .unwrap()
                .as_deref(),
            Some("true")
        );
        assert_eq!(
            s.db.setting_get("allow_outdated_desktop_clients")
                .await
                .unwrap(),
            None
        );
        assert_eq!(
            s.db.setting_get("allow_outdated_mobile_clients")
                .await
                .unwrap(),
            None
        );
        let v = body_json(version(State(s.clone())).await.into_response()).await;
        assert_eq!(v["allowOutdatedWebClients"], json!(true));
        assert_eq!(v["allowOutdatedDesktopClients"], json!(false));
        assert_eq!(v["allowOutdatedMobileClients"], json!(true));
        assert_eq!(v["allowOutdatedClients"], json!(false));

        let mut body = settings_body(None);
        body.allow_outdated_desktop_clients = Some(true);
        body.allow_outdated_mobile_clients = Some(false);
        let r = put_settings(State(s.clone()), session(&owner), body).await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(get_settings(State(s.clone()), session(&owner)).await).await;
        assert_eq!(v["allowOutdatedWebClients"], json!(true));
        assert_eq!(v["allowOutdatedDesktopClients"], json!(true));
        assert_eq!(v["allowOutdatedMobileClients"], json!(false));
        let v = body_json(version(State(s.clone())).await.into_response()).await;
        assert_eq!(v["allowOutdatedWebClients"], json!(true));
        assert_eq!(v["allowOutdatedDesktopClients"], json!(true));
        assert_eq!(v["allowOutdatedMobileClients"], json!(false));
        assert_eq!(v["allowOutdatedClients"], json!(false));

        let mut body = settings_body(None);
        body.allow_outdated_clients = Some(true);
        let r = put_settings(State(s.clone()), session(&owner), body).await;
        assert_eq!(r.status(), StatusCode::OK);
        let v = body_json(version(State(s.clone())).await.into_response()).await;
        assert_eq!(v["allowOutdatedWebClients"], json!(true));
        assert_eq!(v["allowOutdatedDesktopClients"], json!(true));
        assert_eq!(v["allowOutdatedMobileClients"], json!(true));
        assert_eq!(v["allowOutdatedClients"], json!(true));
    }
}

// ---------- locks ----------

#[derive(Deserialize)]
struct LockReq {
    kind: String,
    #[serde(rename = "clientId")]
    client_id: String,
    #[serde(default)]
    force: bool,
}

async fn lock_acquire(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<LockReq>,
) -> Response {
    let _p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let kind = match req.kind.as_str() {
        _ if lock_kind(&req.kind) => req.kind.clone(),
        _ => return err(StatusCode::BAD_REQUEST, "bad lock kind"),
    };
    if req.client_id.is_empty() || req.client_id.len() > 64 {
        return err(StatusCode::BAD_REQUEST, "bad clientId");
    }
    let now = AppState::now();
    if matches!(kind.as_str(), "edit" | "docs") {
        if let Ok(render_lock) = s.db.lock_get(&id, "render").await {
            if render_lock.expires_at > now {
                return err(StatusCode::CONFLICT, "export in progress");
            }
        }
    }
    match s
        .db
        .lock_acquire(
            &id,
            &kind,
            &req.client_id,
            &session.user.username,
            now + s.cfg.lock_ttl,
            now,
            req.force,
        )
        .await
    {
        Ok(LockOutcome::Acquired(l)) => Json(json!({"acquired": true, "lock": l})).into_response(),
        Ok(LockOutcome::Held(l)) => (
            StatusCode::CONFLICT,
            Json(json!({"acquired": false, "lock": l})),
        )
            .into_response(),
        Err(e) => db_resp(e),
    }
}

async fn lock_heartbeat(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<LockReq>,
) -> Response {
    let _p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    match s
        .db
        .lock_heartbeat(
            &id,
            &req.kind,
            &req.client_id,
            AppState::now() + s.cfg.lock_ttl,
        )
        .await
    {
        Ok(true) => Json(json!({"ok": true})).into_response(),
        Ok(false) => err(StatusCode::CONFLICT, "lock lost"),
        Err(e) => db_resp(e),
    }
}

/// Lock kinds each app mutexes independently: FilmCraft edits under `"edit"`, renders under
/// `"render"`, ScriptCraft under `"script"`, DeckCraft under `"deck"`; `"docs"` stays accepted for
/// pre-split clients until they are gone.
fn lock_kind(kind: &str) -> bool {
    matches!(kind, "edit" | "render" | "docs" | "script" | "deck")
}

#[derive(Deserialize)]
struct LockDelQuery {
    kind: String,
    #[serde(rename = "clientId")]
    client_id: String,
}

async fn lock_release(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Query(q): Query<LockDelQuery>,
) -> Response {
    let _p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let _ = s.db.lock_release(&id, &q.kind, &q.client_id).await;
    Json(json!({"ok": true})).into_response()
}

// ---------- YouTube uploads ----------

fn provider_service(kind: &str) -> Result<&'static dyn crate::provider::ProviderService, Response> {
    crate::provider::service(kind).ok_or_else(|| err(StatusCode::NOT_FOUND, "unknown provider"))
}

async fn provider_status_response(s: &AppState, user_id: &str, kind: &str) -> Response {
    let service = match provider_service(kind) {
        Ok(service) => service,
        Err(response) => return response,
    };
    match s.db.provider_accounts_for(user_id, kind).await {
        Ok(accounts) => {
            let first = accounts.first();
            Json(json!({
                "provider": kind,
                "configured": service.configured(&s.cfg),
                "connected": !accounts.is_empty(),
                "accountId": first.map(|a| a.id.as_str()).unwrap_or(""),
                "channelId": first.map(|a| a.external_id.as_str()).unwrap_or(""),
                "channelTitle": first.map(|a| a.external_title.as_str()).unwrap_or(""),
                "connectedAt": first.map(|a| a.connected_at).unwrap_or(0),
                "accounts": accounts,
            }))
            .into_response()
        }
        Err(e) => db_resp(e),
    }
}

async fn provider_status(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(kind): Path<String>,
) -> Response {
    provider_status_response(&s, &session.user.id, &kind).await
}

async fn provider_refresh(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(kind): Path<String>,
) -> Response {
    if let Err(response) = provider_service(&kind) {
        return response;
    }
    if kind == crate::youtube::KIND {
        let _ = crate::youtube::refresh_profiles(&s, &session.user.id).await;
    }
    provider_status_response(&s, &session.user.id, &kind).await
}

async fn youtube_connection(State(s): State<Arc<AppState>>, session: Session) -> Response {
    provider_status_response(&s, &session.user.id, crate::youtube::KIND).await
}

async fn provider_connect_response(
    s: &AppState,
    session: &Session,
    kind: &str,
    headers: &HeaderMap,
) -> Response {
    let service = match provider_service(kind) {
        Ok(service) => service,
        Err(response) => return response,
    };
    if !service.configured(&s.cfg) {
        return err(
            StatusCode::SERVICE_UNAVAILABLE,
            "provider uploads are not configured",
        );
    }
    let now = AppState::now();
    let oauth_state = model::new_token();
    {
        let mut states = s.provider_states.lock().unwrap();
        states.retain(|_, (_, _, expires)| *expires > now);
        states.insert(
            oauth_state.clone(),
            (session.user.id.clone(), service.kind().into(), now + 600),
        );
    }
    let redirect = service.redirect_uri(&s.cfg, headers);
    Redirect::temporary(&service.auth_url(&s.cfg, &oauth_state, &redirect)).into_response()
}

async fn provider_connect(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(kind): Path<String>,
    headers: HeaderMap,
) -> Response {
    provider_connect_response(&s, &session, &kind, &headers).await
}

async fn youtube_connect(
    State(s): State<Arc<AppState>>,
    session: Session,
    headers: HeaderMap,
) -> Response {
    provider_connect_response(&s, &session, crate::youtube::KIND, &headers).await
}

#[derive(Deserialize)]
struct YouTubeCallbackQuery {
    #[serde(default)]
    code: String,
    #[serde(default)]
    state: String,
    #[serde(default)]
    error: String,
}

async fn provider_callback_response(
    s: &Arc<AppState>,
    session: &Session,
    kind: &str,
    headers: &HeaderMap,
    q: YouTubeCallbackQuery,
) -> Response {
    if !q.error.is_empty() {
        return Redirect::to("/app/settings").into_response();
    }
    let service = match provider_service(kind) {
        Ok(service) => service,
        Err(response) => return response,
    };
    let now = AppState::now();
    let valid = {
        let mut states = s.provider_states.lock().unwrap();
        states.retain(|_, (_, _, expires)| *expires > now);
        states
            .remove(&q.state)
            .map(|(uid, provider, _)| uid == session.user.id && provider == kind)
            .unwrap_or(false)
    };
    if !valid || q.code.is_empty() {
        return err(StatusCode::BAD_REQUEST, "bad OAuth state");
    }
    let redirect = service.redirect_uri(&s.cfg, headers);
    match service
        .complete_oauth(s, &session.user.id, &q.code, &redirect)
        .await
    {
        Ok(account) => {
            let action = format!("{kind}_connected");
            s.audit(
                "account",
                &session.user,
                &action,
                &session.user.username,
                &account.external_title,
                "",
            )
            .await;
            Redirect::to("/app/settings").into_response()
        }
        Err(e) => {
            let action = format!("{kind}_connect_failed");
            s.audit(
                "account",
                &session.user,
                &action,
                &session.user.username,
                e.0,
                "",
            )
            .await;
            Redirect::to("/app/settings").into_response()
        }
    }
}

async fn provider_callback(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(kind): Path<String>,
    headers: HeaderMap,
    Query(q): Query<YouTubeCallbackQuery>,
) -> Response {
    provider_callback_response(&s, &session, &kind, &headers, q).await
}

async fn youtube_callback(
    State(s): State<Arc<AppState>>,
    session: Session,
    headers: HeaderMap,
    Query(q): Query<YouTubeCallbackQuery>,
) -> Response {
    provider_callback_response(&s, &session, crate::youtube::KIND, &headers, q).await
}

async fn disconnect_account_record(
    s: &AppState,
    session: &Session,
    kind: &str,
    account: model::ProviderAccount,
) -> Response {
    let service = match provider_service(kind) {
        Ok(service) => service,
        Err(response) => return response,
    };
    service.revoke(&s.cfg, &account).await;
    if let Err(e) = s.db.provider_account_delete(&account.id).await {
        return db_resp(e);
    }
    let action = format!("{kind}_disconnected");
    s.audit(
        "account",
        &session.user,
        &action,
        &session.user.username,
        &account.external_title,
        "",
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

async fn provider_disconnect_account(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path((kind, account_id)): Path<(String, String)>,
) -> Response {
    if let Err(response) = provider_service(&kind) {
        return response;
    }
    let account = match s.db.provider_account_by_id(&account_id).await {
        Ok(account) => account,
        Err(DbError::NotFound) => return err(StatusCode::NOT_FOUND, "account not found"),
        Err(e) => return db_resp(e),
    };
    if account.user_id != session.user.id || account.provider != kind {
        return err(StatusCode::FORBIDDEN, "not your account");
    }
    disconnect_account_record(&s, &session, &kind, account).await
}

async fn youtube_disconnect(State(s): State<Arc<AppState>>, session: Session) -> Response {
    let accounts = match s
        .db
        .provider_accounts_for(&session.user.id, crate::youtube::KIND)
        .await
    {
        Ok(accounts) => accounts,
        Err(e) => return db_resp(e),
    };
    for account in accounts {
        let response = disconnect_account_record(&s, &session, crate::youtube::KIND, account).await;
        if response.status() != StatusCode::OK {
            return response;
        }
    }
    Json(json!({"ok": true})).into_response()
}

async fn list_youtube_uploads(
    State(s): State<Arc<AppState>>,
    session: Session,
    Query(q): Query<ListRendersQuery>,
) -> Response {
    let limit = q.limit.unwrap_or(50).clamp(1, 200);
    match s
        .db
        .youtube_uploads_by_user(&session.user.id, q.offset.max(0), limit)
        .await
    {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct ListVideosQuery {
    #[serde(default)]
    search: String,
    #[serde(default)]
    offset: i64,
    limit: Option<i64>,
}

fn content_item_json(upload: &model::YouTubeUpload, accounts: &[model::ProviderAccount]) -> Value {
    let mut value = serde_json::to_value(upload).unwrap_or_else(|_| json!({}));
    let account = accounts.iter().find(|account| account.id == upload.account_id);
    let provider = account
        .map(|account| account.provider.as_str())
        .unwrap_or(crate::youtube::KIND);
    if let Some(obj) = value.as_object_mut() {
        obj.insert("provider".into(), json!(provider));
        obj.insert(
            "accountTitle".into(),
            json!(account.map(|a| a.external_title.as_str()).unwrap_or("")),
        );
        obj.insert(
            "accountAvatarUrl".into(),
            json!(account.map(|a| a.avatar_url.as_str()).unwrap_or("")),
        );
        obj.insert(
            "external".into(),
            json!(upload.project_id.is_empty() && upload.render_id.is_empty() && upload.source_path.is_empty()),
        );
        let url = if provider == crate::youtube::KIND && !upload.video_id.is_empty() {
            format!("https://youtu.be/{}", upload.video_id)
        } else {
            String::new()
        };
        obj.insert("platformUrl".into(), json!(url));
    }
    value
}

async fn content_response(s: &AppState, user_id: &str) -> Result<Value, DbError> {
    let uploads = s.db.youtube_uploads_by_user(user_id, 0, 500).await?;
    let accounts = s
        .db
        .provider_accounts_for(user_id, crate::youtube::KIND)
        .await?;
    Ok(json!({
        "items": uploads.iter().map(|upload| content_item_json(upload, &accounts)).collect::<Vec<_>>(),
        "accounts": accounts,
        "providers": [{
            "id": crate::youtube::KIND,
            "configured": crate::youtube::configured(&s.cfg),
        }],
    }))
}

async fn list_content(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match content_response(&s, &session.user.id).await {
        Ok(value) => Json(value).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn sync_content_items(State(s): State<Arc<AppState>>, session: Session) -> Response {
    let mut synced = 0;
    if crate::youtube::configured(&s.cfg) {
        match crate::youtube::sync_content(&s, &session.user.id).await {
            Ok(count) => synced = count,
            Err(e) => return youtube_api_error_response(e),
        }
    }
    match content_response(&s, &session.user.id).await {
        Ok(mut value) => {
            if let Some(obj) = value.as_object_mut() {
                obj.insert("synced".into(), json!(synced));
            }
            Json(value).into_response()
        }
        Err(e) => db_resp(e),
    }
}

async fn list_videos(
    State(s): State<Arc<AppState>>,
    _session: Session,
    Query(q): Query<ListVideosQuery>,
) -> Response {
    if !videos_enabled(&s.db).await {
        return err(StatusCode::FORBIDDEN, "videos are disabled");
    }
    let limit = q.limit.unwrap_or(50).clamp(1, 100);
    match s
        .db
        .youtube_videos_public(q.search.trim(), q.offset.max(0), limit)
        .await
    {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn youtube_thumbnail_bytes(
    s: &AppState,
    project: Option<&Project>,
    data: &str,
    path: &str,
) -> Result<Option<Vec<u8>>, Response> {
    let data = data.trim();
    let path = path.trim();
    if data.is_empty() && path.is_empty() {
        return Ok(None);
    }
    if !data.is_empty() && !path.is_empty() {
        return Err(err(
            StatusCode::BAD_REQUEST,
            crate::youtube::INVALID_THUMBNAIL,
        ));
    }
    let bytes = if !path.is_empty() {
        let key = match files::clean_rel_key(path) {
            Ok(k) => k,
            Err(_) => {
                return Err(err(
                    StatusCode::BAD_REQUEST,
                    crate::youtube::INVALID_THUMBNAIL,
                ))
            }
        };
        let Some(project) = project else {
            return Err(err(
                StatusCode::BAD_REQUEST,
                crate::youtube::INVALID_THUMBNAIL,
            ));
        };
        let object = match crate::cas::read_key(s, project, &key).await {
            Ok(k) => k,
            Err(_) => {
                return Err(err(
                    StatusCode::BAD_REQUEST,
                    crate::youtube::INVALID_THUMBNAIL,
                ))
            }
        };
        let size = s.blobs.head(&object).await.unwrap_or(0);
        if size == 0 || size > crate::youtube::MAX_THUMBNAIL_SIZE as u64 {
            return Err(err(
                StatusCode::BAD_REQUEST,
                crate::youtube::INVALID_THUMBNAIL,
            ));
        }
        let (_, mut stream) = match s.blobs.get(&object).await {
            Ok(v) => v,
            Err(_) => {
                return Err(err(
                    StatusCode::BAD_REQUEST,
                    crate::youtube::INVALID_THUMBNAIL,
                ))
            }
        };
        let mut bytes = Vec::with_capacity(size as usize);
        while let Some(chunk) = stream.next().await {
            let Ok(chunk) = chunk else {
                return Err(err(
                    StatusCode::BAD_REQUEST,
                    crate::youtube::INVALID_THUMBNAIL,
                ));
            };
            bytes.extend_from_slice(&chunk);
        }
        bytes
    } else {
        match base64::engine::general_purpose::STANDARD.decode(data) {
            Ok(v) => v,
            Err(_) => {
                return Err(err(
                    StatusCode::BAD_REQUEST,
                    crate::youtube::INVALID_THUMBNAIL,
                ))
            }
        }
    };
    if crate::youtube::thumbnail_mime(&bytes).is_none() {
        return Err(err(
            StatusCode::BAD_REQUEST,
            crate::youtube::INVALID_THUMBNAIL,
        ));
    }
    Ok(Some(bytes))
}

async fn copyable_youtube_thumbnail(s: &AppState, upload: &model::YouTubeUpload) -> Option<Vec<u8>> {
    if upload.thumbnail_hash.is_empty() || upload.thumbnail_mime.is_empty() {
        return None;
    }
    let key = crate::youtube::thumbnail_key(&upload.id, &upload.thumbnail_hash);
    let (size, mut stream) = s.blobs.get(&key).await.ok()?;
    if size == 0 || size > crate::youtube::MAX_THUMBNAIL_SIZE as u64 {
        return None;
    }
    let mut bytes = Vec::with_capacity(size as usize);
    while let Some(chunk) = stream.next().await {
        bytes.extend_from_slice(&chunk.ok()?);
    }
    if bytes.is_empty() {
        None
    } else {
        Some(bytes)
    }
}

async fn store_youtube_thumbnail(
    s: &AppState,
    upload_id: &str,
    bytes: &[u8],
) -> Result<(&'static str, i64, String), Response> {
    crate::youtube::store_thumbnail(s, upload_id, bytes)
        .await
        .map(|(mime, hash)| (mime, bytes.len() as i64, hash))
        .map_err(|e| {
            if e == crate::youtube::INVALID_THUMBNAIL {
                err(StatusCode::BAD_REQUEST, crate::youtube::INVALID_THUMBNAIL)
            } else {
                err(StatusCode::INTERNAL_SERVER_ERROR, &e)
            }
        })
}

fn youtube_api_error_response(e: crate::provider::ProviderError) -> Response {
    let status = match e.0 {
        crate::youtube::AUTH_REQUIRED => StatusCode::FORBIDDEN,
        crate::youtube::INVALID_METADATA | crate::youtube::INVALID_THUMBNAIL => {
            StatusCode::BAD_REQUEST
        }
        crate::youtube::QUOTA_EXCEEDED => StatusCode::TOO_MANY_REQUESTS,
        _ => StatusCode::BAD_GATEWAY,
    };
    err(status, e.0)
}

async fn update_youtube_upload(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<YouTubeUploadReq>,
) -> Response {
    if !crate::youtube::configured(&s.cfg) {
        return err(
            StatusCode::SERVICE_UNAVAILABLE,
            "YouTube uploads are not configured",
        );
    }
    let title = req.title.trim();
    let privacy = if req.privacy.is_empty() {
        "private"
    } else {
        req.privacy.as_str()
    };
    if !crate::youtube::validate_metadata(title, &req.description, privacy) {
        return err(StatusCode::BAD_REQUEST, crate::youtube::INVALID_METADATA);
    }
    let mut upload = match s.db.youtube_upload_by_id(&id).await {
        Ok(u) => u,
        Err(DbError::NotFound) => return err(StatusCode::NOT_FOUND, "upload not found"),
        Err(e) => return db_resp(e),
    };
    if upload.user_id != session.user.id {
        return err(StatusCode::FORBIDDEN, "not your upload");
    }
    let videos_on = videos_enabled(&s.db).await;
    let show_on_wfm = if videos_on {
        req.show_on_wfm.unwrap_or(upload.show_on_wfm)
    } else {
        upload.show_on_wfm
    };
    if videos_on && show_on_wfm && privacy == "private" {
        return err(
            StatusCode::BAD_REQUEST,
            "show on WFM needs unlisted or public privacy",
        );
    }
    let description = req.description.trim();
    let metadata_changed =
        upload.title != title || upload.description != description || upload.privacy != privacy;
    let thumbnail_changed =
        !req.thumbnail_data.trim().is_empty() || !req.thumbnail_path.trim().is_empty();
    let published = upload.status == "published" && !upload.video_id.is_empty();
    if (metadata_changed || thumbnail_changed) && !published {
        return err(StatusCode::CONFLICT, "YouTube video is not published");
    }
    if metadata_changed {
        if let Err(e) =
            crate::youtube::update_video_metadata(&s, &upload, title, description, privacy).await
        {
            return youtube_api_error_response(e);
        }
    }
    let old_thumbnail_key = if thumbnail_changed && !upload.thumbnail_hash.is_empty() {
        Some(crate::youtube::thumbnail_key(
            &upload.id,
            &upload.thumbnail_hash,
        ))
    } else {
        None
    };
    let mut next_thumbnail = None;
    let mut next_thumbnail_key = None;
    if thumbnail_changed {
        let project = if req.thumbnail_path.trim().is_empty() {
            None
        } else {
            match read_project(&s, &session, &upload.project_id).await {
                Ok(p) => Some(p),
                Err(r) => return r,
            }
        };
        let bytes = match youtube_thumbnail_bytes(
            &s,
            project.as_ref(),
            &req.thumbnail_data,
            &req.thumbnail_path,
        )
        .await
        {
            Ok(Some(bytes)) => bytes,
            Ok(None) => Vec::new(),
            Err(r) => return r,
        };
        if bytes.is_empty() {
            return err(StatusCode::BAD_REQUEST, crate::youtube::INVALID_THUMBNAIL);
        }
        let stored = match store_youtube_thumbnail(&s, &upload.id, &bytes).await {
            Ok(v) => v,
            Err(r) => return r,
        };
        let stored_key = crate::youtube::thumbnail_key(&upload.id, &stored.2);
        if published {
            if let Err(e) = crate::youtube::set_video_thumbnail(&s, &upload, bytes, stored.0).await
            {
                let _ = s.blobs.delete(&stored_key).await;
                return youtube_api_error_response(e);
            }
        }
        next_thumbnail_key = Some(stored_key);
        next_thumbnail = Some(stored);
    }
    upload.title = title.into();
    upload.description = description.into();
    upload.privacy = privacy.into();
    upload.show_on_wfm = show_on_wfm;
    if let Some((mime, size, hash)) = next_thumbnail {
        upload.thumbnail_mime = mime.into();
        upload.thumbnail_size = size;
        upload.thumbnail_hash = hash;
    }
    upload.updated_at = AppState::now();
    if let Err(e) = s.db.youtube_upload_save(&upload).await {
        if let Some(key) = next_thumbnail_key {
            let _ = s.blobs.delete(&key).await;
        }
        return db_resp(e);
    }
    if let Some(key) = old_thumbnail_key {
        if next_thumbnail_key.as_ref() != Some(&key) {
            let _ = s.blobs.delete(&key).await;
        }
    }
    let target =
        s.db.project_by_id(&upload.project_id)
            .await
            .map(|p| p.display_name)
            .unwrap_or_else(|_| upload.project_id.clone());
    s.audit(
        "project",
        &session.user,
        "youtube_video_updated",
        &target,
        &upload.title,
        "",
    )
    .await;
    Json(json!(upload)).into_response()
}

#[derive(Deserialize)]
struct YouTubeUploadReq {
    #[serde(default)]
    title: String,
    #[serde(default)]
    description: String,
    #[serde(default)]
    privacy: String,
    #[serde(rename = "accountId", default)]
    account_id: String,
    #[serde(rename = "parentId", default)]
    parent_id: String,
    #[serde(rename = "showOnWfm", default)]
    show_on_wfm: Option<bool>,
    #[serde(rename = "thumbnailData", default)]
    thumbnail_data: String,
    #[serde(rename = "thumbnailPath", default)]
    thumbnail_path: String,
}

async fn insert_youtube_upload(
    s: &AppState,
    session: &Session,
    project: &Project,
    render_id: &str,
    source_path: &str,
    fallback_title: &str,
    req: YouTubeUploadReq,
) -> Response {
    let title = if req.title.trim().is_empty() {
        fallback_title.to_string()
    } else {
        req.title.trim().to_string()
    };
    let privacy = if req.privacy.is_empty() {
        "private"
    } else {
        req.privacy.as_str()
    };
    if !crate::youtube::validate_metadata(&title, &req.description, privacy) {
        return err(StatusCode::BAD_REQUEST, crate::youtube::INVALID_METADATA);
    }
    let show_on_wfm = req.show_on_wfm.unwrap_or(false) && videos_enabled(&s.db).await;
    if show_on_wfm && privacy == "private" {
        return err(
            StatusCode::BAD_REQUEST,
            "show on WFM needs unlisted or public privacy",
        );
    }
    let parent = if req.parent_id.trim().is_empty() {
        None
    } else {
        let parent = match s.db.youtube_upload_by_id(req.parent_id.trim()).await {
            Ok(upload) => upload,
            Err(DbError::NotFound) => return err(StatusCode::BAD_REQUEST, "unknown parent upload"),
            Err(e) => return db_resp(e),
        };
        let same_clip = parent.user_id == session.user.id
            && ((!render_id.is_empty() && parent.render_id == render_id)
                || (parent.project_id == project.id && parent.source_path == source_path));
        if !same_clip {
            return err(StatusCode::BAD_REQUEST, "parent upload does not match this video");
        }
        Some(parent)
    };
    let account = match crate::provider::select_account(
        &s.db,
        &session.user.id,
        crate::youtube::KIND,
        req.account_id.trim(),
    )
    .await
    {
        Ok(account) => account,
        Err(crate::provider::PROVIDER_ACCOUNT_REQUIRED) => {
            return err(StatusCode::BAD_REQUEST, "choose a YouTube account");
        }
        Err(crate::provider::UNKNOWN_PROVIDER_ACCOUNT) => {
            return err(StatusCode::BAD_REQUEST, "unknown YouTube account");
        }
        Err(_) => {
            return err(
                StatusCode::INTERNAL_SERVER_ERROR,
                "provider account lookup failed",
            )
        }
    };
    let chosen = account.as_ref().map(|a| a.id.as_str()).unwrap_or("");
    if let Ok(existing) = s.db.youtube_uploads_by_user(&session.user.id, 0, 200).await {
        if existing.iter().any(|u| {
            let same_account =
                chosen.is_empty() || u.account_id == chosen || u.account_id.is_empty();
            same_account
                && ((!render_id.is_empty() && u.render_id == render_id)
                    || u.source_path == source_path)
                && matches!(u.status.as_str(), "queued" | "uploading" | "processing")
        }) {
            return err(StatusCode::CONFLICT, "YouTube upload already queued");
        }
    }
    let mut thumbnail_bytes =
        match youtube_thumbnail_bytes(s, Some(project), &req.thumbnail_data, &req.thumbnail_path)
            .await
        {
            Ok(v) => v,
            Err(r) => return r,
        };
    if thumbnail_bytes.is_none() {
        if let Some(parent) = parent.as_ref() {
            thumbnail_bytes = copyable_youtube_thumbnail(s, parent).await;
        }
    }
    let upload_id = model::new_id();
    let mut thumbnail_mime = String::new();
    let mut thumbnail_size = 0;
    let mut thumbnail_hash = String::new();
    if let Some(bytes) = thumbnail_bytes {
        match store_youtube_thumbnail(s, &upload_id, &bytes).await {
            Ok((mime, size, hash)) => {
                thumbnail_mime = mime.into();
                thumbnail_size = size;
                thumbnail_hash = hash;
            }
            Err(r) => return r,
        }
    }
    let now = AppState::now();
    let upload = model::YouTubeUpload {
        id: upload_id.clone(),
        user_id: session.user.id.clone(),
        project_id: project.id.clone(),
        render_id: render_id.into(),
        account_id: account.map(|account| account.id).unwrap_or_default(),
        parent_id: parent.map(|parent| parent.id).unwrap_or_default(),
        source_path: source_path.into(),
        title,
        description: req.description,
        privacy: privacy.into(),
        show_on_wfm,
        status: "queued".into(),
        progress: 0.0,
        error: String::new(),
        upload_url_enc: String::new(),
        video_id: String::new(),
        thumbnail_mime,
        thumbnail_size,
        thumbnail_hash,
        attempts: 0,
        created_at: now,
        updated_at: now,
        finished_at: 0,
    };
    if let Err(e) = s.db.youtube_upload_create(&upload).await {
        if !upload.thumbnail_mime.is_empty() {
            let _ = s
                .blobs
                .delete(&crate::youtube::thumbnail_key(
                    &upload_id,
                    &upload.thumbnail_hash,
                ))
                .await;
        }
        return db_resp(e);
    }
    s.audit(
        "project",
        &session.user,
        "youtube_upload_created",
        &project.display_name,
        &upload.title,
        "",
    )
    .await;
    Json(json!(upload)).into_response()
}

async fn create_youtube_upload(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<YouTubeUploadReq>,
) -> Response {
    if !crate::youtube::configured(&s.cfg) {
        return err(
            StatusCode::SERVICE_UNAVAILABLE,
            "YouTube uploads are not configured",
        );
    }
    let render = match s.db.job_by_id(&id).await {
        Ok(j) => j,
        Err(DbError::NotFound) => return err(StatusCode::NOT_FOUND, "render not found"),
        Err(e) => return db_resp(e),
    };
    if render.user_id != session.user.id {
        return err(StatusCode::FORBIDDEN, "not your render");
    }
    if render.status != "done" {
        return err(StatusCode::CONFLICT, "render is not complete");
    }
    let project = match read_project(&s, &session, &render.project_id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let file = match render::output_for_job(&s, &project, &render).await {
        Ok(Some(f)) => f,
        Ok(None) => return err(StatusCode::NOT_FOUND, crate::youtube::EXPORT_MISSING),
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    };
    if !crate::youtube::supported_export(&file.path) {
        return err(
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            crate::youtube::UNSUPPORTED_FILE_TYPE,
        );
    }
    insert_youtube_upload(
        &s,
        &session,
        &project,
        &render.id,
        &file.path,
        &render.output_name,
        req,
    )
    .await
}

#[derive(Deserialize)]
struct YouTubeFileUploadReq {
    #[serde(default)]
    path: String,
    #[serde(default)]
    title: String,
    #[serde(default)]
    description: String,
    #[serde(default)]
    privacy: String,
    #[serde(rename = "accountId", default)]
    account_id: String,
    #[serde(rename = "parentId", default)]
    parent_id: String,
    #[serde(rename = "showOnWfm", default)]
    show_on_wfm: Option<bool>,
    #[serde(rename = "thumbnailData", default)]
    thumbnail_data: String,
    #[serde(rename = "thumbnailPath", default)]
    thumbnail_path: String,
}

async fn create_youtube_file_upload(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<YouTubeFileUploadReq>,
) -> Response {
    if !crate::youtube::configured(&s.cfg) {
        return err(
            StatusCode::SERVICE_UNAVAILABLE,
            "YouTube uploads are not configured",
        );
    }
    let project = match read_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let key = match files::clean_rel_key(&req.path) {
        Ok(k) => k,
        Err(e) => return fs_resp(e),
    };
    if !key.starts_with("Exports/") {
        return err(StatusCode::BAD_REQUEST, "file must be in Exports");
    }
    if !crate::youtube::supported_export(&key) {
        return err(
            StatusCode::UNSUPPORTED_MEDIA_TYPE,
            crate::youtube::UNSUPPORTED_FILE_TYPE,
        );
    }
    if crate::cas::read_key(&s, &project, &key).await.is_err() {
        return err(StatusCode::NOT_FOUND, crate::youtube::EXPORT_MISSING);
    }
    let file_name = key.rsplit('/').next().unwrap_or(key.as_str());
    let fallback_title = file_name
        .rsplit_once('.')
        .map(|(stem, _)| if stem.is_empty() { file_name } else { stem })
        .unwrap_or(file_name);
    insert_youtube_upload(
        &s,
        &session,
        &project,
        "",
        &key,
        fallback_title,
        YouTubeUploadReq {
            title: req.title,
            description: req.description,
            privacy: req.privacy,
            account_id: req.account_id,
            parent_id: req.parent_id,
            show_on_wfm: req.show_on_wfm,
            thumbnail_data: req.thumbnail_data,
            thumbnail_path: req.thumbnail_path,
        },
    )
    .await
}

// ---------- renders ----------

#[derive(Deserialize)]
struct ListRendersQuery {
    #[serde(default)]
    offset: i64,
    limit: Option<i64>,
}

async fn list_renders(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Query(q): Query<ListRendersQuery>,
) -> Response {
    let _p = match read_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let limit = q.limit.unwrap_or(50).clamp(1, 200);
    match s.db.jobs_by_project(&id, q.offset.max(0), limit).await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn list_my_renders(
    State(s): State<Arc<AppState>>,
    session: Session,
    Query(q): Query<ListRendersQuery>,
) -> Response {
    let limit = q.limit.unwrap_or(50).clamp(1, 200);
    match s
        .db
        .jobs_by_user(&session.user.id, q.offset.max(0), limit)
        .await
    {
        Ok(jobs) => {
            let mut projects = std::collections::HashMap::<String, Option<String>>::new();
            let mut out = Vec::with_capacity(jobs.len());
            for job in jobs {
                let mut v = serde_json::to_value(&job).unwrap_or_default();
                let name = match projects.get(&job.project_id) {
                    Some(name) => name.clone(),
                    None => {
                        let name =
                            s.db.project_by_id(&job.project_id)
                                .await
                                .ok()
                                .map(|p| p.display_name);
                        projects.insert(job.project_id.clone(), name.clone());
                        name
                    }
                };
                if let Some(name) = name {
                    v["projectName"] = json!(name);
                }
                out.push(v);
            }
            Json(json!(out)).into_response()
        }
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct RenderReq {
    #[serde(default = "mode_server")]
    mode: String,
    #[serde(default)]
    sequence: u64,
    #[serde(default)]
    output: String,
    #[serde(default)]
    params: Value,
}

fn mode_server() -> String {
    "server".into()
}

/// True when the built-in node is enabled or a remote node has checked in recently.
async fn server_render_capacity(s: &Arc<AppState>) -> bool {
    let fresh = AppState::now() - 120;
    s.db.node_list()
        .await
        .map(|ns| {
            ns.iter()
                .any(|n| !n.disabled && (n.internal || n.last_seen > fresh))
        })
        .unwrap_or(false)
}

async fn server_render_formats(s: &Arc<AppState>) -> Vec<RenderFormat> {
    let fresh = AppState::now() - 120;
    let nodes = s.db.node_list().await.unwrap_or_default();
    let mut formats: Vec<RenderFormat> = Vec::new();
    for node in nodes
        .iter()
        .filter(|n| !n.disabled && (n.internal || n.last_seen > fresh))
    {
        for format in &node.formats {
            if let Some(existing) = formats.iter_mut().find(|f| f.id == format.id) {
                existing.available |= format.available;
            } else {
                formats.push(format.clone());
            }
        }
    }
    formats
}

/// Strip params a job submitter may not control, so a device job requeued to
/// a server worker still renders where the worker says.
fn sanitize_export_params(params: &Value) -> Result<Value, String> {
    let mut p = match params {
        Value::Null => json!({}),
        Value::Object(_) => params.clone(),
        _ => return Err("params must be an object".into()),
    };
    let o = p.as_object_mut().unwrap();
    for k in ["path", "wait", "sequence"] {
        o.remove(k);
    }
    if let Some(settings) = o.get_mut("settings").and_then(Value::as_object_mut) {
        for k in ["path", "sink", "output_file"] {
            settings.remove(k);
        }
    }
    if serde_json::to_string(&p).map_err(|e| e.to_string())?.len() > 32 * 1024 {
        return Err("params too large".into());
    }
    Ok(p)
}

async fn create_render(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<RenderReq>,
) -> Response {
    let p = match edit_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if !matches!(req.mode.as_str(), "server" | "device" | "client") {
        return err(
            StatusCode::BAD_REQUEST,
            "mode must be server, device or client",
        );
    }
    if req.sequence == 0 {
        return err(StatusCode::BAD_REQUEST, "sequence is required");
    }
    if req.mode == "server" && !server_render_capacity(&s).await {
        return err(StatusCode::CONFLICT, "no server render capacity");
    }
    if let Some(r) = storage_gate(&s).await {
        return r;
    }
    let params = match sanitize_export_params(&req.params) {
        Ok(p) => p,
        Err(e) => return err(StatusCode::BAD_REQUEST, &e),
    };
    let output = req.output.trim().chars().take(80).collect::<String>();
    let output = if output.is_empty() {
        "export".into()
    } else if files::valid_project_name_or_err(&output).is_err() {
        return err(StatusCode::BAD_REQUEST, "bad output name");
    } else {
        output
    };
    let paths = match render::project_files(&s, &p).await {
        Ok(v) => v,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    };
    let spec = RenderSpec {
        sequence: req.sequence,
        output: output.clone(),
        params,
        media: render::stage_media(&paths),
    };
    let spec = match serde_json::to_string(&spec) {
        Ok(s) => s,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e.to_string()),
    };
    let local = req.mode != "server";
    let job = RenderJob {
        id: model::new_id(),
        project_id: id.clone(),
        user_id: session.user.id.clone(),
        status: if local {
            "running".into()
        } else {
            "queued".into()
        },
        status_text: String::new(),
        mode: req.mode.clone(),
        spec,
        output_name: output,
        output_path: String::new(),
        output_id: String::new(),
        progress: 0.0,
        error: String::new(),
        worker: if local {
            req.mode.clone()
        } else {
            String::new()
        },
        attempts: 0,
        created_at: AppState::now(),
        finished_at: 0,
    };
    if let Err(e) = s.db.job_create(&job).await {
        return match e {
            DbError::Conflict => err(
                StatusCode::CONFLICT,
                "a render is already queued or running for this project",
            ),
            other => db_resp(other),
        };
    }
    if local {
        let _ =
            s.db.job_progress(&job.id, &job.worker, 0.0, AppState::now() + 90, "")
                .await;
    }
    tracing::info!(
        "render {} mode={} project={} user={}",
        job.id,
        job.mode,
        id,
        session.user.username
    );
    let _ =
        s.db.lock_acquire(
            &id,
            "render",
            &job.id,
            &session.user.username,
            AppState::now() + 86_400,
            AppState::now(),
            false,
        )
        .await;
    s.audit(
        "project",
        &session.user,
        "render_queued",
        &p.display_name,
        &job.output_name,
        "",
    )
    .await;
    Json(json!(job)).into_response()
}

/// Sequences in the project's FilmCraft file plus whether server renders are
/// possible, for the render dialog.
async fn render_info(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let p = match read_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    let server_render = server_render_capacity(&s).await;
    let server_formats = server_render_formats(&s).await;
    let fc_key = format!("{}/{}", p.dir, files::PROJECT_FILE);
    // The inspect is only as fresh as the fcproj blob; reuse it while the
    // blob's mtime and size are unchanged.
    let meta = s
        .blobs
        .list(&p.dir)
        .await
        .ok()
        .and_then(|(_, objs)| objs.into_iter().find(|o| o.key == fc_key))
        .map(|o| (o.modified, o.size));
    if let Some((m, sz)) = meta {
        if let Some((cm, cs, cached)) = s.inspect_cache.lock().unwrap().get(&fc_key) {
            if *cm == m && *cs == sz {
                let mut out = cached.clone();
                out["serverRender"] = json!(server_render);
                out["serverFormats"] = json!(server_formats);
                return Json(out).into_response();
            }
        }
    }
    let dir = s.cfg.data_dir.join("inspect").join(model::new_id());
    if tokio::fs::create_dir_all(&dir).await.is_err() {
        return err(StatusCode::INTERNAL_SERVER_ERROR, "stage failed");
    }
    let fcproj = dir.join(files::PROJECT_FILE);
    let got = match render::blob_download(
        &s.blobs,
        &crate::cas::read_key(&s, &p, files::PROJECT_FILE)
            .await
            .unwrap_or_else(|_| format!("{}/{}", p.dir, files::PROJECT_FILE)),
        &fcproj,
    )
    .await
    {
        Ok(()) => tokio::fs::metadata(&fcproj)
            .await
            .map(|m| m.len() > 0)
            .unwrap_or(false),
        Err(_) => false,
    };
    if !got {
        let _ = tokio::fs::remove_dir_all(&dir).await;
        return Json(json!({
            "sequences": [],
            "serverRender": server_render,
            "serverFormats": server_formats,
            "project": false,
        }))
        .into_response();
    }
    let cli = s.cfg.filmcraft_cli.clone();
    let inspect = async move {
        let mut mcp = render::Mcp::spawn(&cli, &fcproj).await?;
        mcp.request(
            "tools/call",
            json!({"name": "command_run", "arguments": {"id": "project.inspect", "params": {}}}),
        )
        .await
    };
    let res = tokio::time::timeout(std::time::Duration::from_secs(30), inspect).await;
    let _ = tokio::fs::remove_dir_all(&dir).await;
    let text = match res {
        Ok(Ok(v)) => v["content"]
            .as_array()
            .and_then(|c| c.first())
            .and_then(|c| c["text"].as_str())
            .unwrap_or("")
            .to_string(),
        Ok(Err(e)) => return err(StatusCode::BAD_GATEWAY, &format!("filmcraft: {e}")),
        Err(_) => return err(StatusCode::BAD_GATEWAY, "filmcraft inspect timed out"),
    };
    let info: Value = match serde_json::from_str(&text) {
        Ok(v) => v,
        Err(e) => return err(StatusCode::BAD_GATEWAY, &format!("inspect: {e}")),
    };
    fn seqs(bin: &Value, out: &mut Vec<Value>) {
        if let Some(children) = bin["children"].as_array() {
            for c in children {
                match c["type"].as_str() {
                    Some("Sequence")
                    | Some("Multi-Camera Source Sequence")
                    | Some("Merged Clip") => out.push(json!({
                        "id": c["item"], "name": c["name"] })),
                    _ => seqs(c, out),
                }
            }
        }
    }
    let mut sequences = Vec::new();
    seqs(&info["root"], &mut sequences);
    let out = json!({
        "sequences": sequences,
        "activeSequence": info["activeSequence"],
        "serverRender": server_render,
        "serverFormats": server_formats,
        "project": true,
    });
    if let Some((m, sz)) = meta {
        let mut cache = s.inspect_cache.lock().unwrap();
        if cache.len() >= 512 {
            cache.clear();
        }
        cache.insert(fc_key, (m, sz, out.clone()));
    }
    Json(out).into_response()
}

/// A device-mode render posting its progress; the response tells the page
/// whether the job was canceled so it can stop.
async fn render_progress(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<Value>,
) -> Response {
    let job = match device_render_job(&s, &session, &id).await {
        Ok(j) => j,
        Err(r) => return r,
    };
    if job.status != "running" {
        return Json(json!({"ok": true, "canceled": true})).into_response();
    }
    let canceled = s.cancels.lock().unwrap().contains(&id);
    if !canceled {
        let p = req["progress"].as_f64().unwrap_or(0.0).clamp(0.0, 1.0);
        let status = req["status"]
            .as_str()
            .unwrap_or("")
            .chars()
            .take(200)
            .collect::<String>();
        let _ =
            s.db.job_progress(&id, &job.worker, p, AppState::now() + 90, &status)
                .await;
    }
    Json(json!({"ok": true, "canceled": canceled})).into_response()
}

/// A device-mode render reporting success or failure; the output upload is a
/// normal project file PUT, done by the page before this call.
async fn render_finish(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<Value>,
) -> Response {
    let job = match device_render_job(&s, &session, &id).await {
        Ok(j) => j,
        Err(r) => return r,
    };
    if job.status != "running" {
        return Json(json!({"ok": true})).into_response();
    }
    let e = req["error"]
        .as_str()
        .unwrap_or("")
        .chars()
        .take(500)
        .collect::<String>();
    let status = if e.is_empty() { "done" } else { "failed" };
    let project = s.db.project_by_id(&job.project_id).await.ok();
    let (output_path, output_id) = match (&project, e.is_empty()) {
        (Some(p), true) => render::render_output_identity(&s, p, &job.output_name)
            .await
            .unwrap_or_default(),
        _ => (String::new(), String::new()),
    };
    let _ = s
        .db
        .job_finish(
            &id,
            &job.worker,
            status,
            &e,
            AppState::now(),
            &output_path,
            &output_id,
        )
        .await;
    if e.is_empty() {
        tracing::info!("render {id} done output={}", job.output_name);
    } else {
        tracing::warn!("render {id} failed: {e}");
    }
    let _ = s.db.lock_release(&job.project_id, "render", &job.id).await;
    if let Some(p) = project {
        if e.is_empty() {
            s.audit(
                "project",
                &session.user,
                "render_done",
                &p.display_name,
                &job.output_name,
                "",
            )
            .await;
        }
        s.notify(
            &job.user_id,
            if e.is_empty() {
                "render_done"
            } else {
                "render_failed"
            },
            json!({
                "project": p.id,
                "projectName": p.display_name,
                "name": job.output_name,
                "error": e,
            }),
        )
        .await;
    }
    Json(json!({"ok": true})).into_response()
}

async fn device_render_job(
    s: &Arc<AppState>,
    session: &Session,
    id: &str,
) -> Result<RenderJob, Response> {
    let job =
        s.db.job_by_id(id)
            .await
            .map_err(|_| err(StatusCode::NOT_FOUND, "no such render"))?;
    if job.mode == "server" {
        return Err(err(StatusCode::BAD_REQUEST, "not a client render"));
    }
    if job.user_id != session.user.id {
        return Err(err(StatusCode::FORBIDDEN, "not your render"));
    }
    Ok(job)
}

async fn cancel_render(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let job = match s.db.job_by_id(&id).await {
        Ok(j) => j,
        Err(_) => return err(StatusCode::NOT_FOUND, "no such render"),
    };
    let p = match edit_project(&s, &session, &job.project_id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if job.status != "queued" && job.status != "running" {
        return err(StatusCode::CONFLICT, "render already finished");
    }
    if job.status == "running" {
        s.cancels.lock().unwrap().insert(id.clone());
    }
    let _ =
        s.db.job_finish(&id, &job.worker, "canceled", "", AppState::now(), "", "")
            .await;
    let _ = s.db.lock_release(&job.project_id, "render", &job.id).await;
    s.audit(
        "project",
        &session.user,
        "render_canceled",
        &p.display_name,
        &job.output_name,
        "",
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

/// Resubmit a finished render with the same sequence, output and params. The
/// media list is re-staged from the current project files.
async fn retry_render(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let job = match s.db.job_by_id(&id).await {
        Ok(j) => j,
        Err(_) => return err(StatusCode::NOT_FOUND, "no such render"),
    };
    let p = match edit_project(&s, &session, &job.project_id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if job.status == "queued" || job.status == "running" {
        return err(StatusCode::CONFLICT, "render still active");
    }
    if job.mode == "server" && !server_render_capacity(&s).await {
        return err(StatusCode::CONFLICT, "no server render capacity");
    }
    if let Some(r) = storage_gate(&s).await {
        return r;
    }
    let spec: Value = match serde_json::from_str(&job.spec) {
        Ok(v) => v,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e.to_string()),
    };
    let paths = match render::project_files(&s, &p).await {
        Ok(v) => v,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e),
    };
    let spec = RenderSpec {
        sequence: spec["sequence"].as_u64().unwrap_or(0),
        output: job.output_name.clone(),
        params: spec["params"].clone(),
        media: render::stage_media(&paths),
    };
    let spec = match serde_json::to_string(&spec) {
        Ok(s) => s,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e.to_string()),
    };
    let local = job.mode != "server";
    let next = RenderJob {
        id: model::new_id(),
        project_id: job.project_id.clone(),
        user_id: session.user.id.clone(),
        status: if local {
            "running".into()
        } else {
            "queued".into()
        },
        status_text: String::new(),
        mode: job.mode.clone(),
        spec,
        output_name: job.output_name.clone(),
        output_path: String::new(),
        output_id: String::new(),
        progress: 0.0,
        error: String::new(),
        worker: if local {
            job.mode.clone()
        } else {
            String::new()
        },
        attempts: 0,
        created_at: AppState::now(),
        finished_at: 0,
    };
    if let Err(e) = s.db.job_create(&next).await {
        return match e {
            DbError::Conflict => err(
                StatusCode::CONFLICT,
                "a render is already queued or running for this project",
            ),
            other => db_resp(other),
        };
    }
    if local {
        let _ =
            s.db.job_progress(&next.id, &next.worker, 0.0, AppState::now() + 90, "")
                .await;
    }
    let _ =
        s.db.lock_acquire(
            &job.project_id,
            "render",
            &next.id,
            &session.user.username,
            AppState::now() + 86_400,
            AppState::now(),
            false,
        )
        .await;
    s.audit(
        "project",
        &session.user,
        "render_queued",
        &p.display_name,
        &next.output_name,
        "",
    )
    .await;
    Json(json!(next)).into_response()
}

/// Delete a finished render's history row. Active renders must be canceled
/// first; the exported files stay in the project.
async fn delete_render(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let job = match s.db.job_by_id(&id).await {
        Ok(j) => j,
        Err(_) => return err(StatusCode::NOT_FOUND, "no such render"),
    };
    let p = match edit_project(&s, &session, &job.project_id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    if job.status == "queued" || job.status == "running" {
        return err(StatusCode::CONFLICT, "render still active");
    }
    match s.db.job_delete(&id).await {
        Ok(()) => {}
        Err(e) => return db_resp(e),
    }
    s.audit(
        "project",
        &session.user,
        "render_deleted",
        &p.display_name,
        &job.output_name,
        "",
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

// ---------- server settings ----------

async fn get_settings(State(s): State<Arc<AppState>>, session: Session) -> Response {
    if session.user.role != Role::Owner {
        return err(StatusCode::FORBIDDEN, "owner only");
    }
    let effective = match s.db.setting_get("trusted_proxies").await {
        Ok(Some(v)) => v,
        _ => s
            .cfg
            .trusted_proxies
            .iter()
            .map(|n| n.to_string())
            .collect::<Vec<_>>()
            .join(", "),
    };
    let quota_gb: f64 =
        s.db.setting_get("storage_quota_gb")
            .await
            .ok()
            .flatten()
            .and_then(|v| v.parse().ok())
            .unwrap_or(0.0);
    let (allow_web, allow_desktop, allow_mobile) = outdated_client_settings(&s.db).await;
    Json(json!({
        "trustedProxies": effective,
        "backupCount": backup_limit(&s).await,
        "enforceHttps": s.enforce_https(),
        "enforceHttpsLocked": s.enforce_https_locked(),
        "storageGateMode": s.db.setting_get("storage_gate_mode").await.ok().flatten().unwrap_or_else(|| "off".into()),
        "storageGateValue": s.db.setting_get("storage_gate_value").await.ok().flatten().and_then(|v| v.parse::<f64>().ok()).unwrap_or(0.0),
        "storageQuotaGb": quota_gb,
        "allowOutdatedClients": allow_web && allow_desktop && allow_mobile,
        "allowOutdatedWebClients": allow_web,
        "allowOutdatedDesktopClients": allow_desktop,
        "allowOutdatedMobileClients": allow_mobile,
        "proxyJobs": crate::proxies::job_limit(&s).await,
        "proxyPolicy": crate::proxies::policy(&s).await,
        "serverLogs": s.db.setting_get("server_logs").await.ok().flatten().as_deref() != Some("false"),
        "videosEnabled": videos_enabled(&s.db).await,
        "pages": pages_json(&s.db).await,
    }))
    .into_response()
}

async fn proxy_status(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    let p = match read_project(&s, &session, &id).await {
        Ok(p) => p,
        Err(r) => return r,
    };
    Json(json!({
        "policy": crate::proxies::policy(&s).await,
        "generating": crate::proxies::generating(&s, &p.dir),
    }))
    .into_response()
}

async fn proxy_queue(State(s): State<Arc<AppState>>, session: Session) -> Response {
    if session.user.role < Role::Admin {
        return err(StatusCode::FORBIDDEN, "admin only");
    }
    let mut jobs: Vec<String> = s
        .proxy_jobs
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .iter()
        .cloned()
        .collect();
    jobs.sort();
    Json(json!(jobs)).into_response()
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct SettingsReq {
    trusted_proxies: String,
    #[serde(default)]
    backup_count: Option<usize>,
    #[serde(default)]
    enforce_https: Option<bool>,
    #[serde(default)]
    storage_gate_mode: Option<String>,
    #[serde(default)]
    storage_gate_value: Option<f64>,
    #[serde(default)]
    storage_quota_gb: Option<f64>,
    #[serde(default)]
    allow_outdated_clients: Option<bool>,
    #[serde(default)]
    allow_outdated_web_clients: Option<bool>,
    #[serde(default)]
    allow_outdated_desktop_clients: Option<bool>,
    #[serde(default)]
    allow_outdated_mobile_clients: Option<bool>,
    #[serde(default)]
    proxy_jobs: Option<u32>,
    #[serde(default)]
    proxy_policy: Option<String>,
    #[serde(default)]
    server_logs: Option<bool>,
    #[serde(default)]
    videos_enabled: Option<bool>,
    #[serde(default)]
    pages: Option<std::collections::BTreeMap<String, bool>>,
}

#[derive(Deserialize)]
struct LogsQuery {
    level: Option<String>,
    after: Option<u64>,
}

async fn get_logs(
    State(s): State<Arc<AppState>>,
    session: Session,
    Query(q): Query<LogsQuery>,
) -> Response {
    let _ = &s;
    if session.user.role != Role::Owner {
        return err(StatusCode::FORBIDDEN, "owner only");
    }
    if let Some(r) = page_disabled(&s.db, "logs").await {
        return r;
    }
    if s.db
        .setting_get("server_logs")
        .await
        .ok()
        .flatten()
        .as_deref()
        == Some("false")
    {
        return Json(json!({"entries": []})).into_response();
    }
    let entries = crate::logbuf::tail(q.level.as_deref(), q.after.unwrap_or(0));
    Json(json!({
        "entries": entries
            .iter()
            .map(|e| json!({"seq": e.seq, "ts": e.ts, "level": e.level, "msg": e.msg}))
            .collect::<Vec<_>>()
    }))
    .into_response()
}

async fn put_settings(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<SettingsReq>,
) -> Response {
    if session.user.role != Role::Owner {
        return err(StatusCode::FORBIDDEN, "owner only");
    }
    let list = req.trusted_proxies.trim();
    let nets = match auth::parse_nets(list) {
        Ok(n) => n,
        Err(e) => return err(StatusCode::BAD_REQUEST, &e),
    };
    if req
        .backup_count
        .is_some_and(|count| !(1..=MAX_BACKUP_COUNT).contains(&count))
    {
        return err(
            StatusCode::BAD_REQUEST,
            "backup count must be between 1 and 20",
        );
    }
    if req.enforce_https == Some(true) && nets.is_empty() && !s.enforce_https_locked() {
        return err(
            StatusCode::BAD_REQUEST,
            "trusted proxies required before enforcing https",
        );
    }
    if let Some(mode) = req.storage_gate_mode.as_deref() {
        if !matches!(mode, "off" | "percent" | "gb") {
            return err(StatusCode::BAD_REQUEST, "bad storage gate mode");
        }
        if mode != "off" {
            let v = req.storage_gate_value.unwrap_or(0.0);
            match mode {
                "percent" if v <= 0.0 || v > 99.0 => {
                    return err(StatusCode::BAD_REQUEST, "storage gate percent must be 1-99");
                }
                "gb" if v <= 0.0 => {
                    return err(
                        StatusCode::BAD_REQUEST,
                        "storage gate size must be positive",
                    );
                }
                _ => {}
            }
            let quota = match req.storage_quota_gb {
                Some(v) => v,
                None => {
                    s.db.setting_get("storage_quota_gb")
                        .await
                        .ok()
                        .flatten()
                        .and_then(|v| v.parse().ok())
                        .unwrap_or(0.0)
                }
            };
            if mode == "percent" && quota <= 0.0 {
                let unmeasurable = s
                    .blobs
                    .pool_stats()
                    .await
                    .unwrap_or_default()
                    .iter()
                    .any(|(_, _, total)| *total == 0);
                if unmeasurable {
                    return err(
                        StatusCode::BAD_REQUEST,
                        "percentage gate needs a pool quota for object storage",
                    );
                }
            }
        }
    }
    if let Some(v) = req.storage_quota_gb {
        if v < 0.0 {
            return err(StatusCode::BAD_REQUEST, "pool quota must be positive");
        }
    }
    if let Some(jobs) = req.proxy_jobs {
        if !(1..=crate::proxies::MAX_JOBS).contains(&jobs) {
            return err(
                StatusCode::BAD_REQUEST,
                "proxy jobs must be between 1 and 8",
            );
        }
    }
    if let Some(policy) = req.proxy_policy.as_deref() {
        if !matches!(policy, "user" | "proxy" | "raw") {
            return err(StatusCode::BAD_REQUEST, "bad proxy policy");
        }
    }
    if let Some(pages) = &req.pages {
        if pages.keys().any(|page| page_setting_key(page).is_none()) {
            return err(StatusCode::BAD_REQUEST, "unknown page");
        }
    }
    if let Err(e) = s.db.setting_set("trusted_proxies", list).await {
        return db_resp(e);
    }
    if let Some(count) = req.backup_count {
        if let Err(e) = s.db.setting_set("backup_count", &count.to_string()).await {
            return db_resp(e);
        }
    }
    if let Some(mode) = &req.storage_gate_mode {
        if let Err(e) = s.db.setting_set("storage_gate_mode", mode).await {
            return db_resp(e);
        }
    }
    if let Some(v) = req.storage_gate_value {
        if let Err(e) = s.db.setting_set("storage_gate_value", &v.to_string()).await {
            return db_resp(e);
        }
    }
    if let Some(v) = req.storage_quota_gb {
        if let Err(e) = s.db.setting_set("storage_quota_gb", &v.to_string()).await {
            return db_resp(e);
        }
    }
    if let Some(jobs) = req.proxy_jobs {
        if let Err(e) = s.db.setting_set("proxy_jobs", &jobs.to_string()).await {
            return db_resp(e);
        }
    }
    if let Some(policy) = &req.proxy_policy {
        if let Err(e) = s.db.setting_set("proxy_policy", policy).await {
            return db_resp(e);
        }
    }
    if let Some(v) = req.server_logs {
        if let Err(e) =
            s.db.setting_set("server_logs", if v { "true" } else { "false" })
                .await
        {
            return db_resp(e);
        }
        crate::logbuf::set_enabled(v);
    }
    if let Some(v) = req.videos_enabled {
        if let Err(e) =
            s.db.setting_set("videos_enabled", if v { "true" } else { "false" })
                .await
        {
            return db_resp(e);
        }
    }
    if let Some(pages) = &req.pages {
        for (page, enabled) in pages {
            let key = page_setting_key(page).unwrap();
            if let Err(e) = s
                .db
                .setting_set(key, if *enabled { "true" } else { "false" })
                .await
            {
                return db_resp(e);
            }
        }
    }
    if let Some(v) = req.allow_outdated_clients {
        for key in [
            "allow_outdated_clients",
            "allow_outdated_web_clients",
            "allow_outdated_desktop_clients",
            "allow_outdated_mobile_clients",
        ] {
            if let Err(e) =
                s.db.setting_set(key, if v { "true" } else { "false" })
                    .await
            {
                return db_resp(e);
            }
        }
    }
    for (value, key) in [
        (req.allow_outdated_web_clients, "allow_outdated_web_clients"),
        (
            req.allow_outdated_desktop_clients,
            "allow_outdated_desktop_clients",
        ),
        (
            req.allow_outdated_mobile_clients,
            "allow_outdated_mobile_clients",
        ),
    ] {
        if let Some(v) = value {
            if let Err(e) =
                s.db.setting_set(key, if v { "true" } else { "false" })
                    .await
            {
                return db_resp(e);
            }
        }
    }
    if let Some(v) = req.enforce_https {
        if !s.enforce_https_locked() {
            if let Err(e) =
                s.db.setting_set("enforce_https", if v { "true" } else { "false" })
                    .await
            {
                return db_resp(e);
            }
            s.enforce_https
                .store(v, std::sync::atomic::Ordering::Relaxed);
        }
    }
    *s.trusted.write().unwrap() = nets;
    s.audit(
        "account",
        &session.user,
        "update_settings",
        "trusted_proxies",
        list,
        "",
    )
    .await;
    Json(json!({"ok": true})).into_response()
}

// ---------- keyboard shortcuts ----------

const SHORTCUT_CATALOG: &str = include_str!("../../../filmcraft/shortcuts.json");
const SCRIPTCRAFT_CATALOG: &str = include_str!("../../../scriptcraft/shortcuts.json");
const DECKCRAFT_CATALOG: &str = include_str!("../../../deckcraft/shortcuts.json");

#[derive(Deserialize)]
struct CatalogQuery {
    app: Option<String>,
}

async fn shortcut_catalog(_session: Session, Query(q): Query<CatalogQuery>) -> Response {
    let body = match q.app.as_deref() {
        Some("scriptcraft") => SCRIPTCRAFT_CATALOG,
        Some("deckcraft") => DECKCRAFT_CATALOG,
        _ => SHORTCUT_CATALOG,
    };
    (
        [(header::CONTENT_TYPE, "application/json; charset=utf-8")],
        body,
    )
        .into_response()
}

fn shortcuts_key(session: &Session) -> String {
    format!("shortcuts:{}", session.user.id)
}

async fn get_shortcuts(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match s.db.setting_get(&shortcuts_key(&session)).await {
        Ok(Some(v)) => (
            [(header::CONTENT_TYPE, "application/json; charset=utf-8")],
            v,
        )
            .into_response(),
        Ok(None) => Json(json!({"bindings": {}})).into_response(),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct ShortcutsReq {
    bindings: serde_json::Map<String, Value>,
}

async fn put_shortcuts(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<ShortcutsReq>,
) -> Response {
    if req.bindings.len() > 2000 {
        return err(StatusCode::BAD_REQUEST, "too many bindings");
    }
    for (k, v) in &req.bindings {
        if k.is_empty() || k.chars().count() > 300 {
            return err(StatusCode::BAD_REQUEST, "bad action id");
        }
        match v {
            Value::String(k2) if k2.chars().count() <= 100 => {}
            _ => return err(StatusCode::BAD_REQUEST, "bad binding"),
        }
    }
    let body = serde_json::to_string(&json!({"bindings": req.bindings})).unwrap_or_default();
    if let Err(e) = s.db.setting_set(&shortcuts_key(&session), &body).await {
        return db_resp(e);
    }
    Json(json!({"ok": true})).into_response()
}

// ---------- per-user UI preferences ----------

fn prefs_key(session: &Session) -> String {
    format!("prefs:{}", session.user.id)
}

fn valid_pref(k: &str, v: &Value) -> bool {
    if v.is_null() {
        return matches!(
            k,
            "chunkMb"
                | "editorsExternal"
                | "theme"
                | "locale"
                | "projectsView"
                | "projectsSort"
                | "filesView"
                | "streamerMode"
        );
    }
    match k {
        "chunkMb" => v.as_i64().is_some_and(|n| (1..=4096).contains(&n)),
        "editorsExternal" | "streamerMode" => v.is_boolean(),
        "theme" => v.as_i64().is_some_and(|n| (0..=3).contains(&n)),
        "locale" => v.as_str().is_some_and(|s| !s.is_empty() && s.len() <= 16),
        "projectsView" | "projectsSort" | "filesView" => {
            v.as_i64().is_some_and(|n| (0..=64).contains(&n))
        }
        _ => false,
    }
}

async fn get_preferences(State(s): State<Arc<AppState>>, session: Session) -> Response {
    match s.db.setting_get(&prefs_key(&session)).await {
        Ok(Some(v)) => (
            [(header::CONTENT_TYPE, "application/json; charset=utf-8")],
            v,
        )
            .into_response(),
        Ok(None) => Json(json!({})).into_response(),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct PreferencesReq(serde_json::Map<String, Value>);

async fn put_preferences(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<PreferencesReq>,
) -> Response {
    if req.0.len() > 64 {
        return err(StatusCode::BAD_REQUEST, "too many keys");
    }
    for (k, v) in &req.0 {
        if k.len() > 32 || !valid_pref(k, v) {
            return err(StatusCode::BAD_REQUEST, "bad preference");
        }
    }
    let mut current = match s.db.setting_get(&prefs_key(&session)).await {
        Ok(Some(v)) => {
            serde_json::from_str::<serde_json::Map<String, Value>>(&v).unwrap_or_default()
        }
        Ok(None) => serde_json::Map::new(),
        Err(e) => return db_resp(e),
    };
    for (k, v) in req.0 {
        current.insert(k, v);
    }
    let body = serde_json::to_string(&Value::Object(current)).unwrap_or_else(|_| "{}".into());
    if let Err(e) = s.db.setting_set(&prefs_key(&session), &body).await {
        return db_resp(e);
    }
    Json(json!({"ok": true})).into_response()
}

// ---------- render nodes ----------

async fn list_nodes(State(s): State<Arc<AppState>>, session: Session) -> Response {
    if session.user.role < Role::Admin {
        return err(StatusCode::FORBIDDEN, "admin only");
    }
    match s.db.node_list().await {
        Ok(v) => Json(json!(v)).into_response(),
        Err(e) => db_resp(e),
    }
}

#[derive(Deserialize)]
struct NodeReq {
    name: String,
}

/// Worker identities that are synthesized by the server itself ("device"
/// jobs and the built-in "local-N" workers). A remote node taking one of
/// these names could claim and finish those jobs, so they are reserved.
fn reserved_worker_name(name: &str) -> bool {
    let n = name.to_ascii_lowercase();
    n == "device" || n == "client" || n.starts_with("local-")
}

async fn create_node(
    State(s): State<Arc<AppState>>,
    session: Session,
    Json(req): Json<NodeReq>,
) -> Response {
    if session.user.role < Role::Admin {
        return err(StatusCode::FORBIDDEN, "admin only");
    }
    let name: String = req.name.trim().chars().take(64).collect();
    if name.is_empty() {
        return err(StatusCode::BAD_REQUEST, "name required");
    }
    if reserved_worker_name(&name) {
        return err(StatusCode::BAD_REQUEST, "reserved worker name");
    }
    let token = model::new_token();
    let node = model::RenderNode {
        id: model::new_id(),
        name: name.clone(),
        disabled: false,
        disabled_at: 0,
        created_at: AppState::now(),
        last_seen: 0,
        internal: false,
        formats: vec![],
        formats_error: String::new(),
        formats_at: 0,
    };
    if let Err(e) = s.db.node_create(&node, &model::token_hash(&token)).await {
        if matches!(e, DbError::Conflict) {
            return err(StatusCode::CONFLICT, "node name already in use");
        }
        return db_resp(e);
    }
    s.audit("account", &session.user, "create_node", &name, "", "")
        .await;
    Json(json!({"id": node.id, "name": node.name, "token": token})).into_response()
}

#[derive(Deserialize)]
struct NodeUpdateReq {
    disabled: bool,
}

async fn update_node(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
    Json(req): Json<NodeUpdateReq>,
) -> Response {
    if session.user.role < Role::Admin {
        return err(StatusCode::FORBIDDEN, "admin only");
    }
    let name = node_name(&s, &id).await;
    match s.db.node_set_disabled(&id, req.disabled).await {
        Ok(()) => {
            s.audit(
                "account",
                &session.user,
                "update_node",
                &name,
                &format!("disabled={}", req.disabled),
                "",
            )
            .await;
            Json(json!({"ok": true})).into_response()
        }
        Err(e) => db_resp(e),
    }
}

async fn delete_node(
    State(s): State<Arc<AppState>>,
    session: Session,
    Path(id): Path<String>,
) -> Response {
    if session.user.role < Role::Admin {
        return err(StatusCode::FORBIDDEN, "admin only");
    }
    let node = match s.db.node_by_id(&id).await {
        Ok(n) => n,
        Err(e) => return db_resp(e),
    };
    if node.internal {
        return err(StatusCode::BAD_REQUEST, "built-in node cannot be deleted");
    }
    match s.db.node_delete(&id).await {
        Ok(()) => {
            s.audit("account", &session.user, "delete_node", &node.name, "", "")
                .await;
            Json(json!({"ok": true})).into_response()
        }
        Err(e) => db_resp(e),
    }
}

/// Best-effort node name for audit entries; falls back to the id.
async fn node_name(s: &Arc<AppState>, id: &str) -> String {
    s.db.node_by_id(id)
        .await
        .map(|n| n.name)
        .unwrap_or_else(|_| id.to_string())
}

// ---------- worker (remote render nodes) ----------

#[derive(Deserialize)]
struct WorkerCapabilitiesReq {
    #[serde(default)]
    formats: Vec<RenderFormat>,
    #[serde(default)]
    error: String,
}

async fn worker_capabilities(
    State(s): State<Arc<AppState>>,
    node: NodeSession,
    Json(req): Json<WorkerCapabilitiesReq>,
) -> Response {
    let formats: Vec<RenderFormat> = req
        .formats
        .into_iter()
        .filter(|f| !f.id.trim().is_empty())
        .take(64)
        .map(|mut f| {
            f.id = f.id.trim().chars().take(40).collect();
            f.label = f.label.trim().chars().take(100).collect();
            f.extension = f.extension.trim().chars().take(20).collect();
            f
        })
        .collect();
    let error = req.error.trim().chars().take(500).collect::<String>();
    let json = match serde_json::to_string(&formats) {
        Ok(j) => j,
        Err(e) => return err(StatusCode::INTERNAL_SERVER_ERROR, &e.to_string()),
    };
    match s
        .db
        .node_set_formats(&node.node.id, &json, &error, AppState::now())
        .await
    {
        Ok(()) => Json(json!({"ok": true})).into_response(),
        Err(e) => db_resp(e),
    }
}

async fn worker_poll(State(s): State<Arc<AppState>>, node: NodeSession) -> Response {
    let job = match s.db.job_next_queued().await {
        Ok(Some(j)) => j,
        _ => return Json(json!({"job": null})).into_response(),
    };
    let lease = AppState::now() + 90;
    match s.db.job_claim(&job.id, &node.node.name, lease).await {
        Ok(true) => Json(json!({"job": job})).into_response(),
        _ => Json(json!({"job": null})).into_response(),
    }
}

async fn worker_job_guard(
    s: &Arc<AppState>,
    node: &NodeSession,
    id: &str,
) -> Result<RenderJob, Response> {
    let job =
        s.db.job_by_id(id)
            .await
            .map_err(|_| err(StatusCode::NOT_FOUND, "no such job"))?;
    if job.worker != node.node.name {
        return Err(err(StatusCode::FORBIDDEN, "not your job"));
    }
    Ok(job)
}

#[derive(Deserialize)]
struct WorkerFileQuery {
    path: String,
}

async fn worker_file(
    State(s): State<Arc<AppState>>,
    node: NodeSession,
    Path(id): Path<String>,
    Query(q): Query<WorkerFileQuery>,
    headers: HeaderMap,
) -> Response {
    let job = match worker_job_guard(&s, &node, &id).await {
        Ok(j) => j,
        Err(r) => return r,
    };
    if job.status != "running" {
        return err(StatusCode::CONFLICT, "job not running");
    }
    let project = match s.db.project_by_id(&job.project_id).await {
        Ok(p) => p,
        Err(e) => return db_resp(e),
    };
    let key = match files::clean_rel_key(&q.path) {
        Ok(k) => k,
        Err(e) => return fs_resp(e),
    };
    let spec: RenderSpec = match serde_json::from_str(&job.spec) {
        Ok(v) => v,
        Err(_) => return err(StatusCode::FORBIDDEN, "job spec unavailable"),
    };
    if key != files::PROJECT_FILE && !spec.media.iter().any(|m| m.path == key) {
        return err(StatusCode::FORBIDDEN, "file not in job spec");
    }
    let object = match crate::cas::read_key(&s, &project, &key).await {
        Ok(k) => k,
        Err(e) => return err(StatusCode::NOT_FOUND, &e),
    };
    serve_blob(&s, &object, &key, &headers, false, None).await
}

#[derive(Deserialize)]
struct ProgressReq {
    progress: f64,
    status: Option<String>,
}

async fn worker_progress(
    State(s): State<Arc<AppState>>,
    node: NodeSession,
    Path(id): Path<String>,
    Json(req): Json<ProgressReq>,
) -> Response {
    let job = match worker_job_guard(&s, &node, &id).await {
        Ok(j) => j,
        Err(r) => return r,
    };
    let canceled = job.status == "canceled" || s.cancels.lock().unwrap().contains(&id);
    if canceled {
        return Json(json!({"ok": true, "canceled": true})).into_response();
    }
    let status = req
        .status
        .unwrap_or_default()
        .chars()
        .take(200)
        .collect::<String>();
    let _ =
        s.db.job_progress(
            &id,
            &job.worker,
            req.progress.clamp(0.0, 1.0),
            AppState::now() + 90,
            &status,
        )
        .await;
    Json(json!({"ok": true})).into_response()
}

async fn worker_complete(
    State(s): State<Arc<AppState>>,
    node: NodeSession,
    Path(id): Path<String>,
    Query(q): Query<FileQuery>,
    body: Body,
) -> Response {
    let job = match worker_job_guard(&s, &node, &id).await {
        Ok(j) => j,
        Err(r) => return r,
    };
    if job.status != "running" {
        return err(StatusCode::CONFLICT, "job not running");
    }
    let project = match s.db.project_by_id(&job.project_id).await {
        Ok(p) => p,
        Err(e) => return db_resp(e),
    };
    let name = if q.path.is_empty() {
        format!("{}.mp4", job.output_name)
    } else {
        q.path
    };
    let key = match files::export_key(&name) {
        Ok(k) => k,
        Err(e) => return fs_resp(e),
    };
    if let Some(r) = storage_gate(&s).await {
        return r;
    }
    let (tmp, len, hash) = match spool_body(&s, body, s.cfg.max_upload).await {
        Ok(v) => v,
        Err(r) => return r,
    };
    if quota_exceeded(&s, &project.owner_id, len).await {
        let _ = tokio::fs::remove_file(&tmp).await;
        return err(StatusCode::PAYLOAD_TOO_LARGE, "storage quota exceeded");
    }
    if let Err(r) = sniff_spool(&tmp, &key).await {
        return r;
    }
    let put = crate::cas::store_hashed_spool(&s, &project, &key, &tmp, &hash, len).await;
    let _ = tokio::fs::remove_file(&tmp).await;
    if let Err(e) = put {
        return err(StatusCode::INTERNAL_SERVER_ERROR, &e);
    }
    if q.done {
        let (output_path, output_id) =
            render::render_output_identity(&s, &project, &job.output_name)
                .await
                .unwrap_or_default();
        let _ = s
            .db
            .job_finish(
                &id,
                &job.worker,
                "done",
                "",
                AppState::now(),
                &output_path,
                &output_id,
            )
            .await;
        tracing::info!("render {id} done by {} output={}", job.worker, name);
        let _ = s.db.lock_release(&job.project_id, "render", &job.id).await;
        s.cancels.lock().unwrap().remove(&id);
        if let Ok(u) = s.db.user_by_id(&job.user_id).await {
            s.audit(
                "project",
                &u,
                "render_done",
                &project.display_name,
                &name,
                "",
            )
            .await;
        }
        s.notify(
            &job.user_id,
            "render_done",
            json!({
                "project": project.id,
                "projectName": project.display_name,
                "name": name,
            }),
        )
        .await;
    }
    Json(json!({"ok": true})).into_response()
}

#[derive(Deserialize)]
struct FailReq {
    error: String,
}

async fn worker_fail(
    State(s): State<Arc<AppState>>,
    node: NodeSession,
    Path(id): Path<String>,
    Json(req): Json<FailReq>,
) -> Response {
    let job = match worker_job_guard(&s, &node, &id).await {
        Ok(j) => j,
        Err(r) => return r,
    };
    let msg: String = req.error.chars().take(500).collect();
    tracing::warn!("render {id} failed by {}: {msg}", job.worker);
    let _ =
        s.db.job_finish(&id, &job.worker, "failed", &msg, AppState::now(), "", "")
            .await;
    let _ = s.db.lock_release(&job.project_id, "render", &job.id).await;
    s.cancels.lock().unwrap().remove(&id);
    let pname =
        s.db.project_by_id(&job.project_id)
            .await
            .map(|p| p.display_name)
            .unwrap_or_default();
    s.notify(
        &job.user_id,
        "render_failed",
        json!({
            "project": job.project_id,
            "projectName": pname,
            "name": job.output_name,
            "error": msg,
        }),
    )
    .await;
    Json(json!({"ok": true})).into_response()
}
