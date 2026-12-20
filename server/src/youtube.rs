use std::collections::HashSet;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use aes_gcm::aead::{Aead, KeyInit};
use aes_gcm::{Aes256Gcm, Nonce};
use axum::body::Bytes;
use axum::http::{header, HeaderMap};
use base64::Engine;
use futures::StreamExt;
use percent_encoding::{utf8_percent_encode, NON_ALPHANUMERIC};
use rand::RngCore;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};

use crate::auth::AppState;
use crate::model::{self, ProviderAccount, YouTubeUpload};
use crate::provider::{ProviderResult, ProviderService};

pub use crate::provider::AUTH_REQUIRED;
pub const QUOTA_EXCEEDED: &str = "quota_exceeded";
pub const INVALID_METADATA: &str = "invalid_metadata";
pub const INVALID_THUMBNAIL: &str = "invalid_thumbnail";
pub const UNSUPPORTED_FILE_TYPE: &str = "unsupported_file_type";
pub const NETWORK_ERROR: &str = "network_error";
pub const EXPORT_MISSING: &str = "export_missing";
pub const YOUTUBE_API: &str = "youtube_api";
pub const SCOPE: &str = "https://www.googleapis.com/auth/youtube.upload https://www.googleapis.com/auth/youtube.readonly https://www.googleapis.com/auth/youtube.force-ssl";

use crate::provider::ProviderError;

pub const KIND: &str = "youtube";
pub struct YouTubeService;
pub static SERVICE: YouTubeService = YouTubeService;

fn err<T>(kind: &'static str) -> ProviderResult<T> {
    Err(ProviderError(kind))
}

pub fn configured(cfg: &crate::config::Config) -> bool {
    !cfg.youtube_client_id.is_empty() && !cfg.youtube_client_secret.is_empty()
}

fn enc(v: &str) -> String {
    utf8_percent_encode(v, NON_ALPHANUMERIC).to_string()
}

fn cipher(cfg: &crate::config::Config) -> ProviderResult<Aes256Gcm> {
    let secret = if cfg.youtube_token_key.is_empty() {
        &cfg.youtube_client_secret
    } else {
        &cfg.youtube_token_key
    };
    if secret.is_empty() {
        return err(YOUTUBE_API);
    }
    let key = Sha256::digest(secret.as_bytes());
    Aes256Gcm::new_from_slice(&key).map_err(|_| ProviderError(YOUTUBE_API))
}

pub fn encrypt_secret(cfg: &crate::config::Config, value: &str) -> ProviderResult<String> {
    let cipher = cipher(cfg)?;
    let mut nonce = [0u8; 12];
    rand::rng().fill_bytes(&mut nonce);
    let encrypted = cipher
        .encrypt(Nonce::from_slice(&nonce), value.as_bytes())
        .map_err(|_| ProviderError(YOUTUBE_API))?;
    let mut packed = nonce.to_vec();
    packed.extend(encrypted);
    Ok(base64::engine::general_purpose::STANDARD.encode(packed))
}

pub fn decrypt_secret(cfg: &crate::config::Config, value: &str) -> ProviderResult<String> {
    let packed = base64::engine::general_purpose::STANDARD
        .decode(value)
        .map_err(|_| ProviderError(AUTH_REQUIRED))?;
    if packed.len() <= 12 {
        return err(AUTH_REQUIRED);
    }
    let (nonce, encrypted) = packed.split_at(12);
    let plain = cipher(cfg)?
        .decrypt(Nonce::from_slice(nonce), encrypted)
        .map_err(|_| ProviderError(AUTH_REQUIRED))?;
    String::from_utf8(plain).map_err(|_| ProviderError(AUTH_REQUIRED))
}

pub fn redirect_uri(cfg: &crate::config::Config, headers: &HeaderMap) -> String {
    if !cfg.youtube_redirect_uri.is_empty() {
        return cfg.youtube_redirect_uri.clone();
    }
    let host = headers
        .get("x-forwarded-host")
        .or_else(|| headers.get(header::HOST))
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.split(',').next())
        .map(str::trim)
        .filter(|v| !v.is_empty())
        .unwrap_or("localhost:8080");
    let scheme = headers
        .get("x-forwarded-proto")
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.split(',').next())
        .map(str::trim)
        .filter(|v| *v == "https" || *v == "http")
        .unwrap_or("http");
    format!("{scheme}://{host}/api/youtube/callback")
}

pub fn auth_url(cfg: &crate::config::Config, state: &str, redirect: &str) -> String {
    format!(
        "https://accounts.google.com/o/oauth2/v2/auth?client_id={}&redirect_uri={}&response_type=code&scope={}&access_type=offline&include_granted_scopes=true&prompt=consent&state={}",
        enc(&cfg.youtube_client_id),
        enc(redirect),
        enc(SCOPE),
        enc(state)
    )
}

#[async_trait::async_trait]
impl ProviderService for YouTubeService {
    fn kind(&self) -> &'static str {
        KIND
    }

    fn configured(&self, cfg: &crate::config::Config) -> bool {
        configured(cfg)
    }

    fn auth_url(&self, cfg: &crate::config::Config, state: &str, redirect: &str) -> String {
        auth_url(cfg, state, redirect)
    }

    fn redirect_uri(&self, cfg: &crate::config::Config, headers: &HeaderMap) -> String {
        redirect_uri(cfg, headers)
    }

    async fn complete_oauth(
        &self,
        state: &Arc<AppState>,
        user_id: &str,
        code: &str,
        redirect: &str,
    ) -> ProviderResult<ProviderAccount> {
        complete_oauth(state, user_id, code, redirect).await
    }

    async fn revoke(&self, cfg: &crate::config::Config, account: &ProviderAccount) {
        revoke_connection(cfg, account).await;
    }
}

fn classify(status: reqwest::StatusCode, body: &str) -> &'static str {
    let lower = body.to_ascii_lowercase();
    if lower.contains("invalid_grant") || lower.contains("unauthorized_client") {
        return AUTH_REQUIRED;
    }
    if lower.contains("quota")
        || lower.contains("ratelimit")
        || lower.contains("uploadlimit")
        || lower.contains("rate limit")
    {
        return QUOTA_EXCEEDED;
    }
    if lower.contains("invalidimage") || lower.contains("mediabodyrequired") {
        return INVALID_THUMBNAIL;
    }
    match status.as_u16() {
        401 | 403 => AUTH_REQUIRED,
        400 => INVALID_METADATA,
        415 => UNSUPPORTED_FILE_TYPE,
        _ => YOUTUBE_API,
    }
}

async fn response_json(resp: reqwest::Response) -> ProviderResult<Value> {
    let status = resp.status();
    let text = resp
        .text()
        .await
        .map_err(|_| ProviderError(NETWORK_ERROR))?;
    if !status.is_success() {
        return Err(ProviderError(classify(status, &text)));
    }
    serde_json::from_str(&text).map_err(|_| ProviderError(YOUTUBE_API))
}

#[derive(serde::Deserialize)]
struct TokenResponse {
    access_token: String,
    refresh_token: Option<String>,
    expires_in: Option<i64>,
    scope: Option<String>,
}

async fn token_request(
    cfg: &crate::config::Config,
    form: &[(&str, &str)],
) -> ProviderResult<TokenResponse> {
    let resp = reqwest::Client::new()
        .post(format!(
            "{}/token",
            cfg.youtube_oauth_base.trim_end_matches('/')
        ))
        .form(form)
        .send()
        .await
        .map_err(|_| ProviderError(NETWORK_ERROR))?;
    let value = response_json(resp).await?;
    serde_json::from_value(value).map_err(|_| ProviderError(YOUTUBE_API))
}

async fn exchange_code(
    cfg: &crate::config::Config,
    code: &str,
    redirect: &str,
) -> ProviderResult<TokenResponse> {
    token_request(
        cfg,
        &[
            ("client_id", cfg.youtube_client_id.as_str()),
            ("client_secret", cfg.youtube_client_secret.as_str()),
            ("code", code),
            ("grant_type", "authorization_code"),
            ("redirect_uri", redirect),
        ],
    )
    .await
}

fn channel_avatar(snippet: &serde_json::Value) -> String {
    for key in ["high", "medium", "default"] {
        if let Some(url) = snippet["thumbnails"][key]["url"].as_str() {
            if !url.is_empty() {
                return url.to_string();
            }
        }
    }
    String::new()
}

async fn channel_info(cfg: &crate::config::Config, access: &str) -> (String, String, String) {
    let resp = reqwest::Client::new()
        .get(format!(
            "{}/channels?part=snippet&mine=true",
            cfg.youtube_api_base.trim_end_matches('/')
        ))
        .bearer_auth(access)
        .send()
        .await;
    let Ok(resp) = resp else {
        return (String::new(), String::new(), String::new());
    };
    let Ok(value) = response_json(resp).await else {
        return (String::new(), String::new(), String::new());
    };
    let item = &value["items"][0];
    (
        item["id"].as_str().unwrap_or("").to_string(),
        item["snippet"]["title"].as_str().unwrap_or("").to_string(),
        channel_avatar(&item["snippet"]),
    )
}

