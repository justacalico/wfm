use std::collections::{HashSet, VecDeque};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{Duration, SystemTime};

use futures::StreamExt;
use serde_json::{json, Value};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader, Lines};
use tokio::process::{Child, ChildStdin, ChildStdout, Command};

use crate::auth::AppState;
use crate::files;
use crate::model::{
    RenderFormat, RenderJob, RenderSpec, RenderStageFile, INTERNAL_NODE_ID, INTERNAL_WORKER_NAME,
};

const JOB_LEASE: i64 = 90;
/// Give up on a command_run that produces no output for two lease periods;
/// without progress the lease lapses and the job is requeued anyway, so a
/// hung filmcraft-cli would only hold the worker slot forever.
const STALL: Duration = Duration::from_secs(2 * JOB_LEASE as u64);
const MCP_PROTOCOL: &str = "2024-11-05";
/// Upstream version the patched filmcraft-cli is built from.
pub const FILMCRAFT_VERSION: &str = include_str!("../../filmcraft/VERSION");

/// Log a warning at startup when the configured filmcraft-cli is not runnable
/// or reports a version other than the pinned patched build: an official
/// install's binary silently breaks renders and inspect.
pub async fn check_cli(cli: &str) {
    let out = Command::new(cli)
        .arg("--version")
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::null())
        .output()
        .await;
    let ver = out.ok().filter(|o| o.status.success()).and_then(|o| {
        String::from_utf8_lossy(&o.stdout)
            .split_whitespace()
            .nth(1)
            .map(str::to_owned)
    });
    match ver.as_deref() {
        Some(v) if v == FILMCRAFT_VERSION.trim() => {}
        Some(v) => tracing::warn!(
            "filmcraft-cli at {cli} reports {v}, expected {} (the WFM-patched build); renders may fail",
            FILMCRAFT_VERSION.trim()
        ),
        None => tracing::warn!(
            "filmcraft-cli at {cli} did not run; renders and inspect need the WFM-patched build"
        ),
    }
}

pub async fn export_formats(cli: &str) -> Result<Vec<RenderFormat>, String> {
    let run = Command::new(cli)
        .args(["exec", "export.formats", "--compact"])
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::piped())
        .kill_on_drop(true)
        .output();
    let out = match tokio::time::timeout(Duration::from_secs(20), run).await {
        Ok(Ok(out)) => out,
        Ok(Err(e)) => return Err(format!("run filmcraft-cli ({cli}): {e}")),
        Err(_) => return Err("filmcraft-cli format probe timed out".into()),
    };
    if !out.status.success() {
        let detail = String::from_utf8_lossy(&out.stderr)
            .trim()
            .chars()
            .take(300)
            .collect::<String>();
        return Err(if detail.is_empty() {
            format!("filmcraft-cli format probe failed ({})", out.status)
        } else {
            format!("filmcraft-cli format probe failed: {detail}")
        });
    }
    serde_json::from_slice(&out.stdout).map_err(|e| format!("format probe JSON: {e}"))
}

async fn probe_internal_formats(state: &Arc<AppState>) {
    let (formats, error) = match export_formats(&state.cfg.filmcraft_cli).await {
        Ok(formats) => (formats, String::new()),
        Err(e) => (Vec::new(), e.chars().take(500).collect()),
    };
    let json = serde_json::to_string(&formats).unwrap_or_else(|_| "[]".into());
    let _ = state
        .db
        .node_set_formats(INTERNAL_NODE_ID, &json, &error, AppState::now())
        .await;
}

/// Extensions wfm.html feeds to FilmCraft as project media; everything else
/// (project files, renders) is not staged for a render.
const MEDIA_EXTS: &[&str] = &[
    "mp4", "mov", "mkv", "webm", "avi", "mts", "m2ts", "mxf", "mp3", "wav", "aac", "flac", "ogg",
    "oga", "m4a", "opus", "png", "jpeg", "jpg", "webp", "gif", "tiff", "tif", "bmp", "srt", "vtt",
    "dng", "exr", "hdr",
];

fn is_media(name: &str) -> bool {
    name.rsplit('.')
        .next()
        .map(|e| MEDIA_EXTS.contains(&e.to_ascii_lowercase().as_str()))
        .unwrap_or(false)
}

/// Every file in the project (project-relative paths, recursive).
pub async fn project_files(
    s: &Arc<AppState>,
    project: &crate::model::Project,
) -> Result<Vec<String>, String> {
    Ok(crate::cas::project_entries(s, project)
        .await?
        .into_iter()
        .filter(|e| e.kind == "file")
        .map(|e| e.path)
        .collect())
}

/// The `/files/<name>` the web app registers a blob under, reproduced for a
/// staged copy: '/' and '\' become '_', and on collision the name gets
/// ` (n)` before the extension, in the order paths were registered.
pub fn stage_name(taken: &mut HashSet<String>, name: &str) -> String {
    let clean: String = name
        .chars()
        .map(|c| if c == '/' || c == '\\' { '_' } else { c })
        .collect();
    let (stem, ext) = match clean.rfind('.') {
        Some(i) if i > 0 => (clean[..i].to_string(), clean[i..].to_string()),
        _ => (clean.clone(), String::new()),
    };
    let mut n = 1;
    loop {
        let p = if n == 1 {
            clean.clone()
        } else {
            format!("{stem} ({n}){ext}")
        };
        if taken.insert(p.clone()) {
            return p;
        }
        n += 1;
    }
}

/// spec.media entries: media paths sorted (the order wfm.html registers them)
/// mapped to their `/files` staging names.
pub fn stage_media(paths: &[String]) -> Vec<RenderStageFile> {
    let mut taken = HashSet::new();
    let mut media: Vec<&String> = paths
        .iter()
        .filter(|p| is_media(p) && !p.starts_with("Exports/") && !p.ends_with(".fcproj"))
        .collect();
    media.sort();
    media
        .into_iter()
        .flat_map(|p| {
            // The client registers the whole cleaned path first, then the basename when it
            // differs (`host.rs` media-ref/media). Both consume a ` (n)` slot in registration
            // order, so reproduce both registrations or later numbers diverge.
            let clean: String = p
                .chars()
                .map(|c| if c == '/' || c == '\\' { '_' } else { c })
                .collect();
            let mut files = vec![RenderStageFile {
                name: stage_name(&mut taken, p),
                path: p.clone(),
            }];
            if let Some(base) = p.rsplit('/').next().filter(|b| *b != &clean) {
                files.push(RenderStageFile {
                    name: stage_name(&mut taken, base),
                    path: p.clone(),
                });
            }
            files
        })
        .collect()
}

