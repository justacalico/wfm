use std::path::PathBuf;

#[derive(Clone)]
pub struct Config {
    pub addr: String,
    pub data_dir: PathBuf,
    pub web_dir: Option<PathBuf>,
    pub filmcraft_dir: Option<PathBuf>,
    pub scriptcraft_dir: Option<PathBuf>,
    pub deckcraft_dir: Option<PathBuf>,
    pub max_upload: u64,
    pub secure_cookies: bool,
    /// Deployment-pinned HTTPS enforcement: Some pins the setting and greys it
    /// out for the owner, None leaves it to the settings page.
    pub enforce_https: Option<bool>,
    pub cors_origins: Vec<String>,
    pub filmcraft_cli: String,
    pub ffmpeg: String,
    pub db_url: Option<String>,
    pub session_ttl: i64,
    pub audit_days: i64,
    pub lock_ttl: i64,
    pub worker: Option<WorkerCfg>,
    pub media_kind: String,
    pub media_path: Option<PathBuf>,
    pub s3_endpoint: String,
    pub s3_region: String,
    pub s3_bucket: String,
    pub s3_access: String,
    pub s3_secret: String,
    pub s3_prefix: String,
    pub media_nodes: Vec<MediaNodeCfg>,
    pub media_mode: String,
    pub trusted_proxies: Vec<ipnet::IpNet>,
    pub youtube_client_id: String,
    pub youtube_client_secret: String,
    pub youtube_redirect_uri: String,
    pub youtube_token_key: String,
    pub youtube_api_base: String,
    pub youtube_oauth_base: String,
    pub youtube_upload_base: String,
}

#[derive(Clone, serde::Deserialize)]
pub struct MediaNodeCfg {
    #[serde(default)]
    pub name: String,
    pub kind: String,
    #[serde(default)]
    pub path: Option<PathBuf>,
    #[serde(default)]
    pub s3_endpoint: String,
    #[serde(default)]
    pub s3_region: String,
    #[serde(default)]
    pub s3_bucket: String,
    #[serde(default)]
    pub s3_access: String,
    #[serde(default)]
    pub s3_secret: String,
    #[serde(default)]
    pub s3_prefix: String,
}

#[derive(Clone)]
pub struct WorkerCfg {
    pub server: String,
    pub token: String,
    pub name: String,
    pub filmcraft_cli: String,
    pub work_dir: PathBuf,
}

fn env(name: &str, def: &str) -> String {
    std::env::var(name).unwrap_or_else(|_| def.to_string())
}

/// filmcraft-cli must be the WFM-patched build. A bare name resolves next to
/// the server executable, never PATH, so an official FilmCraft install's
/// `/usr/bin/filmcraft-cli` can never be picked up by accident.
fn cli_path(name: &str) -> String {
    if name.contains('/') || name.contains('\\') {
        return name.to_string();
    }
    let name = if cfg!(windows) {
        format!("{name}.exe")
    } else {
        name.to_string()
    };
    std::env::current_exe()
        .ok()
        .and_then(|exe| exe.parent().map(|d| d.join(&name)))
        .map(|p| p.to_string_lossy().into_owned())
        .unwrap_or(name)
}

fn env_int(name: &str, def: i64) -> i64 {
    std::env::var(name)
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(def)
}

fn env_bool(name: &str, def: bool) -> bool {
    std::env::var(name)
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(def)
}

fn env_opt_bool(name: &str) -> Result<Option<bool>, String> {
    match std::env::var(name).ok().filter(|v| !v.is_empty()) {
        None => Ok(None),
        Some(v) => match v.to_ascii_lowercase().as_str() {
            "1" | "true" | "on" | "yes" => Ok(Some(true)),
            "0" | "false" | "off" | "no" => Ok(Some(false)),
            _ => Err(format!("{name}: expected true or false")),
        },
    }
}

impl Config {
    pub fn projects_dir(&self) -> PathBuf {
        self.data_dir.join("projects")
    }

    pub fn db_path(&self) -> PathBuf {
        self.data_dir.join("wfm.db")
    }

    pub fn effective_db_url(&self) -> String {
        self.db_url
            .clone()
            .unwrap_or_else(|| format!("sqlite:{}", self.db_path().display()))
    }