fn new_account_id(user_id: &str, external_id: &str) -> String {
    if external_id.is_empty() {
        crate::model::new_id()
    } else {
        format!("youtube-{user_id}-{external_id}")
    }
}

pub async fn complete_oauth(
    state: &Arc<AppState>,
    user_id: &str,
    code: &str,
    redirect: &str,
) -> ProviderResult<ProviderAccount> {
    let token = exchange_code(&state.cfg, code, redirect).await?;
    let now = AppState::now();
    let (channel_id, channel_title, avatar_url) =
        channel_info(&state.cfg, &token.access_token).await;
    let accounts = state
        .db
        .provider_accounts_for(user_id, KIND)
        .await
        .map_err(|_| ProviderError(YOUTUBE_API))?;
    let legacy_only = accounts.len() == 1 && accounts[0].external_id.is_empty();
    let existing = accounts.into_iter().find(|account| {
        if channel_id.is_empty() {
            account.external_id.is_empty()
        } else {
            account.external_id == channel_id || legacy_only
        }
    });
    let refresh = match token.refresh_token {
        Some(r) if !r.is_empty() => r,
        _ => match existing.as_ref() {
            Some(account) => decrypt_secret(&state.cfg, &account.refresh_token_enc)?,
            None => return err(AUTH_REQUIRED),
        },
    };
    let conn = ProviderAccount {
        id: existing
            .as_ref()
            .map(|account| account.id.clone())
            .unwrap_or_else(|| new_account_id(user_id, &channel_id)),
        user_id: user_id.to_string(),
        provider: KIND.into(),
        access_token_enc: encrypt_secret(&state.cfg, &token.access_token)?,
        refresh_token_enc: encrypt_secret(&state.cfg, &refresh)?,
        expires_at: now + token.expires_in.unwrap_or(3600),
        scope: token.scope.unwrap_or_else(|| SCOPE.into()),
        external_id: channel_id,
        external_title: channel_title,
        avatar_url,
        connected_at: existing
            .as_ref()
            .map(|account| account.connected_at)
            .unwrap_or(now),
        updated_at: now,
    };
    state
        .db
        .provider_account_put(&conn)
        .await
        .map_err(|_| ProviderError(YOUTUBE_API))?;
    if let Ok(uploads) = state.db.youtube_uploads_by_user(user_id, 0, 500).await {
        for mut upload in uploads {
            if upload.status != AUTH_REQUIRED
                || (!upload.account_id.is_empty() && upload.account_id != conn.id)
            {
                continue;
            }
            upload.account_id = conn.id.clone();
            upload.status = "queued".into();
            upload.error.clear();
            upload.attempts = 0;
            upload.progress = 0.0;
            upload.updated_at = now;
            upload.finished_at = 0;
            let _ = state.db.youtube_upload_save(&upload).await;
        }
    }
    Ok(conn)
}

pub async fn access_token(
    state: &Arc<AppState>,
    conn: &mut ProviderAccount,
) -> ProviderResult<String> {
    let now = AppState::now();
    if conn.expires_at > now + 60 {
        return decrypt_secret(&state.cfg, &conn.access_token_enc);
    }
    let refresh = decrypt_secret(&state.cfg, &conn.refresh_token_enc)?;
    let token = token_request(
        &state.cfg,
        &[
            ("client_id", state.cfg.youtube_client_id.as_str()),
            ("client_secret", state.cfg.youtube_client_secret.as_str()),
            ("refresh_token", refresh.as_str()),
            ("grant_type", "refresh_token"),
        ],
    )
    .await?;
    conn.access_token_enc = encrypt_secret(&state.cfg, &token.access_token)?;
    conn.expires_at = now + token.expires_in.unwrap_or(3600);
    conn.updated_at = now;
    if let Some(refresh) = token.refresh_token.filter(|r| !r.is_empty()) {
        conn.refresh_token_enc = encrypt_secret(&state.cfg, &refresh)?;
    }
    state
        .db
        .provider_account_put(conn)
        .await
        .map_err(|_| ProviderError(YOUTUBE_API))?;
    decrypt_secret(&state.cfg, &conn.access_token_enc)
}

pub async fn refresh_profiles(state: &Arc<AppState>, user_id: &str) -> ProviderResult<()> {
    let mut accounts = state
        .db
        .provider_accounts_for(user_id, KIND)
        .await
        .map_err(|_| ProviderError(YOUTUBE_API))?;
    for account in &mut accounts {
        let access = match access_token(state, account).await {
            Ok(token) => token,
            Err(_) => continue,
        };
        let (channel_id, channel_title, avatar) = channel_info(&state.cfg, &access).await;
        if account.external_id.is_empty() && !channel_id.is_empty() {
            account.external_id = channel_id;
        }
        if !channel_title.is_empty() {
            account.external_title = channel_title;
        }
        if !avatar.is_empty() {
            account.avatar_url = avatar;
        }
        account.updated_at = AppState::now();
        let _ = state.db.provider_account_put(account).await;
    }
    Ok(())
}

pub struct ExternalVideo {
    pub id: String,
    pub title: String,
    pub description: String,
    pub privacy: String,
    pub published_at: i64,
}