/// Newline-delimited JSON-RPC client for `filmcraft-cli mcp` on stdio. The
/// child is killed when the client drops.
pub struct Mcp {
    child: Child,
    stdin: ChildStdin,
    stdout: Lines<BufReader<ChildStdout>>,
    stderr: Arc<std::sync::Mutex<VecDeque<String>>>,
    stderr_task: Option<tokio::task::JoinHandle<()>>,
    next_id: u64,
}

impl Mcp {
    /// Spawn `filmcraft-cli --project <fcproj> mcp` and do the MCP handshake.
    pub async fn spawn(cli: &str, project: &Path) -> Result<Mcp, String> {
        let mut cmd = Command::new(cli);
        cmd.arg("--project").arg(project);
        // FilmCraft exports allocate several large frames per Rayon worker, and glibc's
        // per-thread arenas retain those buffers after they are freed. Keep both bounded
        // unless the operator already chose values: otherwise a plain 4K H.264 export
        // can exceed 2 GiB before the first frame is written.
        if std::env::var_os("MALLOC_ARENA_MAX").is_none() {
            cmd.env("MALLOC_ARENA_MAX", "2");
        }
        if std::env::var_os("RAYON_NUM_THREADS").is_none() {
            cmd.env("RAYON_NUM_THREADS", "2");
        }
        let mut child = cmd
            .arg("mcp")
            .stdin(std::process::Stdio::piped())
            .stdout(std::process::Stdio::piped())
            .stderr(std::process::Stdio::piped())
            .kill_on_drop(true)
            .spawn()
            .map_err(|e| format!("spawn filmcraft-cli ({cli}): {e}"))?;
        let stdin = child.stdin.take().ok_or("no stdin")?;
        let stdout = child.stdout.take().ok_or("no stdout")?;
        let stderr_pipe = child.stderr.take().ok_or("no stderr")?;
        let stderr = Arc::new(std::sync::Mutex::new(VecDeque::new()));
        let stderr2 = stderr.clone();
        let stderr_task = tokio::spawn(async move {
            let mut lines = BufReader::new(stderr_pipe).lines();
            while let Ok(Some(line)) = lines.next_line().await {
                let line: String = line.chars().take(300).collect();
                let mut lines = stderr2.lock().unwrap_or_else(|e| e.into_inner());
                if lines.len() >= 12 {
                    lines.pop_front();
                }
                lines.push_back(line);
            }
        });
        let mut mcp = Mcp {
            child,
            stdin,
            stdout: BufReader::new(stdout).lines(),
            stderr,
            stderr_task: Some(stderr_task),
            next_id: 0,
        };
        mcp.request(
            "initialize",
            json!({
                "protocolVersion": MCP_PROTOCOL,
                "capabilities": {},
                "clientInfo": {"name": "wfm", "version": env!("CARGO_PKG_VERSION")},
            }),
        )
        .await?;
        mcp.send(&json!({"jsonrpc": "2.0", "method": "notifications/initialized"}))
            .await?;
        Ok(mcp)
    }

    async fn send(&mut self, v: &Value) -> Result<(), String> {
        let mut line = serde_json::to_string(v).map_err(|e| e.to_string())?;
        line.push('\n');
        self.stdin
            .write_all(line.as_bytes())
            .await
            .map_err(|e| format!("mcp write: {e}"))?;
        self.stdin
            .flush()
            .await
            .map_err(|e| format!("mcp write: {e}"))
    }

    async fn read_line(&mut self) -> Result<Value, String> {
        match self.stdout.next_line().await {
            Ok(Some(l)) => serde_json::from_str(&l).map_err(|e| format!("mcp read: {e}")),
            Ok(None) => Err(self.exited_error().await),
            Err(e) => Err(format!("mcp read: {e}")),
        }
    }

    async fn exited_error(&mut self) -> String {
        let status = match tokio::time::timeout(Duration::from_secs(2), self.child.wait()).await {
            Ok(Ok(status)) => format!(" ({status})"),
            _ => String::new(),
        };
        if let Some(task) = self.stderr_task.take() {
            let _ = tokio::time::timeout(Duration::from_secs(1), task).await;
        }
        let detail = self
            .stderr
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .cloned()
            .collect::<Vec<_>>()
            .join("; ");
        if detail.is_empty() {
            format!("filmcraft-cli exited{status}")
        } else {
            format!("filmcraft-cli exited{status}: {detail}")
        }
    }

    /// A request; notifications received while waiting are ignored.
    pub async fn request(&mut self, method: &str, params: Value) -> Result<Value, String> {
        self.next_id += 1;
        let id = self.next_id;
        self.send(&json!({"jsonrpc": "2.0", "id": id, "method": method, "params": params}))
            .await?;
        loop {
            let msg = self.read_line().await?;
            if msg.get("id").and_then(Value::as_u64) != Some(id) {
                continue;
            }
            if let Some(e) = msg.get("error") {
                return Err(e
                    .get("message")
                    .and_then(Value::as_str)
                    .unwrap_or("mcp error")
                    .to_string());
            }
            return Ok(msg.get("result").cloned().unwrap_or(Value::Null));
        }
    }