    pub fn load() -> Result<Config, String> {
        let args: Vec<String> = std::env::args().collect();
        let mut c = Config {
            addr: env("WFM_ADDR", ":8080"),
            data_dir: PathBuf::from(env("WFM_DATA", "wfm-data")),
            web_dir: std::env::var("WFM_WEB_DIR").ok().map(PathBuf::from),
            filmcraft_dir: std::env::var("WFM_FILMCRAFT_DIR")
                .ok()
                .map(PathBuf::from)
                .or_else(|| {
                    let d = PathBuf::from("filmcraft");
                    d.is_dir().then_some(d)
                }),
            scriptcraft_dir: std::env::var("WFM_SCRIPTCRAFT_DIR")
                .ok()
                .map(PathBuf::from)
                .or_else(|| {
                    let d = PathBuf::from("scriptcraft");
                    d.is_dir().then_some(d)
                }),
            deckcraft_dir: std::env::var("WFM_DECKCRAFT_DIR")
                .ok()
                .map(PathBuf::from)
                .or_else(|| {
                    let d = PathBuf::from("deckcraft");
                    d.is_dir().then_some(d)
                }),
            max_upload: env_int("WFM_MAX_UPLOAD_MB", 4096) as u64 * 1024 * 1024,
            secure_cookies: env_bool("WFM_SECURE_COOKIES", false),
            enforce_https: env_opt_bool("WFM_ENFORCE_HTTPS")?,
            cors_origins: env("WFM_CORS_ORIGINS", "")
                .split(',')
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty())
                .collect(),
            filmcraft_cli: cli_path(&env("WFM_FILMCRAFT_CLI", "filmcraft-cli")),
            ffmpeg: env("WFM_FFMPEG", "ffmpeg"),
            db_url: std::env::var("WFM_DB").ok().filter(|s| !s.is_empty()),
            session_ttl: env_int("WFM_SESSION_DAYS", 7) * 86400,
            audit_days: env_int("WFM_AUDIT_DAYS", 0),
            lock_ttl: env_int("WFM_LOCK_TTL", 45),
            media_kind: env("WFM_MEDIA", "local"),
            media_path: std::env::var("WFM_MEDIA_PATH").ok().map(PathBuf::from),
            s3_endpoint: env("WFM_S3_ENDPOINT", "http://localhost:9000"),
            s3_region: env("WFM_S3_REGION", "us-east-1"),
            s3_bucket: env("WFM_S3_BUCKET", "wfm"),
            s3_access: env("WFM_S3_ACCESS_KEY", "rustfsadmin"),
            s3_secret: env("WFM_S3_SECRET_KEY", "rustfsadminsecret"),
            s3_prefix: env("WFM_S3_PREFIX", ""),
            media_nodes: std::env::var("WFM_MEDIA_NODES")
                .ok()
                .filter(|s| !s.is_empty())
                .map(|s| serde_json::from_str(&s).map_err(|e| format!("WFM_MEDIA_NODES: {e}")))
                .transpose()?
                .unwrap_or_default(),
            media_mode: env("WFM_MEDIA_MODE", "spread"),
            trusted_proxies: crate::auth::parse_nets(&env("WFM_TRUSTED_PROXIES", ""))
                .unwrap_or_default(),
            youtube_client_id: env("WFM_YOUTUBE_CLIENT_ID", ""),
            youtube_client_secret: env("WFM_YOUTUBE_CLIENT_SECRET", ""),
            youtube_redirect_uri: env("WFM_YOUTUBE_REDIRECT_URI", ""),
            youtube_token_key: env("WFM_YOUTUBE_TOKEN_KEY", ""),
            youtube_api_base: env(
                "WFM_YOUTUBE_API_BASE",
                "https://youtube.googleapis.com/youtube/v3",
            ),
            youtube_oauth_base: env("WFM_YOUTUBE_OAUTH_BASE", "https://oauth2.googleapis.com"),
            youtube_upload_base: env(
                "WFM_YOUTUBE_UPLOAD_BASE",
                "https://youtube.googleapis.com/upload/youtube/v3",
            ),
            worker: None,
        };