fn leap_year(year: i64) -> bool {
    year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

fn youtube_timestamp(value: &str) -> i64 {
    let part = value.split('.').next().unwrap_or(value);
    let bytes = part.as_bytes();
    if bytes.len() < 19 {
        return 0;
    }
    let number = |start: usize, end: usize| {
        part.get(start..end).and_then(|value| value.parse::<i64>().ok())
    };
    let Some(year) = number(0, 4) else { return 0 };
    let Some(month) = number(5, 7) else { return 0 };
    let Some(day) = number(8, 10) else { return 0 };
    let Some(hour) = number(11, 13) else { return 0 };
    let Some(minute) = number(14, 16) else { return 0 };
    let Some(second) = number(17, 19) else { return 0 };
    if !(1..=12).contains(&month) || !(1..=31).contains(&day) {
        return 0;
    }
    let mut days = 0;
    for y in 1970..year {
        days += if leap_year(y) { 366 } else { 365 };
    }
    let lengths = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    for m in 1..month {
        days += lengths[(m - 1) as usize] as i64;
        if m == 2 && leap_year(year) {
            days += 1;
        }
    }
    days += day - 1;
    (((days * 24 + hour) * 60 + minute) * 60 + second).max(0)
}

async fn uploads_playlist(cfg: &crate::config::Config, access: &str) -> ProviderResult<String> {
    let resp = reqwest::Client::new()
        .get(format!(
            "{}/channels?part=contentDetails&mine=true",
            cfg.youtube_api_base.trim_end_matches('/')
        ))
        .bearer_auth(access)
        .send()
        .await
        .map_err(|_| ProviderError(NETWORK_ERROR))?;
    let value = response_json(resp).await?;
    value["items"][0]["contentDetails"]["relatedPlaylists"]["uploads"]
        .as_str()
        .filter(|id| !id.is_empty())
        .map(str::to_string)
        .ok_or(ProviderError(YOUTUBE_API))
}

async fn playlist_video_ids(
    cfg: &crate::config::Config,
    access: &str,
    playlist: &str,
) -> ProviderResult<Vec<String>> {
    let client = reqwest::Client::new();
    let base = cfg.youtube_api_base.trim_end_matches('/');
    let mut ids = Vec::new();
    let mut page = String::new();
    for _ in 0..10 {
        let mut url = format!(
            "{base}/playlistItems?part=snippet,contentDetails&playlistId={}&maxResults=50",
            enc(playlist)
        );
        if !page.is_empty() {
            url.push_str("&pageToken=");
            url.push_str(&enc(&page));
        }
        let resp = client
            .get(url)
            .bearer_auth(access)
            .send()
            .await
            .map_err(|_| ProviderError(NETWORK_ERROR))?;
        let value = response_json(resp).await?;
        if let Some(items) = value["items"].as_array() {
            for item in items {
                let id = item["contentDetails"]["videoId"]
                    .as_str()
                    .or_else(|| item["snippet"]["resourceId"]["videoId"].as_str())
                    .unwrap_or("");
                if !id.is_empty() {
                    ids.push(id.to_string());
                }
            }
        }
        let Some(next) = value["nextPageToken"].as_str().filter(|v| !v.is_empty()) else {
            break;
        };
        page = next.to_string();
    }
    Ok(ids)
}

async fn video_details(
    cfg: &crate::config::Config,
    access: &str,
    ids: &[String],
) -> ProviderResult<Vec<ExternalVideo>> {
    let client = reqwest::Client::new();
    let base = cfg.youtube_api_base.trim_end_matches('/');
    let mut videos = Vec::new();
    for chunk in ids.chunks(50) {
        let resp = client
            .get(format!(
                "{base}/videos?part=snippet,status&id={}",
                enc(&chunk.join(","))
            ))
            .bearer_auth(access)
            .send()
            .await
            .map_err(|_| ProviderError(NETWORK_ERROR))?;
        let value = response_json(resp).await?;
        for item in value["items"].as_array().into_iter().flatten() {
            let id = item["id"].as_str().unwrap_or("");
            if id.is_empty() {
                continue;
            }
            let privacy = match item["status"]["privacyStatus"].as_str().unwrap_or("private") {
                "unlisted" => "unlisted",
                "public" => "public",
                _ => "private",
            };
            videos.push(ExternalVideo {
                id: id.to_string(),
                title: item["snippet"]["title"].as_str().unwrap_or("").to_string(),
                description: item["snippet"]["description"]
                    .as_str()
                    .unwrap_or("")
                    .to_string(),
                privacy: privacy.to_string(),
                published_at: youtube_timestamp(
                    item["snippet"]["publishedAt"].as_str().unwrap_or(""),
                ),
            });
        }
    }
    Ok(videos)
}

pub async fn account_videos(
    state: &Arc<AppState>,
    account: &mut ProviderAccount,
) -> ProviderResult<Vec<ExternalVideo>> {
    let access = access_token(state, account).await?;
    let playlist = uploads_playlist(&state.cfg, &access).await?;
    let ids = playlist_video_ids(&state.cfg, &access, &playlist).await?;
    video_details(&state.cfg, &access, &ids).await
}

fn external_upload(
    user_id: &str,
    account: &ProviderAccount,
    video: &ExternalVideo,
    now: i64,
) -> YouTubeUpload {
    let published = if video.published_at > 0 {
        video.published_at
    } else {
        now
    };
    YouTubeUpload {
        id: model::new_id(),
        user_id: user_id.to_string(),
        project_id: String::new(),
        render_id: String::new(),
        account_id: account.id.clone(),
        parent_id: String::new(),
        source_path: String::new(),
        title: video.title.clone(),
        description: video.description.clone(),
        privacy: video.privacy.clone(),
        show_on_wfm: false,
        status: "published".into(),
        progress: 1.0,
        error: String::new(),
        upload_url_enc: String::new(),
        video_id: video.id.clone(),
        thumbnail_mime: String::new(),
        thumbnail_size: 0,
        thumbnail_hash: String::new(),
        attempts: 0,
        created_at: published,
        updated_at: now,
        finished_at: published,
    }
}

pub async fn sync_account_content(
    state: &Arc<AppState>,
    user_id: &str,
    account: &mut ProviderAccount,
) -> ProviderResult<usize> {
    let videos = account_videos(state, account).await?;
    let now = AppState::now();
    let mut synced = 0;
    for video in videos {
        match state
            .db
            .youtube_upload_by_video(&account.id, &video.id)
            .await
        {
            Ok(mut upload) if upload.user_id == user_id => {
                upload.title = video.title;
                upload.description = video.description;
                upload.privacy = video.privacy;
                if video.published_at > 0 && upload.finished_at == 0 {
                    upload.finished_at = video.published_at;
                }
                upload.updated_at = now;
                state
                    .db
                    .youtube_upload_save(&upload)
                    .await
                    .map_err(|_| ProviderError(YOUTUBE_API))?;
                synced += 1;
            }
            Ok(_) => {}
            Err(crate::store::DbError::NotFound) => {
                let upload = external_upload(user_id, account, &video, now);
                state
                    .db
                    .youtube_upload_create(&upload)
                    .await
                    .map_err(|_| ProviderError(YOUTUBE_API))?;
                synced += 1;
            }
            Err(_) => return err(YOUTUBE_API),
        }
    }
    Ok(synced)
}

pub async fn sync_content(state: &Arc<AppState>, user_id: &str) -> ProviderResult<usize> {
    let mut accounts = state
        .db
        .provider_accounts_for(user_id, KIND)
        .await
        .map_err(|_| ProviderError(YOUTUBE_API))?;
    let mut synced = 0;
    let mut first_error = None;
    let mut succeeded = false;
    for account in &mut accounts {
        match sync_account_content(state, user_id, account).await {
            Ok(count) => {
                synced += count;
                succeeded = true;
            }
            Err(e) => {
                if first_error.is_none() {
                    first_error = Some(e);
                }
            }
        }
    }
    if !succeeded && !accounts.is_empty() {
        return Err(first_error.unwrap_or(ProviderError(YOUTUBE_API)));
    }
    Ok(synced)
}

async fn upload_account(
    state: &Arc<AppState>,
    job: &YouTubeUpload,
) -> ProviderResult<ProviderAccount> {
    if !job.account_id.is_empty() {
        return match state.db.provider_account_by_id(&job.account_id).await {
            Ok(account) if account.user_id == job.user_id && account.provider == KIND => {
                Ok(account)
            }
            Ok(_) | Err(crate::store::DbError::NotFound) => err(AUTH_REQUIRED),
            Err(_) => err(YOUTUBE_API),
        };
    }
    let accounts = state
        .db
        .provider_accounts_for(&job.user_id, KIND)
        .await
        .map_err(|_| ProviderError(YOUTUBE_API))?;
    if accounts.len() == 1 {
        accounts
            .into_iter()
            .next()
            .ok_or(ProviderError(AUTH_REQUIRED))
    } else {
        err(AUTH_REQUIRED)
    }
}

fn copy_present(target: &mut Value, source: &Value, key: &str) {
    if !source[key].is_null() {
        target[key] = source[key].clone();
    }
}

pub async fn update_video_metadata(
    state: &Arc<AppState>,
    job: &YouTubeUpload,
    title: &str,
    description: &str,
    privacy: &str,
) -> ProviderResult<()> {
    let mut conn = upload_account(state, job).await?;
    let access = access_token(state, &mut conn).await?;
    let client = reqwest::Client::new();
    let base = state.cfg.youtube_api_base.trim_end_matches('/');
    let resp = client
        .get(format!(
            "{base}/videos?part=snippet,status&id={}",
            enc(&job.video_id)
        ))
        .bearer_auth(&access)
        .send()
        .await
        .map_err(|_| ProviderError(NETWORK_ERROR))?;
    let current = response_json(resp).await?;
    let video = &current["items"][0];
    let category = video["snippet"]["categoryId"].as_str().unwrap_or("");
    if video.is_null() || category.is_empty() {
        return err(YOUTUBE_API);
    }
    let mut snippet = json!({
        "title": title,
        "description": description,
        "categoryId": category,
    });
    for key in ["tags", "defaultLanguage", "defaultAudioLanguage"] {
        copy_present(&mut snippet, &video["snippet"], key);
    }
    let mut video_status = json!({"privacyStatus": privacy});
    for key in [
        "publishAt",
        "license",
        "embeddable",
        "publicStatsViewable",
        "selfDeclaredMadeForKids",
        "containsSyntheticMedia",
    ] {
        copy_present(&mut video_status, &video["status"], key);
    }
    let resp = client
        .put(format!("{base}/videos?part=snippet,status"))
        .bearer_auth(access)
        .json(&json!({
            "id": job.video_id,
            "snippet": snippet,
            "status": video_status,
        }))
        .send()
        .await
        .map_err(|_| ProviderError(NETWORK_ERROR))?;
    response_json(resp).await?;
    Ok(())
}

pub async fn revoke_connection(cfg: &crate::config::Config, conn: &ProviderAccount) {
    let token = decrypt_secret(cfg, &conn.refresh_token_enc)
        .or_else(|_| decrypt_secret(cfg, &conn.access_token_enc));
    let Ok(token) = token else {
        return;
    };
    let _ = reqwest::Client::new()
        .post(format!(
            "{}/revoke",
            cfg.youtube_oauth_base.trim_end_matches('/')
        ))
        .query(&[("token", token)])
        .send()
        .await;
}

fn supported_video(path: &str) -> bool {
    matches!(
        path.rsplit('.').next().map(|e| e.to_ascii_lowercase()),
        Some(ext) if matches!(ext.as_str(), "mp4" | "mov" | "webm" | "mkv" | "avi" | "mpeg" | "mpg")
    )
}

pub fn validate_metadata(title: &str, description: &str, privacy: &str) -> bool {
    !title.trim().is_empty()
        && title.chars().count() <= 100
        && description.chars().count() <= 5000
        && matches!(privacy, "private" | "unlisted" | "public")
}

pub fn supported_export(path: &str) -> bool {
    supported_video(path)
}

pub const MAX_THUMBNAIL_SIZE: usize = 2 * 1024 * 1024;

pub fn thumbnail_mime(bytes: &[u8]) -> Option<&'static str> {
    if bytes.len() < 4 || bytes.len() > MAX_THUMBNAIL_SIZE {
        return None;
    }
    if bytes.starts_with(b"\x89PNG\r\n\x1a\n") {
        return Some("image/png");
    }
    if bytes.starts_with(&[0xff, 0xd8, 0xff]) {
        return Some("image/jpeg");
    }
    None
}