    /// `tools/call command_run` with a progress token; `on_progress` gets the
    /// fraction and status text. `stop` asks for cancellation (and the request
    /// is then aborted).
    pub async fn command_run(
        &mut self,
        command: &str,
        params: Value,
        mut on_progress: impl FnMut(f64, &str),
        stop: impl Fn() -> bool,
    ) -> Result<Value, String> {
        self.next_id += 1;
        let id = self.next_id;
        let token = format!("wfm-{id}");
        self.send(&json!({
            "jsonrpc": "2.0", "id": id, "method": "tools/call",
            "params": {"name": "command_run", "arguments": {"id": command, "params": params},
                       "_meta": {"progressToken": token}},
        }))
        .await?;
        let mut canceled = false;
        loop {
            if !canceled && stop() {
                canceled = true;
                let _ = self
                    .send(&json!({
                        "jsonrpc": "2.0", "method": "notifications/cancelled",
                        "params": {"requestId": id, "reason": "canceled"},
                    }))
                    .await;
            }
            let msg = match tokio::time::timeout(STALL, self.read_line()).await {
                Ok(m) => m?,
                Err(_) => return Err("render stalled".into()),
            };
            if msg.get("method").and_then(Value::as_str) == Some("notifications/progress") {
                let p = &msg["params"];
                if p.get("progressToken").and_then(Value::as_str) == Some(token.as_str()) {
                    let (done, total) = (
                        p["progress"].as_f64().unwrap_or(0.0),
                        p["total"].as_f64().unwrap_or(0.0),
                    );
                    let frac = if total > 0.0 {
                        (done / total).clamp(0.0, 0.999)
                    } else {
                        0.0
                    };
                    on_progress(frac, p["message"].as_str().unwrap_or(""));
                }
                continue;
            }
            if msg.get("id").and_then(Value::as_u64) != Some(id) {
                continue;
            }
            if canceled {
                return Err("canceled".into());
            }
            if let Some(e) = msg.get("error") {
                return Err(e
                    .get("message")
                    .and_then(Value::as_str)
                    .unwrap_or("mcp error")
                    .to_string());
            }
            let result = msg.get("result").cloned().unwrap_or(Value::Null);
            if result["isError"].as_bool() == Some(true) {
                let text = result["content"]
                    .as_array()
                    .and_then(|c| c.first())
                    .and_then(|c| c["text"].as_str())
                    .unwrap_or("command failed");
                return Err(text.to_string());
            }
            let text = result["content"]
                .as_array()
                .and_then(|c| c.first())
                .and_then(|c| c["text"].as_str())
                .unwrap_or("{}");
            return Ok(serde_json::from_str(text).unwrap_or(Value::Null));
        }
    }
}

/// Periodic maintenance: drop expired locks/sessions, requeue stale renders.
pub fn spawn_janitor(state: Arc<AppState>) {
    tokio::spawn(async move {
        let mut tick = tokio::time::interval(Duration::from_secs(20));
        let mut sweep = tokio::time::interval(Duration::from_secs(3600));
        loop {
            tokio::select! {
                _ = tick.tick() => {
                    let now = AppState::now();
                    let _ = state.db.clean_locks(now).await;
                    let _ = state.db.clean_sessions(now).await;
                    if state.cfg.audit_days > 0 {
                        let _ = state
                            .db
                            .audit_purge(now - state.cfg.audit_days * 86400)
                            .await;
                    }
                    // Read notifications live 30 days after being read;
                    // anything older than 90 days goes regardless.
                    let _ = state
                        .db
                        .notifications_purge(now - 30 * 86400, now - 90 * 86400)
                        .await;
                    let _ = state.db.job_requeue_stale(now).await;
                    let _ = state.db.job_fail_stale(now).await;
                    if let Ok(nodes) = state.db.nodes_newly_offline(now - 120).await {
                        if !nodes.is_empty() {
                            if let Ok(staff) = state.db.staff_ids().await {
                                for n in nodes {
                                    for uid in &staff {
                                        state
                                            .notify(
                                                uid,
                                                "node_offline",
                                                serde_json::json!({
                                                    "node": n.id,
                                                    "name": n.name,
                                                }),
                                            )
                                            .await;
                                    }
                                }
                            }
                        }
                    }
                    if let Ok(nodes) = state.db.node_list().await {
                        for n in nodes {
                            if !n.internal
                                && n.disabled
                                && n.disabled_at > 0
                                && n.disabled_at < now - 30 * 86400
                            {
                                let _ = state.db.node_delete(&n.id).await;
                            }
                        }
                    }
                    crate::auth::login_prune(&state.logins);
                    crate::auth::login_prune(&state.link_hits);
                    // Cancel flags only matter while a job runs; purge ids
                    // whose job reached a terminal state (or vanished) so the
                    // set cannot grow forever.
                    let ids: Vec<String> =
                        state.cancels.lock().unwrap().iter().cloned().collect();
                    for id in ids {
                        match state.db.job_by_id(&id).await {
                            Ok(j) if j.status == "running" => {}
                            _ => {
                                state.cancels.lock().unwrap().remove(&id);
                            }
                        }
                    }
                }
                _ = sweep.tick() => {
                    sweep_stale_dirs(&state.cfg.data_dir).await;
                    crate::proxies::cleanup(&state).await;
                    let now = AppState::now();
                    let stale: Vec<crate::auth::ChunkUpload> = {
                        let mut m = state.chunk_uploads.lock().unwrap();
                        let ids: Vec<String> = m
                            .iter()
                            .filter(|(_, u)| u.touched < now - 24 * 3600)
                            .map(|(k, _)| k.clone())
                            .collect();
                        ids.iter().filter_map(|i| m.remove(i)).collect()
                    };
                    for u in stale {
                        let _ = tokio::fs::remove_file(&u.tmp).await;
                        crate::auth::quota_release(&state, &u.owner, u.size);
                        crate::auth::upload_finish(&state, &u.user);
                    }
                    state
                        .handoffs
                        .lock()
                        .unwrap()
                        .retain(|_, (_, exp)| *exp > now);
                }
            }
        }
    });
}

/// Delete upload spool files and render/inspect/worker staging dirs that have
/// been untouched for a day; a kill mid-upload or mid-render leaves them
/// behind forever otherwise.
async fn sweep_stale_dirs(root: &Path) {
    let cutoff = SystemTime::now() - Duration::from_secs(24 * 3600);
    for d in ["tmp", "render", "inspect", "worker", "mcp"] {
        let mut rd = match tokio::fs::read_dir(root.join(d)).await {
            Ok(r) => r,
            Err(_) => continue,
        };
        while let Ok(Some(e)) = rd.next_entry().await {
            if let Some(t) = newest_mtime(&e.path()).await {
                if t < cutoff {
                    let _ = if e.file_type().await.map(|t| t.is_dir()).unwrap_or(false) {
                        tokio::fs::remove_dir_all(e.path()).await
                    } else {
                        tokio::fs::remove_file(e.path()).await
                    };
                }
            }
        }
    }
}

/// Most recent mtime anywhere under `p`, so a staging dir whose output file
/// is still being written counts as in-flight rather than stale.
async fn newest_mtime(p: &Path) -> Option<SystemTime> {
    let mut newest = tokio::fs::metadata(p).await.ok()?.modified().ok()?;
    let mut stack = vec![p.to_path_buf()];
    while let Some(d) = stack.pop() {
        if let Ok(mut rd) = tokio::fs::read_dir(&d).await {
            while let Ok(Some(e)) = rd.next_entry().await {
                if let Ok(md) = e.metadata().await {
                    if let Ok(t) = md.modified() {
                        if t > newest {
                            newest = t;
                        }
                    }
                    if md.is_dir() {
                        stack.push(e.path());
                    }
                }
            }
        }
    }
    Some(newest)
}