        let mut i = 1;
        while i < args.len() {
            let next = |i: &mut usize| -> Result<String, String> {
                *i += 1;
                args.get(*i)
                    .cloned()
                    .ok_or_else(|| format!("missing value for {}", args[*i - 1]))
            };
            match args[i].as_str() {
                "--addr" => c.addr = next(&mut i)?,
                "--data" => c.data_dir = PathBuf::from(next(&mut i)?),
                "--web-dir" => c.web_dir = Some(PathBuf::from(next(&mut i)?)),
                "--filmcraft-dir" => c.filmcraft_dir = Some(PathBuf::from(next(&mut i)?)),
                "--scriptcraft-dir" => c.scriptcraft_dir = Some(PathBuf::from(next(&mut i)?)),
                "--deckcraft-dir" => c.deckcraft_dir = Some(PathBuf::from(next(&mut i)?)),
                "--max-upload-mb" => {
                    c.max_upload =
                        next(&mut i)?.parse::<u64>().map_err(|e| e.to_string())? * 1024 * 1024
                }
                "--secure-cookies" => c.secure_cookies = true,
                "--enforce-https" => c.enforce_https = Some(true),
                "--no-enforce-https" => c.enforce_https = Some(false),
                "--cors-origins" => {
                    c.cors_origins = next(&mut i)?
                        .split(',')
                        .map(|s| s.trim().to_string())
                        .filter(|s| !s.is_empty())
                        .collect()
                }
                "--filmcraft-cli" => c.filmcraft_cli = cli_path(&next(&mut i)?),
                "--ffmpeg" => c.ffmpeg = next(&mut i)?,
                "--db" => c.db_url = Some(next(&mut i)?),
                "--media" => c.media_kind = next(&mut i)?,
                "--media-path" => c.media_path = Some(PathBuf::from(next(&mut i)?)),
                "--s3-endpoint" => c.s3_endpoint = next(&mut i)?,
                "--s3-region" => c.s3_region = next(&mut i)?,
                "--s3-bucket" => c.s3_bucket = next(&mut i)?,
                "--s3-access-key" => c.s3_access = next(&mut i)?,
                "--s3-secret-key" => c.s3_secret = next(&mut i)?,
                "--s3-prefix" => c.s3_prefix = next(&mut i)?,
                "--media-node" => {
                    let n: MediaNodeCfg = serde_json::from_str(&next(&mut i)?)
                        .map_err(|e| format!("--media-node: {e}"))?;
                    c.media_nodes.push(n);
                }
                "--media-mode" => c.media_mode = next(&mut i)?,
                "--session-days" => {
                    c.session_ttl = next(&mut i)?.parse::<i64>().map_err(|e| e.to_string())? * 86400
                }
                "--audit-days" => {
                    c.audit_days = next(&mut i)?.parse::<i64>().map_err(|e| e.to_string())?
                }
                "--lock-ttl" => {
                    c.lock_ttl = next(&mut i)?.parse::<i64>().map_err(|e| e.to_string())?
                }
                "--trusted-proxies" => c.trusted_proxies = crate::auth::parse_nets(&next(&mut i)?)?,
                "--worker" => {
                    let server = next(&mut i)?;
                    // Trailing positionals stop at the next flag: with
                    // WFM_WORKER_TOKEN set they are [NAME], otherwise
                    // [TOKEN] [NAME].
                    let mut extra: Vec<String> = Vec::new();
                    while let Some(a) = args.get(i + 1) {
                        if a.starts_with("--") {
                            break;
                        }
                        i += 1;
                        extra.push(a.clone());
                    }
                    let env_token = std::env::var("WFM_WORKER_TOKEN")
                        .ok()
                        .filter(|t| !t.is_empty());
                    let (token, name) = match (env_token, extra.as_slice()) {
                        (Some(t), []) => (t, "node".into()),
                        (Some(t), [n]) => (t, n.clone()),
                        (Some(_), _) => {
                            return Err("--worker: too many arguments".into());
                        }
                        (None, []) => {
                            return Err("--worker: missing token (arg or WFM_WORKER_TOKEN)".into());
                        }
                        (None, [t]) | (None, [t, _]) => {
                            eprintln!(
                                "wfm: warning: worker token on argv is visible in ps; \
                                 prefer WFM_WORKER_TOKEN"
                            );
                            (
                                t.clone(),
                                extra.get(1).cloned().unwrap_or_else(|| "node".into()),
                            )
                        }
                        (None, _) => {
                            return Err("--worker: too many arguments".into());
                        }
                    };
                    c.worker = Some(WorkerCfg {
                        server,
                        token,
                        name,
                        filmcraft_cli: c.filmcraft_cli.clone(),
                        work_dir: c.data_dir.join("worker"),
                    });
                }
                "--help" | "-h" => {
                    println!(
                        "wfm - Web Film Manager\n\
                         Usage: wfm [options]\n\
                         --addr ADDR            listen address (default :8080)\n\
                         --data DIR             data directory (default wfm-data)\n\
                         --web-dir DIR          serve app from DIR instead of embedded\n\
                         --filmcraft-dir DIR    serve filmcraft from DIR instead of embedded\n\
                         --max-upload-mb N      max upload request size in MiB (default 4096)\n\
                         --secure-cookies       mark cookies Secure (use behind HTTPS)\n\
                         --enforce-https        redirect HTTP to HTTPS (locks the setting)\n\
                         --no-enforce-https     disable HTTPS enforcement (locks the setting)\n\
                         --cors-origins LIST    extra allowed CORS origins\n\
                         --render-workers N     local render workers (default 1)\n\
                         --filmcraft-cli PATH   filmcraft-cli binary (a bare name resolves\n\
                                                next to the wfm binary, never PATH)\n\
                         --no-local-renders     disable local render processing\n\
                         --db URL               database url: sqlite (default) or postgres://\n\
                         --trusted-proxies LIST honor X-Forwarded-For from these proxies\n\
                         --worker URL [TOKEN] [NAME]  run as a remote render node\n\
                                                    (token via WFM_WORKER_TOKEN preferred)\n\
                         Env: WFM_ADDR WFM_DATA WFM_DB WFM_WEB_DIR WFM_FILMCRAFT_DIR WFM_SCRIPTCRAFT_DIR WFM_DECKCRAFT_DIR \
                         WFM_MAX_UPLOAD_MB WFM_SECURE_COOKIES WFM_CORS_ORIGINS \
                         WFM_FILMCRAFT_CLI \
                         WFM_ENFORCE_HTTPS WFM_SESSION_DAYS WFM_LOCK_TTL WFM_WORKER_TOKEN \
                         WFM_TRUSTED_PROXIES WFM_YOUTUBE_CLIENT_ID WFM_YOUTUBE_CLIENT_SECRET \
                         WFM_YOUTUBE_REDIRECT_URI WFM_YOUTUBE_TOKEN_KEY"
                    );
                    std::process::exit(0);
                }
                other => return Err(format!("unknown flag {other}")),
            }
            i += 1;
        }

        c.data_dir = c
            .data_dir
            .canonicalize()
            .unwrap_or_else(|_| c.data_dir.clone());
        std::fs::create_dir_all(c.projects_dir()).map_err(|e| e.to_string())?;
        Ok(c)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cli_path_resolves_bare_name_next_to_the_server_binary() {
        let got = PathBuf::from(cli_path("filmcraft-cli"));
        let want = std::env::current_exe()
            .unwrap()
            .parent()
            .unwrap()
            .join(if cfg!(windows) {
                "filmcraft-cli.exe"
            } else {
                "filmcraft-cli"
            });
        assert_eq!(got, want);
    }

    #[test]
    fn cli_path_never_goes_through_path() {
        let got = cli_path("filmcraft-cli");
        assert!(PathBuf::from(&got).is_absolute(), "{got}");
        assert_ne!(got, "/usr/bin/filmcraft-cli");
    }

    #[test]
    fn cli_path_keeps_explicit_paths() {
        assert_eq!(cli_path("/opt/wfm/filmcraft-cli"), "/opt/wfm/filmcraft-cli");
        assert_eq!(cli_path("bin/filmcraft-cli"), "bin/filmcraft-cli");
    }
}