pub fn thumbnail_key(upload_id: &str, hash: &str) -> String {
    format!("youtube-thumbnails/{upload_id}/{hash}")
}

pub async fn store_thumbnail(
    state: &AppState,
    upload_id: &str,
    bytes: &[u8],
) -> Result<(&'static str, String), String> {
    let mime = thumbnail_mime(bytes).ok_or_else(|| INVALID_THUMBNAIL.to_string())?;
    let hash = hex::encode(Sha256::digest(bytes));
    let mut data = bytes;
    state
        .blobs
        .put(
            &thumbnail_key(upload_id, &hash),
            bytes.len() as u64,
            &mut data,
        )
        .await?;
    Ok((mime, hash))
}

async fn stored_thumbnail(state: &Arc<AppState>, job: &YouTubeUpload) -> ProviderResult<Vec<u8>> {
    let (_, mut stream) = state
        .blobs
        .get(&thumbnail_key(&job.id, &job.thumbnail_hash))
        .await
        .map_err(|_| ProviderError(INVALID_THUMBNAIL))?;
    let mut bytes = Vec::new();
    while let Some(chunk) = stream.next().await {
        bytes.extend_from_slice(&chunk.map_err(|_| ProviderError(NETWORK_ERROR))?);
    }
    if bytes.is_empty() {
        return err(INVALID_THUMBNAIL);
    }
    Ok(bytes)
}

pub async fn set_video_thumbnail(
    state: &Arc<AppState>,
    job: &YouTubeUpload,
    bytes: Vec<u8>,
    mime: &str,
) -> ProviderResult<()> {
    let mut conn = upload_account(state, job).await?;
    let access = access_token(state, &mut conn).await?;
    let resp = reqwest::Client::new()
        .post(format!(
            "{}/thumbnails/set?videoId={}&uploadType=media",
            state.cfg.youtube_upload_base.trim_end_matches('/'),
            enc(&job.video_id)
        ))
        .bearer_auth(access)
        .header(header::CONTENT_TYPE, mime)
        .body(bytes)
        .send()
        .await
        .map_err(|_| ProviderError(NETWORK_ERROR))?;
    response_json(resp).await?;
    Ok(())
}

async fn upload_stored_thumbnail(state: &Arc<AppState>, job: &YouTubeUpload) -> ProviderResult<()> {
    let bytes = stored_thumbnail(state, job).await?;
    set_video_thumbnail(state, job, bytes, &job.thumbnail_mime).await
}

enum Probe {
    At(u64),
    Complete(Value),
    Restart,
}

async fn probe_session(
    client: &reqwest::Client,
    access: &str,
    url: &str,
    size: u64,
) -> ProviderResult<Probe> {
    let resp = client
        .put(url)
        .bearer_auth(access)
        .header(header::CONTENT_LENGTH, "0")
        .header("Content-Range", format!("bytes */{size}"))
        .body(Vec::new())
        .send()
        .await
        .map_err(|_| ProviderError(NETWORK_ERROR))?;
    let status = resp.status();
    if status.as_u16() == 308 {
        let pos = resp
            .headers()
            .get(header::RANGE)
            .and_then(|v| v.to_str().ok())
            .and_then(|v| v.strip_prefix("bytes=0-"))
            .and_then(|v| v.parse::<u64>().ok())
            .map(|v| v + 1)
            .unwrap_or(0);
        return Ok(Probe::At(pos));
    }
    if status.is_success() {
        let value = response_json(resp).await?;
        return Ok(Probe::Complete(value));
    }
    if matches!(status.as_u16(), 404 | 410) {
        return Ok(Probe::Restart);
    }
    let text = resp
        .text()
        .await
        .map_err(|_| ProviderError(NETWORK_ERROR))?;
    Err(ProviderError(classify(status, &text)))
}

async fn create_session(
    client: &reqwest::Client,
    cfg: &crate::config::Config,
    access: &str,
    job: &YouTubeUpload,
    size: u64,
    mime: &str,
) -> ProviderResult<String> {
    let metadata = json!({
        "snippet": {
            "title": job.title,
            "description": job.description,
        },
        "status": {
            "privacyStatus": job.privacy,
        }
    });
    let resp = client
        .post(format!(
            "{}/videos?uploadType=resumable&part=snippet,status",
            cfg.youtube_upload_base.trim_end_matches('/')
        ))
        .bearer_auth(access)
        .header(header::CONTENT_TYPE, "application/json; charset=UTF-8")
        .header("X-Upload-Content-Type", mime)
        .header("X-Upload-Content-Length", size.to_string())
        .json(&metadata)
        .send()
        .await
        .map_err(|_| ProviderError(NETWORK_ERROR))?;
    let status = resp.status();
    if !status.is_success() {
        let text = resp
            .text()
            .await
            .map_err(|_| ProviderError(NETWORK_ERROR))?;
        return Err(ProviderError(classify(status, &text)));
    }
    resp.headers()
        .get(header::LOCATION)
        .and_then(|v| v.to_str().ok())
        .map(|v| v.to_string())
        .ok_or(ProviderError(YOUTUBE_API))
}

fn video_id(value: &Value) -> ProviderResult<String> {
    value["id"]
        .as_str()
        .filter(|id| !id.is_empty())
        .map(str::to_string)
        .ok_or(ProviderError(YOUTUBE_API))
}

async fn upload_bytes(
    state: &Arc<AppState>,
    client: &reqwest::Client,
    access: &str,
    job: &YouTubeUpload,
    object_key: &str,
    url: &str,
    pos: u64,
    size: u64,
    mime: &str,
) -> ProviderResult<Value> {
    let mut inner = if pos == 0 {
        state
            .blobs
            .get(object_key)
            .await
            .map_err(|_| ProviderError(EXPORT_MISSING))?
            .1
    } else {
        state
            .blobs
            .get_range(object_key, pos, size.saturating_sub(1))
            .await
            .map_err(|_| ProviderError(EXPORT_MISSING))?
            .2
    };
    let mut sent = pos;
    let mut reported = pos;
    let progress_state = state.clone();
    let upload_id = job.id.clone();
    let stream = async_stream::stream! {
        while let Some(item) = inner.next().await {
            match item {
                Ok(bytes) => {
                    sent += bytes.len() as u64;
                    if sent == size || sent.saturating_sub(reported) >= 1024 * 1024 * 8 {
                        reported = sent;
                        let progress = 0.05 + 0.85 * (sent as f64 / size.max(1) as f64);
                        let _ = progress_state
                            .db
                            .youtube_upload_progress(&upload_id, progress.min(0.9), AppState::now())
                            .await;
                    }
                    yield Ok::<Bytes, std::io::Error>(bytes);
                }
                Err(e) => yield Err(e),
            }
        }
    };
    let resp = client
        .put(url)
        .bearer_auth(access)
        .header(header::CONTENT_TYPE, mime)
        .header(header::CONTENT_LENGTH, (size - pos).to_string())
        .header(
            "Content-Range",
            format!("bytes {pos}-{}/{size}", size.saturating_sub(1)),
        )
        .body(reqwest::Body::wrap_stream(stream))
        .send()
        .await
        .map_err(|_| ProviderError(NETWORK_ERROR))?;
    response_json(resp).await
}

async fn process_attempt(state: &Arc<AppState>, job: &mut YouTubeUpload) -> ProviderResult<String> {
    if !supported_export(&job.source_path) {
        return err(UNSUPPORTED_FILE_TYPE);
    }
    let mut conn = upload_account(state, job).await?;
    let access = access_token(state, &mut conn).await?;
    let project = state
        .db
        .project_by_id(&job.project_id)
        .await
        .map_err(|_| ProviderError(EXPORT_MISSING))?;
    let object_key = crate::cas::read_key(state, &project, &job.source_path)
        .await
        .map_err(|_| ProviderError(EXPORT_MISSING))?;
    let size = state
        .blobs
        .head(&object_key)
        .await
        .map_err(|_| ProviderError(EXPORT_MISSING))?;
    if size == 0 {
        return err(UNSUPPORTED_FILE_TYPE);
    }
    let mime = mime_guess::from_path(&job.source_path)
        .first_or_octet_stream()
        .essence_str()
        .to_string();
    let client = reqwest::Client::new();
    let mut complete = None;
    let mut pos = 0;
    let mut url = if job.upload_url_enc.is_empty() {
        String::new()
    } else {
        decrypt_secret(&state.cfg, &job.upload_url_enc).unwrap_or_default()
    };
    if !url.is_empty() {
        match probe_session(&client, &access, &url, size).await? {
            Probe::At(p) => pos = p.min(size),
            Probe::Complete(v) => complete = Some(v),
            Probe::Restart => url.clear(),
        }
    }
    if let Some(value) = complete {
        return video_id(&value);
    }
    if url.is_empty() {
        url = create_session(&client, &state.cfg, &access, job, size, &mime).await?;
        job.upload_url_enc = encrypt_secret(&state.cfg, &url)?;
        job.updated_at = AppState::now();
        let _ = state.db.youtube_upload_save(job).await;
    }
    if pos >= size {
        return err(YOUTUBE_API);
    }
    let value = upload_bytes(
        state,
        &client,
        &access,
        job,
        &object_key,
        &url,
        pos,
        size,
        &mime,
    )
    .await?;
    video_id(&value)
}