/// Download one project blob to `dest`.
pub async fn blob_download(
    b: &Arc<dyn crate::blobs::Blobs>,
    key: &str,
    dest: &Path,
) -> Result<(), String> {
    let (_len, mut stream) = b.get(key).await?;
    let mut f = tokio::fs::File::create(dest)
        .await
        .map_err(|e| e.to_string())?;
    while let Some(chunk) = stream.next().await {
        let chunk = chunk.map_err(|e| e.to_string())?;
        f.write_all(&chunk).await.map_err(|e| e.to_string())?;
    }
    Ok(())
}

/// The params for `file.exportMedia`: the job's params with the output path,
/// sequence and wait forced by the worker.
pub fn export_params(spec: &RenderSpec, out_path: &str) -> Value {
    let mut p = spec.params.clone();
    if !p.is_object() {
        p = json!({});
    }
    let o = p.as_object_mut().unwrap();
    o.insert("path".into(), json!(out_path));
    o.insert("wait".into(), json!(true));
    if spec.sequence > 0 {
        o.insert("sequence".into(), json!(spec.sequence));
    }
    p
}

/// Render a staged project with filmcraft-cli: relink staged media, export,
/// report progress, honour `stop`. Returns paths of produced output files.
pub async fn render_with_cli(
    cli: &str,
    dir: &Path,
    spec: &RenderSpec,
    on_progress: impl FnMut(f64, &str),
    stop: impl Fn() -> bool,
) -> Result<Vec<PathBuf>, String> {
    let files_dir = dir.join("files");
    let mut mcp = Mcp::spawn(cli, &dir.join(files::PROJECT_FILE)).await?;
    mcp.request(
        "tools/call",
        json!({"name": "command_run", "arguments": {"id": "media.autoRelink",
              "params": {"from": "/files", "to": files_dir.to_string_lossy()}}}),
    )
    .await?;
    let out_dir = dir.join("out");
    let _ = std::fs::create_dir_all(&out_dir);
    let before: HashSet<PathBuf> = std::fs::read_dir(&out_dir)
        .map(|d| d.flatten().map(|e| e.path()).collect())
        .unwrap_or_default();
    let params = export_params(spec, &out_dir.join("export.mp4").to_string_lossy());
    mcp.command_run("file.exportMedia", params, on_progress, stop)
        .await?;
    let mut produced: Vec<PathBuf> = std::fs::read_dir(&out_dir)
        .map_err(|e| e.to_string())?
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.is_file() && !before.contains(p))
        .collect();
    produced.sort();
    if produced.is_empty() {
        return Err("export produced no output".into());
    }
    Ok(produced)
}

pub fn spawn_internal_worker(state: Arc<AppState>) {
    tokio::spawn(async move { internal_worker_loop(state).await });
}

async fn internal_worker_loop(state: Arc<AppState>) {
    let mut next_probe = tokio::time::Instant::now();
    loop {
        if next_probe <= tokio::time::Instant::now() {
            probe_internal_formats(&state).await;
            next_probe = tokio::time::Instant::now() + Duration::from_secs(6 * 3600);
        }
        let enabled = state
            .db
            .node_by_id(INTERNAL_NODE_ID)
            .await
            .map(|n| !n.disabled)
            .unwrap_or(false);
        if !enabled {
            tokio::time::sleep(Duration::from_secs(3)).await;
            continue;
        }
        let _ = state.db.node_touch(INTERNAL_NODE_ID, AppState::now()).await;
        let job = match state.db.job_next_queued().await {
            Ok(Some(j)) => j,
            _ => {
                tokio::time::sleep(Duration::from_secs(3)).await;
                continue;
            }
        };
        let lease = AppState::now() + JOB_LEASE;
        match state
            .db
            .job_claim(&job.id, INTERNAL_WORKER_NAME, lease)
            .await
        {
            Ok(true) => run_internal_job(&state, &job).await,
            _ => continue,
        }
    }
}

async fn internal_progress(
    state: &Arc<AppState>,
    job_id: &str,
    progress: f64,
    status: &str,
) -> bool {
    let mine = state
        .db
        .job_progress(
            job_id,
            INTERNAL_WORKER_NAME,
            progress.clamp(0.0, 1.0),
            AppState::now() + JOB_LEASE,
            status,
        )
        .await
        .unwrap_or(false);
    if mine {
        let _ = state.db.node_touch(INTERNAL_NODE_ID, AppState::now()).await;
    }
    mine
}

async fn internal_job_active(state: &Arc<AppState>, job_id: &str) -> bool {
    state
        .db
        .job_by_id(job_id)
        .await
        .map(|j| j.status == "running" && j.worker == INTERNAL_WORKER_NAME)
        .unwrap_or(false)
}

async fn fail_internal_job(state: &Arc<AppState>, job: &RenderJob, error: String) {
    if !internal_job_active(state, &job.id).await {
        state.cancels.lock().unwrap().remove(&job.id);
        return;
    }
    let _ = state
        .db
        .job_finish(
            &job.id,
            INTERNAL_WORKER_NAME,
            "failed",
            &error,
            AppState::now(),
            "",
            "",
        )
        .await;
    let _ = state
        .db
        .lock_release(&job.project_id, "render", &job.id)
        .await;
    state.cancels.lock().unwrap().remove(&job.id);
    let project_name = state
        .db
        .project_by_id(&job.project_id)
        .await
        .map(|p| p.display_name)
        .unwrap_or_default();
    state
        .notify(
            &job.user_id,
            "render_failed",
            json!({
                "project": job.project_id,
                "projectName": project_name,
                "name": job.output_name,
                "error": error,
            }),
        )
        .await;
}

async fn render_output_valid(path: &Path, name: &str) -> Result<bool, String> {
    use tokio::io::AsyncReadExt;
    let mut f = tokio::fs::File::open(path)
        .await
        .map_err(|e| e.to_string())?;
    let mut head = [0u8; 512];
    let mut n = 0;
    while n < head.len() {
        match f.read(&mut head[n..]).await {
            Ok(0) => break,
            Ok(m) => n += m,
            Err(e) => return Err(e.to_string()),
        }
    }
    Ok(files::sniff_ok(&format!("Exports/{name}"), &head[..n]))
}

async fn run_internal_job(state: &Arc<AppState>, job: &RenderJob) {
    let project = match state.db.project_by_id(&job.project_id).await {
        Ok(p) => p,
        Err(_) => {
            fail_internal_job(state, job, "project gone".into()).await;
            return;
        }
    };
    let spec: RenderSpec = match serde_json::from_str(&job.spec) {
        Ok(s) => s,
        Err(e) => {
            fail_internal_job(state, job, format!("bad spec: {e}")).await;
            return;
        }
    };
    let stage = state.cfg.data_dir.join("render").join(&job.id);
    let _ = std::fs::remove_dir_all(&stage);
    if let Err(e) = std::fs::create_dir_all(stage.join("files")) {
        fail_internal_job(state, job, e.to_string()).await;
        return;
    }

    if !internal_progress(state, &job.id, 0.0, "staging project").await {
        let _ = std::fs::remove_dir_all(&stage);
        state.cancels.lock().unwrap().remove(&job.id);
        return;
    }
    let project_file = stage.join(files::PROJECT_FILE);
    if blob_download(
        &state.blobs,
        &crate::cas::read_key(state, &project, files::PROJECT_FILE)
            .await
            .unwrap_or_else(|_| format!("{}/{}", project.dir, files::PROJECT_FILE)),
        &project_file,
    )
    .await
    .is_err()
    {
        let _ = std::fs::remove_dir_all(&stage);
        fail_internal_job(
            state,
            job,
            "no saved FilmCraft project: open it in the editor once".into(),
        )
        .await;
        return;
    }
    let media_total = spec.media.len();
    for (i, media) in spec.media.iter().enumerate() {
        let status = format!("staging file {}/{}", i + 1, media_total);
        if !internal_progress(state, &job.id, 0.0, &status).await {
            let _ = std::fs::remove_dir_all(&stage);
            state.cancels.lock().unwrap().remove(&job.id);
            return;
        }
        let dest = stage.join("files").join(&media.name);
        if let Some(parent) = dest.parent() {
            let _ = std::fs::create_dir_all(parent);
        }
        if let Err(e) = blob_download(
            &state.blobs,
            &crate::cas::read_key(state, &project, &media.path)
                .await
                .unwrap_or_else(|_| format!("{}/{}", project.dir, media.path)),
            &dest,
        )
        .await
        {
            let _ = std::fs::remove_dir_all(&stage);
            fail_internal_job(state, job, e).await;
            return;
        }
    }

    let alive = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(true));
    let (state2, job_id, alive2) = (state.clone(), job.id.clone(), alive.clone());
    let mut last_report = std::time::Instant::now();
    let (state3, cancel_id) = (state.clone(), job.id.clone());
    let result = render_with_cli(
        &state.cfg.filmcraft_cli,
        &stage,
        &spec,
        move |progress, status| {
            if last_report.elapsed().as_secs() < 2 {
                return;
            }
            last_report = std::time::Instant::now();
            let (state, job_id, alive, status) = (
                state2.clone(),
                job_id.clone(),
                alive2.clone(),
                status.to_string(),
            );
            tokio::spawn(async move {
                let mine = internal_progress(&state, &job_id, progress, &status).await;
                alive.store(mine, std::sync::atomic::Ordering::Relaxed);
            });
        },
        move || {
            !alive.load(std::sync::atomic::Ordering::Relaxed)
                || state3.cancels.lock().unwrap().contains(&cancel_id)
        },
    )
    .await;
    let produced = match result {
        Ok(p) => p,
        Err(e) => {
            let _ = std::fs::remove_dir_all(&stage);
            fail_internal_job(state, job, e).await;
            return;
        }
    };
    if !internal_job_active(state, &job.id).await {
        let _ = std::fs::remove_dir_all(&stage);
        state.cancels.lock().unwrap().remove(&job.id);
        return;
    }

    let mut upload_total = 0u64;
    for file in &produced {
        match tokio::fs::metadata(file).await {
            Ok(m) => upload_total += m.len(),
            Err(e) => {
                let _ = std::fs::remove_dir_all(&stage);
                fail_internal_job(state, job, e.to_string()).await;
                return;
            }
        }
    }
    let upload_sent = std::sync::Arc::new(std::sync::atomic::AtomicU64::new(0));
    let upload_last = std::sync::Arc::new(std::sync::atomic::AtomicU64::new(0));
    let upload_start = std::time::Instant::now();
    let status = upload_status(0, upload_total, upload_start);
    if !internal_progress(state, &job.id, 0.0, &status).await {
        let _ = std::fs::remove_dir_all(&stage);
        state.cancels.lock().unwrap().remove(&job.id);
        return;
    }

    let out_name =
        files::valid_project_name_or_err(&job.output_name).unwrap_or_else(|_| "export".into());
    let multi = produced.len() > 1;
    let mut uploaded = Vec::new();
    for file in &produced {
        let ext = file
            .extension()
            .map(|e| format!(".{}", e.to_string_lossy()))
            .unwrap_or_default();
        let base = file
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default();
        let name = if multi {
            base
        } else {
            format!("{out_name}{ext}")
        };
        let len = match tokio::fs::metadata(file).await {
            Ok(m) => m.len(),
            Err(e) => {
                let _ = std::fs::remove_dir_all(&stage);
                fail_internal_job(state, job, e.to_string()).await;
                return;
            }
        };
        match render_output_valid(file, &name).await {
            Ok(true) => {}
            Ok(false) => {
                let _ = std::fs::remove_dir_all(&stage);
                fail_internal_job(
                    state,
                    job,
                    files::type_reject_message(&format!("Exports/{name}")).into(),
                )
                .await;
                return;
            }
            Err(e) => {
                let _ = std::fs::remove_dir_all(&stage);
                fail_internal_job(state, job, e).await;
                return;
            }
        }
        let (hash, hashed_len) = match crate::cas::hash_file(file).await {
            Ok(v) => v,
            Err(e) => {
                let _ = std::fs::remove_dir_all(&stage);
                fail_internal_job(state, job, e).await;
                return;
            }
        };
        if hashed_len != len {
            let _ = std::fs::remove_dir_all(&stage);
            fail_internal_job(state, job, "output changed while publishing".into()).await;
            return;
        }
        let (state2, job_id, sent, last) = (
            state.clone(),
            job.id.clone(),
            upload_sent.clone(),
            upload_last.clone(),
        );
        let progress = Box::new(move |bytes: &[u8]| {
            if bytes.is_empty() {
                return;
            }
            let sent_now = sent.fetch_add(bytes.len() as u64, std::sync::atomic::Ordering::Relaxed)
                + bytes.len() as u64;
            let now = now_ms();
            if sent_now < upload_total
                && now.saturating_sub(last.load(std::sync::atomic::Ordering::Relaxed)) < 2000
            {
                return;
            }
            last.store(now, std::sync::atomic::Ordering::Relaxed);
            let (state, job_id) = (state2.clone(), job_id.clone());
            tokio::spawn(async move {
                let progress = if upload_total == 0 {
                    1.0
                } else {
                    sent_now as f64 / upload_total as f64
                };
                let status = upload_status(sent_now, upload_total, upload_start);
                internal_progress(&state, &job_id, progress, &status).await;
            });
        });
        let put = crate::cas::store_hashed_spool_progress(
            state,
            &project,
            &format!("Exports/{name}"),
            file,
            &hash,
            len,
            Some(progress),
        )
        .await;
        if let Err(e) = put {
            let _ = std::fs::remove_dir_all(&stage);
            fail_internal_job(state, job, format!("publish: {e}")).await;
            return;
        }
        uploaded.push(name);
    }

    let _ = std::fs::remove_dir_all(&stage);
    if !internal_job_active(state, &job.id).await {
        state.cancels.lock().unwrap().remove(&job.id);
        return;
    }
    let (output_path, output_id) = render_output_identity(state, &project, &job.output_name)
        .await
        .unwrap_or_default();
    let _ = state
        .db
        .job_finish(
            &job.id,
            INTERNAL_WORKER_NAME,
            "done",
            "",
            AppState::now(),
            &output_path,
            &output_id,
        )
        .await;
    let _ = state
        .db
        .lock_release(&job.project_id, "render", &job.id)
        .await;
    state.cancels.lock().unwrap().remove(&job.id);
    let output_names = uploaded.join(", ");
    if let Ok(u) = state.db.user_by_id(&job.user_id).await {
        state
            .audit(
                "project",
                &u,
                "render_done",
                &project.display_name,
                &output_names,
                "",
            )
            .await;
    }
    state
        .notify(
            &job.user_id,
            "render_done",
            json!({
                "project": project.id,
                "projectName": project.display_name,
                "name": output_names,
            }),
        )
        .await;
}