async fn audit_upload(state: &Arc<AppState>, job: &YouTubeUpload, action: &str, detail: &str) {
    if let Ok(user) = state.db.user_by_id(&job.user_id).await {
        let target = state
            .db
            .project_by_id(&job.project_id)
            .await
            .map(|p| p.display_name)
            .unwrap_or_else(|_| job.project_id.clone());
        state
            .audit("project", &user, action, &target, detail, "")
            .await;
    }
}

async fn keep_streamed_progress(state: &Arc<AppState>, job: &mut YouTubeUpload) {
    if let Ok(current) = state.db.youtube_upload_by_id(&job.id).await {
        job.progress = current.progress;
    }
}

async fn finish_error(state: &Arc<AppState>, mut job: YouTubeUpload, kind: &'static str) {
    keep_streamed_progress(state, &mut job).await;
    job.status = if kind == AUTH_REQUIRED {
        AUTH_REQUIRED.into()
    } else {
        "failed".into()
    };
    job.error = kind.into();
    if kind != AUTH_REQUIRED {
        job.upload_url_enc.clear();
    }
    job.updated_at = AppState::now();
    job.finished_at = job.updated_at;
    let _ = state.db.youtube_upload_save(&job).await;
    audit_upload(state, &job, "youtube_upload_failed", kind).await;
}

async fn retry_later(state: &Arc<AppState>, mut job: YouTubeUpload, kind: &'static str) {
    keep_streamed_progress(state, &mut job).await;
    job.error = kind.into();
    job.updated_at = AppState::now();
    let _ = state.db.youtube_upload_save(&job).await;
}

async fn process_upload(state: &Arc<AppState>, upload: YouTubeUpload) {
    let mut job = upload;
    job.status = "uploading".into();
    job.attempts += 1;
    job.updated_at = AppState::now();
    let _ = state.db.youtube_upload_save(&job).await;
    match process_attempt(state, &mut job).await {
        Ok(id) => {
            job.video_id = id;
            job.status = "processing".into();
            job.progress = 0.95;
            job.error.clear();
            job.upload_url_enc.clear();
            job.updated_at = AppState::now();
            let _ = state.db.youtube_upload_save(&job).await;
            poll_processing(state, job).await;
        }
        Err(e) if matches!(e.0, NETWORK_ERROR | YOUTUBE_API) && job.attempts < 3 => {
            retry_later(state, job, e.0).await;
        }
        Err(e) => finish_error(state, job, e.0).await,
    }
}

async fn poll_processing(state: &Arc<AppState>, mut job: YouTubeUpload) {
    let result = async {
        let mut conn = upload_account(state, &job).await?;
        let access = access_token(state, &mut conn).await?;
        let resp = reqwest::Client::new()
            .get(format!(
                "{}/videos?part=status&id={}",
                state.cfg.youtube_api_base.trim_end_matches('/'),
                enc(&job.video_id)
            ))
            .bearer_auth(access)
            .send()
            .await
            .map_err(|_| ProviderError(NETWORK_ERROR))?;
        response_json(resp).await
    }
    .await;
    match result {
        Ok(value) => {
            let status = value["items"][0]["status"]["uploadStatus"]
                .as_str()
                .unwrap_or("uploaded");
            job.updated_at = AppState::now();
            match status {
                "processed" => {
                    if !job.thumbnail_mime.is_empty() {
                        match upload_stored_thumbnail(state, &job).await {
                            Ok(()) => {}
                            Err(e) if e.0 == NETWORK_ERROR => {
                                retry_later(state, job, e.0).await;
                                return;
                            }
                            Err(e) => {
                                finish_error(state, job, e.0).await;
                                return;
                            }
                        }
                    }
                    job.status = "published".into();
                    job.progress = 1.0;
                    job.error.clear();
                    job.finished_at = job.updated_at;
                    let _ = state.db.youtube_upload_save(&job).await;
                    audit_upload(state, &job, "youtube_upload_published", &job.video_id).await;
                }
                "failed" | "rejected" | "deleted" => {
                    finish_error(state, job, YOUTUBE_API).await;
                }
                _ => {
                    job.status = "processing".into();
                    let _ = state.db.youtube_upload_save(&job).await;
                }
            }
        }
        Err(e) if matches!(e.0, NETWORK_ERROR | YOUTUBE_API) => {
            retry_later(state, job, e.0).await;
        }
        Err(e) => finish_error(state, job, e.0).await,
    }
}

#[derive(Default)]
struct UploadTasks {
    inflight: Arc<Mutex<HashSet<String>>>,
}

impl UploadTasks {
    async fn run_once(&self, state: &Arc<AppState>) {
        let jobs = state.db.youtube_uploads_active().await.unwrap_or_default();
        for job in jobs {
            if !matches!(job.status.as_str(), "processing" | "queued" | "uploading") {
                continue;
            }
            {
                let mut inflight = self.inflight.lock().unwrap();
                if !inflight.insert(job.id.clone()) {
                    continue;
                }
            }
            let id = job.id.clone();
            let state = state.clone();
            let inflight = self.inflight.clone();
            tokio::spawn(async move {
                match job.status.as_str() {
                    "processing" => poll_processing(&state, job).await,
                    "queued" | "uploading" => process_upload(&state, job).await,
                    _ => {}
                }
                inflight.lock().unwrap().remove(&id);
            });
        }
    }

    #[cfg(test)]
    async fn wait_idle(&self) {
        loop {
            if self.inflight.lock().unwrap().is_empty() {
                return;
            }
            tokio::task::yield_now().await;
        }
    }
}