fn render_output_rank(name: &str) -> u8 {
    let ext = name
        .rsplit_once('.')
        .map(|(_, e)| e.to_ascii_lowercase())
        .unwrap_or_default();
    match ext.as_str() {
        "mp4" | "mov" | "webm" | "m4v" | "mkv" | "avi" | "mpg" | "mpeg" | "mxf" | "ts" => 0,
        "mp3" | "wav" | "aac" | "ogg" | "oga" | "m4a" | "opus" | "flac" | "aif" | "aiff" => 1,
        _ => 2,
    }
}

fn select_render_output(
    entries: Vec<files::FileEntry>,
    output_name: &str,
) -> Option<files::FileEntry> {
    let mut matches: Vec<_> = entries
        .into_iter()
        .filter(|e| e.kind == "file")
        .filter(|e| {
            e.name == output_name || e.name.starts_with(&format!("{output_name}."))
        })
        .collect();
    matches.sort_by(|a, b| {
        render_output_rank(&a.name)
            .cmp(&render_output_rank(&b.name))
            .then_with(|| b.size.cmp(&a.size))
            .then_with(|| a.path.cmp(&b.path))
    });
    matches.into_iter().next()
}

pub async fn render_output_identity(
    s: &AppState,
    project: &crate::model::Project,
    output_name: &str,
) -> Result<(String, String), String> {
    let entries = crate::cas::list_entries(s, project, "Exports").await?;
    Ok(select_render_output(entries, output_name)
        .map(|e| (e.path, e.rev))
        .unwrap_or_default())
}

pub async fn output_for_job(
    s: &AppState,
    project: &crate::model::Project,
    job: &RenderJob,
) -> Result<Option<files::FileEntry>, String> {
    let entries = crate::cas::list_entries(s, project, "Exports").await?;
    if !job.output_path.is_empty() && !job.output_id.is_empty() {
        return Ok(entries.into_iter().find(|e| {
            e.kind == "file" && e.path == job.output_path && e.rev == job.output_id
        }));
    }
    let jobs = s
        .db
        .jobs_by_project(&project.id, 0, 10000)
        .await
        .map_err(|e| e.to_string())?;
    if jobs.iter().any(|other| {
        other.id != job.id
            && other.status == "done"
            && other.output_name == job.output_name
            && other.created_at >= job.created_at
    }) {
        return Ok(None);
    }
    Ok(select_render_output(entries, &job.output_name))
}

pub(crate) fn now_ms() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as u64
}

fn fmt_bytes(n: u64) -> String {
    const UNITS: [&str; 5] = ["B", "KB", "MB", "GB", "TB"];
    let mut v = n as f64;
    let mut i = 0;
    while v >= 1024.0 && i < UNITS.len() - 1 {
        v /= 1024.0;
        i += 1;
    }
    if i == 0 {
        format!("{v} {}", UNITS[i])
    } else {
        format!("{v:.1} {}", UNITS[i])
    }
}

fn fmt_dur(secs: u64) -> String {
    if secs < 60 {
        format!("{secs}s")
    } else if secs < 3600 {
        format!("{}m", secs / 60)
    } else {
        format!("{}h{}m", secs / 3600, secs % 3600 / 60)
    }
}

pub(crate) fn upload_status(sent: u64, total: u64, start: std::time::Instant) -> String {
    let mut s = format!(
        "uploading output · {} / {}",
        fmt_bytes(sent),
        fmt_bytes(total)
    );
    if sent > 0 && sent < total {
        let left = (start.elapsed().as_secs_f64() * (total - sent) as f64 / sent as f64) as u64;
        s = format!("{s} · ~{} left", fmt_dur(left));
    }
    s
}

#[cfg(test)]
mod tests {
    use super::*;

    #[cfg(unix)]
    #[tokio::test]
    async fn internal_worker_renders_and_publishes_output() {
        use std::collections::{HashMap, HashSet};
        use std::os::unix::fs::PermissionsExt;
        use std::sync::{Mutex, RwLock};

        let root = std::env::temp_dir().join(format!("wfm-internal-{}", crate::model::new_id()));
        std::fs::create_dir_all(&root).unwrap();
        let cli = root.join("fake-filmcraft-cli");
        std::fs::write(
            &cli,
            r#"#!/bin/sh
project=""
while [ $# -gt 0 ]; do
  if [ "$1" = "--project" ]; then
    project="$2"
    shift 2
  else
    shift
  fi
done
reply() {
  printf '{"jsonrpc":"2.0","id":%s,"result":{"content":[{"type":"text","text":"{}"}]}}\n' "$1"
}
while IFS= read -r line; do
  case "$line" in
    *file.exportMedia*)
      id=$(printf '%s' "$line" | sed -n 's/.*"id":\([0-9][0-9]*\).*/\1/p')
      out="$(dirname "$project")/out/export.mp4"
      mkdir -p "$(dirname "$out")"
      printf '\000\000\000\030ftypisom' > "$out"
      reply "$id"
      ;;
    *'"method":"initialize"'*)
      id=$(printf '%s' "$line" | sed -n 's/.*"id":\([0-9][0-9]*\).*/\1/p')
      reply "$id"
      ;;
    *'"method":"tools/call"'*)
      id=$(printf '%s' "$line" | sed -n 's/.*"id":\([0-9][0-9]*\).*/\1/p')
      reply "$id"
      ;;
  esac
done
"#,
        )
        .unwrap();
        let mut perms = std::fs::metadata(&cli).unwrap().permissions();
        perms.set_mode(0o755);
        std::fs::set_permissions(&cli, perms).unwrap();

        let state = Arc::new(AppState {
            cfg: crate::config::Config {
                addr: String::new(),
                data_dir: root.clone(),
                web_dir: None,
                filmcraft_dir: None,
                scriptcraft_dir: None,
                deckcraft_dir: None,
                max_upload: u64::MAX,
                secure_cookies: false,
                enforce_https: None,
                cors_origins: vec![],
                filmcraft_cli: cli.to_string_lossy().into_owned(),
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
            db: crate::store::sqlite::connect(":memory:").await.unwrap(),
            blobs: Arc::new(crate::blobs::LocalBlobs::new(root.join("blobs"))),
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
        });

        let user = crate::model::User {
            id: "u".into(),
            username: "u".into(),
            display_name: "u".into(),
            role: crate::model::Role::Owner,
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
        state.db.create_user(&user, "h").await.unwrap();
        let project = crate::model::Project {
            id: "p".into(),
            owner_id: "u".into(),
            name: "p".into(),
            display_name: "p".into(),
            dir: "d/p".into(),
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
        state.db.create_project(&project).await.unwrap();
        let mut project_bytes: &[u8] = b"{}";
        state
            .blobs
            .put("d/p/project.fcproj", 2, &mut project_bytes)
            .await
            .unwrap();

        let spec = RenderSpec {
            sequence: 0,
            output: "final".into(),
            params: json!({}),
            media: vec![],
        };
        let job = RenderJob {
            id: "j".into(),
            project_id: "p".into(),
            user_id: "u".into(),
            status: "queued".into(),
            status_text: String::new(),
            mode: "server".into(),
            spec: serde_json::to_string(&spec).unwrap(),
            output_name: "final".into(),
            output_path: String::new(),
            output_id: String::new(),
            progress: 0.0,
            error: String::new(),
            worker: String::new(),
            attempts: 0,
            created_at: 1,
            finished_at: 0,
        };
        state.db.job_create(&job).await.unwrap();
        assert!(state
            .db
            .job_claim("j", INTERNAL_WORKER_NAME, AppState::now() + JOB_LEASE)
            .await
            .unwrap());

        run_internal_job(&state, &job).await;

        let done = state.db.job_by_id("j").await.unwrap();
        assert_eq!(done.status, "done");
        assert_eq!(done.progress, 1.0);
        let out = state
            .db
            .file_ref("p", "Exports/final.mp4")
            .await
            .unwrap()
            .unwrap();
        assert_eq!(out.size, 12);
        assert_eq!(done.output_path, "Exports/final.mp4");
        assert_eq!(done.output_id, out.rev);
        let (len, _stream) = state
            .blobs
            .get(&crate::cas::object_key(&out.hash))
            .await
            .unwrap();
        assert_eq!(len, 12);
        let notes = state.db.notifications_for("u", 0, 10).await.unwrap();
        assert!(notes.iter().any(|n| n.kind == "render_done"));
        let _ = std::fs::remove_dir_all(&root);
    }

    #[test]
    fn output_selection_prefers_media_over_sidecars() {
        let entry = |name: &str, size: u64| files::FileEntry {
            name: name.into(),
            path: format!("Exports/{name}"),
            kind: "file".into(),
            size,
            modified: 1,
            rev: "r".into(),
            sha256: String::new(),
        };
        let picked = select_render_output(
            vec![
                entry("final.srt", 9000),
                entry("final.mp4", 100),
                entry("other.mp4", 8000),
            ],
            "final",
        )
        .unwrap();
        assert_eq!(picked.path, "Exports/final.mp4");
        let audio = select_render_output(
            vec![entry("final.srt", 9000), entry("final.mp3", 100)],
            "final",
        )
        .unwrap();
        assert_eq!(audio.path, "Exports/final.mp3");
        assert!(select_render_output(vec![entry("other.mp4", 1)], "final").is_none());
    }

    #[tokio::test]
    async fn sweep_removes_stale_and_keeps_fresh() {
        let root = std::env::temp_dir().join(format!("wfm-sweep-{}", crate::model::new_id()));
        let _ = std::fs::remove_dir_all(&root);
        let stale = root.join("tmp/up-old");
        std::fs::create_dir_all(stale.parent().unwrap()).unwrap();
        std::fs::write(&stale, b"x").unwrap();
        let fresh = root.join("render/j1/out");
        std::fs::create_dir_all(&fresh).unwrap();
        std::fs::File::options()
            .write(true)
            .open(&stale)
            .unwrap()
            .set_modified(SystemTime::now() - Duration::from_secs(48 * 3600))
            .unwrap();
        sweep_stale_dirs(&root).await;
        assert!(!stale.exists());
        assert!(fresh.exists());
        let _ = std::fs::remove_dir_all(&root);
    }

    #[test]
    fn stage_names_match_the_app() {
        let mut taken = HashSet::new();
        assert_eq!(stage_name(&mut taken, "a.mp4"), "a.mp4");
        assert_eq!(stage_name(&mut taken, "b/clip.wav"), "b_clip.wav");
        assert_eq!(stage_name(&mut taken, "a.mp4"), "a (2).mp4");
        assert_eq!(stage_name(&mut taken, "noext"), "noext");
        assert_eq!(stage_name(&mut taken, "a.mp4"), "a (3).mp4");
    }

    #[test]
    fn media_list_filters_and_orders() {
        let paths: Vec<String> = vec![
            "Raw/b.mp4".into(),
            "Exports/old.mp4".into(),
            "project.fcproj".into(),
            "Audio/song.mp3".into(),
            "Raw/a.mp4".into(),
            "Raw/notes.txt".into(),
        ];
        let m = stage_media(&paths);
        let got: Vec<(&str, &str)> = m
            .iter()
            .map(|f| (f.name.as_str(), f.path.as_str()))
            .collect();
        assert_eq!(
            got,
            [
                ("Audio_song.mp3", "Audio/song.mp3"),
                ("song.mp3", "Audio/song.mp3"),
                ("Raw_a.mp4", "Raw/a.mp4"),
                ("a.mp4", "Raw/a.mp4"),
                ("Raw_b.mp4", "Raw/b.mp4"),
                ("b.mp4", "Raw/b.mp4")
            ]
        );
    }

    #[test]
    fn media_stage_names_match_client_registration_order() {
        // Nested paths stage under the cleaned whole path the client registered, not the
        // basename, and same-named files get the same ` (n)` the client's free_path minted:
        // each nested file registers its basename alias too, so `x.mp4` at the root collides
        // with `Raw/x.mp4`'s alias, not just with a root file of the same name.
        let paths: Vec<String> = vec![
            "x.mp4".into(),
            "Raw/A-Roll/x.mp4".into(),
            "Audio/x.mp4".into(),
        ];
        let m = stage_media(&paths);
        let got: Vec<(&str, &str)> = m
            .iter()
            .map(|f| (f.name.as_str(), f.path.as_str()))
            .collect();
        assert_eq!(
            got,
            [
                ("Audio_x.mp4", "Audio/x.mp4"),
                ("x.mp4", "Audio/x.mp4"),
                ("Raw_A-Roll_x.mp4", "Raw/A-Roll/x.mp4"),
                ("x (2).mp4", "Raw/A-Roll/x.mp4"),
                ("x (3).mp4", "x.mp4")
            ]
        );
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn export_formats_parses_cli_output_and_reports_errors() {
        use std::os::unix::fs::PermissionsExt;

        let root = std::env::temp_dir().join(format!("wfm-fmts-test-{}", crate::model::new_id()));
        std::fs::create_dir_all(&root).unwrap();
        let cli = root.join("fake-cli");
        std::fs::write(
            &cli,
            r#"#!/bin/sh
printf '%s' "$*" > "$(dirname "$0")/args"
if [ -f "$(dirname "$0")/fail" ]; then
  printf 'probe broke\n' >&2
  exit 7
fi
printf '%s' '[{"id":"h264","label":"H.264","extension":"mp4","video":true,"audio":true,"imageSequence":false,"available":true}]'
"#,
        )
        .unwrap();
        let mut perms = std::fs::metadata(&cli).unwrap().permissions();
        perms.set_mode(0o755);
        std::fs::set_permissions(&cli, perms).unwrap();

        let formats = export_formats(cli.to_str().unwrap()).await.unwrap();
        assert_eq!(formats.len(), 1);
        assert_eq!(formats[0].id, "h264");
        assert!(formats[0].video);
        assert!(formats[0].audio);
        assert!(formats[0].available);
        assert_eq!(
            std::fs::read_to_string(root.join("args")).unwrap(),
            "exec export.formats --compact"
        );
        std::fs::write(root.join("fail"), b"").unwrap();
        let err = export_formats(cli.to_str().unwrap()).await.unwrap_err();
        assert!(err.contains("probe broke"), "{err}");
        let _ = std::fs::remove_dir_all(&root);
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn mcp_spawn_bounds_export_memory_and_reports_stderr() {
        use std::os::unix::fs::PermissionsExt;

        let root = std::env::temp_dir().join(format!("wfm-mcp-test-{}", crate::model::new_id()));
        std::fs::create_dir_all(&root).unwrap();
        let project = root.join("project.fcproj");
        std::fs::write(&project, b"{}").unwrap();
        let env_file = root.join("env");
        let cli = root.join("fake-cli");
        std::fs::write(
            &cli,
            r#"#!/bin/sh
printf 'arena=%s rayon=%s\n' "${MALLOC_ARENA_MAX-unset}" "${RAYON_NUM_THREADS-unset}" > '@ENV@'
while IFS= read -r line; do
  case "$line" in
    *'"method":"initialize"'*)
      id=$(printf '%s' "$line" | sed -n 's/.*"id":\([0-9][0-9]*\).*/\1/p')
      printf '{"jsonrpc":"2.0","id":%s,"result":{"content":[{"type":"text","text":"{}"}]}}\n' "$id"
      ;;
    *'"method":"ping"'*)
      printf 'cli diagnostic\n' >&2
      exit 0
      ;;
  esac
done
"#
            .replace("@ENV@", &env_file.to_string_lossy().into_owned()),
        )
        .unwrap();
        let mut perms = std::fs::metadata(&cli).unwrap().permissions();
        perms.set_mode(0o755);
        std::fs::set_permissions(&cli, perms).unwrap();

        let mut mcp = Mcp::spawn(cli.to_str().unwrap(), &project).await.unwrap();
        let err = mcp.request("ping", json!({})).await.unwrap_err();
        assert!(err.contains("filmcraft-cli exited"), "{err}");
        assert!(err.contains("cli diagnostic"), "{err}");
        let env = std::fs::read_to_string(&env_file).unwrap();
        let arena = std::env::var("MALLOC_ARENA_MAX").unwrap_or_else(|_| "2".into());
        let rayon = std::env::var("RAYON_NUM_THREADS").unwrap_or_else(|_| "2".into());
        assert_eq!(env, format!("arena={arena} rayon={rayon}\n"));
        let _ = std::fs::remove_dir_all(&root);
    }

    #[test]
    fn export_params_forces_path_wait_and_sequence() {
        let spec = RenderSpec {
            sequence: 7,
            output: "o".into(),
            params: json!({"path": "/evil", "wait": false, "format": "h264"}),
            media: vec![],
        };
        let p = export_params(&spec, "/stage/out.mp4");
        assert_eq!(p["path"], "/stage/out.mp4");
        assert_eq!(p["wait"], true);
        assert_eq!(p["sequence"], 7);
        assert_eq!(p["format"], "h264");
    }
}