pub fn spawn_worker(state: Arc<AppState>) {
    tokio::spawn(async move {
        let tasks = UploadTasks::default();
        loop {
            tasks.run_once(&state).await;
            tokio::time::sleep(Duration::from_secs(10)).await;
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cfg() -> crate::config::Config {
        crate::config::Config {
            addr: String::new(),
            data_dir: std::path::PathBuf::new(),
            web_dir: None,
            filmcraft_dir: None,
            scriptcraft_dir: None,
            deckcraft_dir: None,
            max_upload: 0,
            secure_cookies: false,
            enforce_https: None,
            cors_origins: vec![],
            filmcraft_cli: String::new(),
            ffmpeg: String::new(),
            db_url: None,
            session_ttl: 0,
            audit_days: 0,
            lock_ttl: 0,
            worker: None,
            media_kind: "local".into(),
            media_path: None,
            s3_endpoint: String::new(),
            s3_region: String::new(),
            s3_bucket: String::new(),
            s3_access: String::new(),
            s3_secret: String::new(),
            s3_prefix: String::new(),
            media_nodes: vec![],
            media_mode: String::new(),
            trusted_proxies: vec![],
            youtube_client_id: "id".into(),
            youtube_client_secret: "secret".into(),
            youtube_redirect_uri: String::new(),
            youtube_token_key: "key".into(),
            youtube_api_base: String::new(),
            youtube_oauth_base: String::new(),
            youtube_upload_base: String::new(),
            dev: None,
        }
    }

    #[test]
    fn secrets_round_trip_and_wrong_key_fails() {
        let c = cfg();
        let enc = encrypt_secret(&c, "refresh-token").unwrap();
        assert_ne!(enc, "refresh-token");
        assert!(!enc.contains("refresh-token"));
        assert_eq!(decrypt_secret(&c, &enc).unwrap(), "refresh-token");
        let mut other = cfg();
        other.youtube_token_key = "other".into();
        assert!(decrypt_secret(&other, &enc).is_err());
        assert!(decrypt_secret(&c, "bad").is_err());
        assert!(decrypt_secret(&c, "").is_err());
        let mut fallback = cfg();
        fallback.youtube_token_key.clear();
        let enc = encrypt_secret(&fallback, "access").unwrap();
        assert_eq!(decrypt_secret(&fallback, &enc).unwrap(), "access");
    }

    #[test]
    fn channel_avatar_picks_the_best_thumbnail() {
        assert_eq!(channel_avatar(&json!({})), "");
        assert_eq!(
            channel_avatar(&json!({"thumbnails": {"default": {"url": "d"}}})),
            "d"
        );
        assert_eq!(
            channel_avatar(&json!({"thumbnails": {"high": {"url": ""}, "medium": {"url": "m"}, "default": {"url": "d"}}})),
            "m"
        );
        assert_eq!(
            channel_avatar(&json!({"thumbnails": {"high": {"url": "h"}, "medium": {"url": "m"}}})),
            "h"
        );
    }

    #[test]
    fn metadata_and_file_validation() {
        assert!(validate_metadata("Title", "", "private"));
        assert!(validate_metadata(
            &"x".repeat(100),
            &"x".repeat(5000),
            "public"
        ));
        assert!(!validate_metadata("", "", "private"));
        assert!(!validate_metadata(&"x".repeat(101), "", "private"));
        assert!(!validate_metadata("Title", &"x".repeat(5001), "private"));
        assert!(!validate_metadata("Title", "", "school"));
        for path in [
            "a.mp4", "a.mov", "a.webm", "a.mkv", "a.avi", "a.mpeg", "a.mpg",
        ] {
            assert!(supported_export(path), "{path}");
        }
        assert!(!supported_export("a.srt"));
        assert_eq!(youtube_timestamp("2024-01-02T03:04:05Z"), 1704164645);
        assert_eq!(youtube_timestamp("2024-01-02T03:04:05.123Z"), 1704164645);
        assert_eq!(youtube_timestamp("ééééééééééééééééééé"), 0);
        assert_eq!(youtube_timestamp("bad-date"), 0);
    }

    #[test]
    fn thumbnail_validation() {
        assert_eq!(thumbnail_mime(b"\x89PNG\r\n\x1a\nrest"), Some("image/png"));
        assert_eq!(thumbnail_mime(b"\xff\xd8\xff\xe0"), Some("image/jpeg"));
        assert_eq!(thumbnail_mime(b"gif89"), None);
        assert_eq!(thumbnail_mime(b"abc"), None);
        assert_eq!(thumbnail_mime(&vec![0xff; MAX_THUMBNAIL_SIZE + 1]), None);
    }

    #[test]
    fn auth_url_and_redirect() {
        let mut c = cfg();
        c.youtube_redirect_uri = "https://wfm.example/api/youtube/callback".into();
        let url = auth_url(&c, "state ok", &redirect_uri(&c, &HeaderMap::new()));
        assert!(url.contains("access_type=offline"));
        assert!(url.contains("prompt=consent"));
        assert!(url.contains("state=state%20ok"));
        assert!(url.contains("youtube%2Eupload"));
        assert!(url.contains("youtube%2Eforce%2Dssl"));
        c.youtube_redirect_uri.clear();
        let mut h = HeaderMap::new();
        h.insert(header::HOST, "school.example".parse().unwrap());
        h.insert("x-forwarded-proto", "https".parse().unwrap());
        assert_eq!(
            redirect_uri(&c, &h),
            "https://school.example/api/youtube/callback"
        );
    }

    #[test]
    fn responses_are_classified() {
        assert_eq!(
            classify(reqwest::StatusCode::BAD_REQUEST, "{}"),
            INVALID_METADATA
        );
        assert_eq!(
            classify(
                reqwest::StatusCode::BAD_REQUEST,
                "{\"error\":\"invalid_grant\"}"
            ),
            AUTH_REQUIRED
        );
        assert_eq!(
            classify(reqwest::StatusCode::FORBIDDEN, "quotaExceeded"),
            QUOTA_EXCEEDED
        );
        assert_eq!(
            classify(reqwest::StatusCode::BAD_REQUEST, "invalidImage"),
            INVALID_THUMBNAIL
        );
        assert_eq!(
            classify(reqwest::StatusCode::UNAUTHORIZED, ""),
            AUTH_REQUIRED
        );
        assert_eq!(
            classify(reqwest::StatusCode::UNSUPPORTED_MEDIA_TYPE, ""),
            UNSUPPORTED_FILE_TYPE
        );
        assert_eq!(
            classify(reqwest::StatusCode::INTERNAL_SERVER_ERROR, ""),
            YOUTUBE_API
        );
    }

    #[test]
    fn serialization_redacts_secrets() {
        let conn = ProviderAccount {
            user_id: "u".into(),
            id: "account-1".into(),
            provider: crate::youtube::KIND.into(),
            access_token_enc: "access".into(),
            refresh_token_enc: "refresh".into(),
            expires_at: 1,
            scope: SCOPE.into(),
            external_id: String::new(),
            external_title: String::new(),
            avatar_url: String::new(),
            connected_at: 1,
            updated_at: 1,
        };
        let json = serde_json::to_value(&conn).unwrap();
        assert_eq!(json["avatarUrl"], "");
        assert!(json.get("access_token_enc").is_none());
        assert!(json.get("refresh_token_enc").is_none());
        assert!(!json.to_string().contains("access"));
        assert!(!json.to_string().contains("refresh"));
        let upload = YouTubeUpload {
            id: "y".into(),
            user_id: "u".into(),
            project_id: "p".into(),
            render_id: "r".into(),
            account_id: String::new(),
            parent_id: String::new(),
            source_path: "Exports/a.mp4".into(),
            title: "a".into(),
            description: String::new(),
            privacy: "private".into(),
            show_on_wfm: false,
            status: "queued".into(),
            progress: 0.0,
            error: String::new(),
            upload_url_enc: "session".into(),
            video_id: String::new(),
            thumbnail_mime: String::new(),
            thumbnail_size: 0,
            thumbnail_hash: String::new(),
            attempts: 0,
            created_at: 1,
            updated_at: 1,
            finished_at: 0,
        };
        let json = serde_json::to_value(&upload).unwrap();
        assert!(json.get("upload_url_enc").is_none());
        assert!(!json.to_string().contains("session"));
    }
    #[derive(Default)]
    struct MockGoogle {
        origin: String,
        forms: std::sync::Mutex<Vec<std::collections::HashMap<String, String>>>,
        revoked: std::sync::Mutex<Vec<String>>,
        metadata: std::sync::Mutex<Vec<Value>>,
        updates: std::sync::Mutex<Vec<Value>>,
        thumbnails: std::sync::Mutex<Vec<(String, String, Vec<u8>)>>,
        uploads: std::sync::Mutex<Vec<(String, usize)>>,
        active_uploads: std::sync::atomic::AtomicUsize,
        max_uploads: std::sync::atomic::AtomicUsize,
        upload_gate: std::sync::Mutex<Option<Arc<tokio::sync::Barrier>>>,
        invalid_refresh: bool,
        processing: std::sync::Mutex<String>,
    }

    async fn mock_token(
        axum::extract::State(mock): axum::extract::State<Arc<MockGoogle>>,
        axum::Form(form): axum::Form<std::collections::HashMap<String, String>>,
    ) -> axum::response::Response {
        use axum::response::IntoResponse;
        let grant = form.get("grant_type").cloned().unwrap_or_default();
        mock.forms.lock().unwrap().push(form);
        if mock.invalid_refresh && grant == "refresh_token" {
            return (
                reqwest::StatusCode::BAD_REQUEST,
                axum::Json(json!({"error": "invalid_grant"})),
            )
                .into_response();
        }
        let mut out = json!({
            "access_token": "access-1",
            "expires_in": 3600,
            "scope": SCOPE,
        });
        if grant == "authorization_code" {
            out["refresh_token"] = json!("refresh-1");
        }
        axum::Json(out).into_response()
    }

    async fn mock_channels() -> axum::Json<Value> {
        axum::Json(json!({
            "items": [{
                "id": "channel-1",
                "snippet": {
                    "title": "School Channel",
                    "thumbnails": {"high": {"url": "https://example.test/avatar.jpg"}}
                }
            }]
        }))
    }

    async fn mock_videos_post(
        axum::extract::State(mock): axum::extract::State<Arc<MockGoogle>>,
        axum::Json(value): axum::Json<Value>,
    ) -> axum::response::Response {
        use axum::response::IntoResponse;
        mock.metadata.lock().unwrap().push(value);
        let mut response = axum::Json(json!({})).into_response();
        response.headers_mut().insert(
            header::LOCATION,
            format!("{}/upload/session", mock.origin).parse().unwrap(),
        );
        response
    }

    async fn mock_videos_get(
        axum::extract::State(mock): axum::extract::State<Arc<MockGoogle>>,
    ) -> axum::Json<Value> {
        let status = mock.processing.lock().unwrap().clone();
        axum::Json(json!({
            "items": [{
                "id": "video-1",
                "snippet": {
                    "title": "Current title",
                    "description": "Current description",
                    "categoryId": "22",
                    "tags": ["school", "film"],
                    "defaultLanguage": "en",
                    "defaultAudioLanguage": "en"
                },
                "status": {
                    "uploadStatus": status,
                    "license": "youtube",
                    "embeddable": true,
                    "publicStatsViewable": true,
                    "selfDeclaredMadeForKids": false,
                    "containsSyntheticMedia": false
                }
            }]
        }))
    }

    async fn mock_videos_put(
        axum::extract::State(mock): axum::extract::State<Arc<MockGoogle>>,
        axum::Json(value): axum::Json<Value>,
    ) -> axum::Json<Value> {
        mock.updates.lock().unwrap().push(value.clone());
        axum::Json(value)
    }

    async fn mock_thumbnail_set(
        axum::extract::State(mock): axum::extract::State<Arc<MockGoogle>>,
        axum::extract::Query(q): axum::extract::Query<std::collections::HashMap<String, String>>,
        headers: HeaderMap,
        body: Bytes,
    ) -> axum::Json<Value> {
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
        axum::Json(json!({"items": []}))
    }

    async fn mock_upload(
        axum::extract::State(mock): axum::extract::State<Arc<MockGoogle>>,
        headers: HeaderMap,
        body: Bytes,
    ) -> axum::response::Response {
        use axum::response::IntoResponse;
        let range = headers
            .get("Content-Range")
            .and_then(|v| v.to_str().ok())
            .unwrap_or("")
            .to_string();
        if range.starts_with("bytes */") {
            let mut response = reqwest::StatusCode::from_u16(308).unwrap().into_response();
            response
                .headers_mut()
                .insert(header::RANGE, "bytes=0-0".parse().unwrap());
            return response;
        }
        let active = mock
            .active_uploads
            .fetch_add(1, std::sync::atomic::Ordering::SeqCst)
            + 1;
        mock.max_uploads
            .fetch_max(active, std::sync::atomic::Ordering::SeqCst);
        let gate = mock.upload_gate.lock().unwrap().clone();
        if let Some(gate) = gate {
            let _ = tokio::time::timeout(Duration::from_millis(500), gate.wait()).await;
        }
        mock.active_uploads
            .fetch_sub(1, std::sync::atomic::Ordering::SeqCst);
        mock.uploads.lock().unwrap().push((range, body.len()));
        axum::Json(json!({"id": "video-1"})).into_response()
    }

    async fn mock_revoke(
        axum::extract::State(mock): axum::extract::State<Arc<MockGoogle>>,
        axum::extract::Query(q): axum::extract::Query<std::collections::HashMap<String, String>>,
    ) -> axum::Json<Value> {
        mock.revoked
            .lock()
            .unwrap()
            .push(q.get("token").cloned().unwrap_or_default());
        axum::Json(json!({"ok": true}))
    }

    async fn mock_google(invalid_refresh: bool) -> (String, Arc<MockGoogle>) {
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let origin = format!("http://{addr}");
        let mock = Arc::new(MockGoogle {
            origin: origin.clone(),
            invalid_refresh,
            processing: std::sync::Mutex::new("processed".into()),
            ..Default::default()
        });
        let app = axum::Router::new()
            .route("/token", axum::routing::post(mock_token))
            .route("/channels", axum::routing::get(mock_channels))
            .route(
                "/videos",
                axum::routing::get(mock_videos_get)
                    .post(mock_videos_post)
                    .put(mock_videos_put),
            )
            .route("/thumbnails/set", axum::routing::post(mock_thumbnail_set))
            .route("/upload/session", axum::routing::put(mock_upload))
            .route("/revoke", axum::routing::post(mock_revoke))
            .with_state(mock.clone());
        tokio::spawn(async move {
            axum::serve(listener, app).await.unwrap();
        });
        (origin, mock)
    }

    fn youtube_test_state(dir: &std::path::Path, mut cfg: crate::config::Config) -> Arc<AppState> {
        use std::collections::{HashMap, HashSet};
        use std::sync::{Mutex, RwLock};
        cfg.data_dir = dir.to_path_buf();
        Arc::new(AppState {
            cfg,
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

    fn test_user() -> crate::model::User {
        crate::model::User {
            id: "user-1".into(),
            username: "student".into(),
            display_name: "Student".into(),
            role: crate::model::Role::Student,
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
        }
    }

    fn test_project() -> crate::model::Project {
        crate::model::Project {
            id: "project-1".into(),
            owner_id: "user-1".into(),
            name: "project".into(),
            display_name: "Project".into(),
            dir: "project-dir".into(),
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
        }
    }

    async fn fixture(
        base: &str,
        upload_url: String,
        status: &str,
    ) -> (Arc<AppState>, YouTubeUpload) {
        let dir = std::env::temp_dir().join(format!("wfm-youtube-{}", crate::model::new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut c = cfg();
        c.youtube_api_base = base.into();
        c.youtube_oauth_base = base.into();
        c.youtube_upload_base = base.into();
        let state = youtube_test_state(&dir, c);
        let user = test_user();
        let project = test_project();
        state.db.create_user(&user, "h").await.unwrap();
        state.db.create_project(&project).await.unwrap();
        let bytes = b"video";
        let hash = hex::encode(Sha256::digest(bytes));
        let key = crate::cas::object_key(&hash);
        let disk = dir.join("blobs").join(&key);
        std::fs::create_dir_all(disk.parent().unwrap()).unwrap();
        std::fs::write(disk, bytes).unwrap();
        state
            .db
            .file_ref_put(
                &project.id,
                "Exports/final.mp4",
                &hash,
                bytes.len() as u64,
                1,
                "r",
                false,
            )
            .await
            .unwrap();
        let conn = ProviderAccount {
            user_id: user.id.clone(),
            id: "account-1".into(),
            provider: crate::youtube::KIND.into(),
            access_token_enc: encrypt_secret(&state.cfg, "old-access").unwrap(),
            refresh_token_enc: encrypt_secret(&state.cfg, "refresh-1").unwrap(),
            expires_at: 0,
            scope: SCOPE.into(),
            external_id: String::new(),
            external_title: String::new(),
            avatar_url: String::new(),
            connected_at: 1,
            updated_at: 1,
        };
        state.db.provider_account_put(&conn).await.unwrap();
        let upload = YouTubeUpload {
            id: "upload-1".into(),
            user_id: user.id.clone(),
            project_id: project.id.clone(),
            render_id: "render-1".into(),
            account_id: String::new(),
            parent_id: String::new(),
            source_path: "Exports/final.mp4".into(),
            title: "Final".into(),
            description: "Description".into(),
            privacy: "unlisted".into(),
            show_on_wfm: false,
            status: status.into(),
            progress: 0.0,
            error: String::new(),
            upload_url_enc: upload_url,
            video_id: String::new(),
            thumbnail_mime: String::new(),
            thumbnail_size: 0,
            thumbnail_hash: String::new(),
            attempts: 0,
            created_at: 1,
            updated_at: 1,
            finished_at: 0,
        };
        state.db.youtube_upload_create(&upload).await.unwrap();
        (state, upload)
    }

    async fn drain_uploads(state: &Arc<AppState>) {
        let tasks = UploadTasks::default();
        tasks.run_once(state).await;
        tasks.wait_idle().await;
    }

    #[tokio::test]
    async fn oauth_completion_persists_only_encrypted_tokens() {
        let (base, mock) = mock_google(false).await;
        let (state, upload) = fixture(&base, String::new(), AUTH_REQUIRED).await;
        let conn = complete_oauth(&state, "user-1", "code", &format!("{base}/callback"))
            .await
            .unwrap();
        assert_eq!(conn.external_title, "School Channel");
        assert_eq!(conn.avatar_url, "https://example.test/avatar.jpg");
        let requeued = state.db.youtube_upload_by_id(&upload.id).await.unwrap();
        assert_eq!(requeued.status, "queued");
        assert_eq!(requeued.attempts, 0);
        let stored = state
            .db
            .provider_accounts_for("user-1", KIND)
            .await
            .unwrap()
            .remove(0);
        assert_ne!(stored.access_token_enc, "access-1");
        assert_ne!(stored.refresh_token_enc, "refresh-1");
        assert_eq!(
            decrypt_secret(&state.cfg, &stored.access_token_enc).unwrap(),
            "access-1"
        );
        assert_eq!(
            decrypt_secret(&state.cfg, &stored.refresh_token_enc).unwrap(),
            "refresh-1"
        );
        assert_eq!(
            mock.forms.lock().unwrap()[0]["grant_type"],
            "authorization_code"
        );
    }

    #[tokio::test]
    async fn refresh_profiles_stores_the_channel_avatar() {
        let (base, _mock) = mock_google(false).await;
        let (state, _) = fixture(&base, String::new(), "queued").await;
        let mut account = state.db.provider_account_by_id("account-1").await.unwrap();
        account.access_token_enc = "nope".into();
        account.refresh_token_enc = "nope".into();
        account.avatar_url.clear();
        account.external_title.clear();
        state.db.provider_account_put(&account).await.unwrap();
        refresh_profiles(&state, "user-1").await.unwrap();
        let skipped = state.db.provider_account_by_id("account-1").await.unwrap();
        assert!(skipped.avatar_url.is_empty());
        let mut ready = skipped;
        ready.access_token_enc = encrypt_secret(&state.cfg, "access-1").unwrap();
        ready.refresh_token_enc = encrypt_secret(&state.cfg, "refresh-1").unwrap();
        ready.expires_at = crate::auth::AppState::now() + 3600;
        state.db.provider_account_put(&ready).await.unwrap();
        refresh_profiles(&state, "missing").await.unwrap();
        refresh_profiles(&state, "user-1").await.unwrap();
        let stored = state.db.provider_account_by_id("account-1").await.unwrap();
        assert_eq!(stored.avatar_url, "https://example.test/avatar.jpg");
        assert_eq!(stored.external_title, "School Channel");
        assert_eq!(stored.external_id, "channel-1");
    }

    #[tokio::test]
    async fn upload_refreshes_streams_resumably_and_reaches_published() {
        let (base, mock) = mock_google(false).await;
        let (state, upload) = fixture(&base, String::new(), "queued").await;
        let thumb = b"\x89PNG\r\n\x1a\nthumbnail";
        let (mime, hash) = store_thumbnail(&state, &upload.id, thumb).await.unwrap();
        let mut with_thumbnail = upload.clone();
        with_thumbnail.thumbnail_mime = mime.into();
        with_thumbnail.thumbnail_size = thumb.len() as i64;
        with_thumbnail.thumbnail_hash = hash;
        state.db.youtube_upload_save(&with_thumbnail).await.unwrap();
        drain_uploads(&state).await;
        let got = state.db.youtube_upload_by_id(&upload.id).await.unwrap();
        assert_eq!(got.status, "published");
        assert_eq!(got.progress, 1.0);
        assert_eq!(got.video_id, "video-1");
        assert!(got.upload_url_enc.is_empty());
        assert_eq!(got.attempts, 1);
        assert_eq!(mock.forms.lock().unwrap()[0]["grant_type"], "refresh_token");
        assert_eq!(
            mock.metadata.lock().unwrap()[0]["snippet"]["title"],
            "Final"
        );
        assert_eq!(
            mock.metadata.lock().unwrap()[0]["status"]["privacyStatus"],
            "unlisted"
        );
        assert_eq!(mock.uploads.lock().unwrap().len(), 1);
        assert_eq!(mock.uploads.lock().unwrap()[0].0, "bytes 0-4/5");
        assert_eq!(mock.uploads.lock().unwrap()[0].1, 5);
        let thumbnails = mock.thumbnails.lock().unwrap();
        assert_eq!(thumbnails.len(), 1);
        assert_eq!(thumbnails[0].0, "video-1");
        assert_eq!(thumbnails[0].1, "image/png");
        assert_eq!(thumbnails[0].2, thumb);
        drop(thumbnails);
        let audit = state
            .db
            .audit_list(
                "project",
                None,
                &crate::store::AuditFilter {
                    action: "youtube_upload_published".into(),
                    limit: 10,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(audit.len(), 1);
    }

    #[tokio::test]
    async fn queued_uploads_run_concurrently_without_starting_duplicates() {
        let (base, mock) = mock_google(false).await;
        let (state, upload) = fixture(&base, String::new(), "queued").await;
        let mut project = test_project();
        project.id = "project-2".into();
        project.name = "project-2".into();
        project.display_name = "Project 2".into();
        project.dir = "project-dir-2".into();
        state.db.create_project(&project).await.unwrap();
        let bytes = b"video";
        let hash = hex::encode(Sha256::digest(bytes));
        state
            .db
            .file_ref_put(
                &project.id,
                "Exports/final.mp4",
                &hash,
                bytes.len() as u64,
                1,
                "r2",
                false,
            )
            .await
            .unwrap();
        let mut second = upload.clone();
        second.id = "upload-2".into();
        second.project_id = project.id.clone();
        second.render_id = "render-2".into();
        state.db.youtube_upload_create(&second).await.unwrap();
        *mock.upload_gate.lock().unwrap() = Some(Arc::new(tokio::sync::Barrier::new(2)));

        let tasks = UploadTasks::default();
        tasks.run_once(&state).await;
        tasks.run_once(&state).await;
        tasks.wait_idle().await;

        assert_eq!(
            mock.max_uploads.load(std::sync::atomic::Ordering::SeqCst),
            2
        );
        assert_eq!(mock.uploads.lock().unwrap().len(), 2);
        for id in [&upload.id, &second.id] {
            assert_eq!(
                state.db.youtube_upload_by_id(id).await.unwrap().status,
                "published"
            );
        }
    }

    #[tokio::test]
    async fn metadata_update_preserves_existing_video_settings() {
        let (base, mock) = mock_google(false).await;
        let (state, mut upload) = fixture(&base, String::new(), "published").await;
        upload.video_id = "video-1".into();
        update_video_metadata(&state, &upload, "New title", "New description", "public")
            .await
            .unwrap();
        let sent = mock.updates.lock().unwrap()[0].clone();
        assert_eq!(sent["id"], "video-1");
        assert_eq!(sent["snippet"]["title"], "New title");
        assert_eq!(sent["snippet"]["description"], "New description");
        assert_eq!(sent["snippet"]["categoryId"], "22");
        assert_eq!(sent["snippet"]["tags"], json!(["school", "film"]));
        assert_eq!(sent["snippet"]["defaultLanguage"], "en");
        assert_eq!(sent["status"]["privacyStatus"], "public");
        assert_eq!(sent["status"]["license"], "youtube");
        assert_eq!(sent["status"]["embeddable"], true);
        assert_eq!(sent["status"]["publicStatsViewable"], true);
        assert_eq!(mock.forms.lock().unwrap()[0]["grant_type"], "refresh_token");
    }

    #[tokio::test]
    async fn saved_session_resumes_after_the_first_byte() {
        let (base, mock) = mock_google(false).await;
        let encrypted_url = {
            let c = cfg();
            encrypt_secret(&c, &format!("{base}/upload/session")).unwrap()
        };
        let (state, upload) = fixture(&base, encrypted_url, "uploading").await;
        drain_uploads(&state).await;
        assert_eq!(mock.uploads.lock().unwrap()[0].0, "bytes 1-4/5");
        assert_eq!(mock.uploads.lock().unwrap()[0].1, 4);
        let got = state.db.youtube_upload_by_id(&upload.id).await.unwrap();
        assert_eq!(got.status, "published");
    }

    #[tokio::test]
    async fn invalid_refresh_marks_reconnect_and_audits_failure() {
        let (base, _mock) = mock_google(true).await;
        let (state, upload) = fixture(&base, String::new(), "queued").await;
        drain_uploads(&state).await;
        let got = state.db.youtube_upload_by_id(&upload.id).await.unwrap();
        assert_eq!(got.status, AUTH_REQUIRED);
        assert_eq!(got.error, AUTH_REQUIRED);
        assert!(got.finished_at > 0);
        let audit = state
            .db
            .audit_list(
                "project",
                None,
                &crate::store::AuditFilter {
                    action: "youtube_upload_failed".into(),
                    limit: 10,
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert_eq!(audit.len(), 1);
        assert_eq!(audit[0].detail, AUTH_REQUIRED);
    }

    #[tokio::test]
    async fn auth_failure_keeps_the_resumable_session() {
        let (base, _mock) = mock_google(false).await;
        let encrypted_url = {
            let c = cfg();
            encrypt_secret(&c, &format!("{base}/upload/session")).unwrap()
        };
        let (state, upload) = fixture(&base, encrypted_url, "uploading").await;
        state.db.provider_account_delete("account-1").await.unwrap();
        drain_uploads(&state).await;
        let got = state.db.youtube_upload_by_id(&upload.id).await.unwrap();
        assert_eq!(got.status, AUTH_REQUIRED);
        assert!(!got.upload_url_enc.is_empty());
    }

    #[tokio::test]
    async fn revocation_uses_the_refresh_token() {
        let (base, mock) = mock_google(false).await;
        let mut c = cfg();
        c.youtube_oauth_base = base;
        let conn = ProviderAccount {
            user_id: "u".into(),
            id: "account-1".into(),
            provider: crate::youtube::KIND.into(),
            access_token_enc: encrypt_secret(&c, "access-1").unwrap(),
            refresh_token_enc: encrypt_secret(&c, "refresh-1").unwrap(),
            expires_at: 1,
            scope: SCOPE.into(),
            external_id: String::new(),
            external_title: String::new(),
            avatar_url: String::new(),
            connected_at: 1,
            updated_at: 1,
        };
        revoke_connection(&c, &conn).await;
        assert_eq!(mock.revoked.lock().unwrap().as_slice(), ["refresh-1"]);
    }
}
