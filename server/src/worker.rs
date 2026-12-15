use std::time::Duration;

use futures::StreamExt;
use serde::Deserialize;
use tokio::io::AsyncWriteExt;
use tokio_util::io::ReaderStream;

use crate::config::WorkerCfg;
use crate::files;
use crate::model::RenderSpec;
use crate::render::{export_formats, now_ms, render_with_cli, upload_status};

/// `wfm --worker URL TOKEN NAME` turns this binary into a render node that
/// polls the main server for jobs, stages the project's FilmCraft file and
/// media, renders with filmcraft-cli, and uploads the result to Exports/.
pub async fn run(cfg: WorkerCfg) -> Result<(), String> {
    std::fs::create_dir_all(&cfg.work_dir).map_err(|e| e.to_string())?;
    let client = reqwest::Client::builder()
        .timeout(Duration::from_secs(3600))
        .build()
        .map_err(|e| e.to_string())?;
    tracing::info!(server = %cfg.server, name = %cfg.name, "render node started");
    let mut formats = Vec::new();
    let mut formats_error = String::new();
    let mut formats_reported = false;
    let mut next_probe = tokio::time::Instant::now();
    let mut next_report = tokio::time::Instant::now();
    loop {
        if next_probe <= tokio::time::Instant::now() {
            match export_formats(&cfg.filmcraft_cli).await {
                Ok(probed) => {
                    formats = probed;
                    formats_error.clear();
                }
                Err(e) => {
                    formats = Vec::new();
                    formats_error = e.chars().take(500).collect();
                }
            }
            formats_reported = false;
            next_report = tokio::time::Instant::now();
            next_probe = tokio::time::Instant::now() + Duration::from_secs(6 * 3600);
        }
        if !formats_reported && next_report <= tokio::time::Instant::now() {
            formats_reported = report_formats(&client, &cfg, &formats, &formats_error)
                .await
                .is_ok();
            if !formats_reported {
                next_report = tokio::time::Instant::now() + Duration::from_secs(60);
            }
        }
        match poll_once(&client, &cfg).await {
            Ok(true) => {}
            Ok(false) => tokio::time::sleep(Duration::from_secs(5)).await,
            Err(e) => {
                tracing::warn!("poll failed: {e}");
                tokio::time::sleep(Duration::from_secs(10)).await;
            }
        }
    }
}

async fn report_formats(
    client: &reqwest::Client,
    cfg: &WorkerCfg,
    formats: &[crate::model::RenderFormat],
    error: &str,
) -> Result<(), String> {
    let resp = client
        .post(format!("{}/api/worker/capabilities", cfg.server))
        .bearer_auth(&cfg.token)
        .json(&serde_json::json!({"formats": formats, "error": error}))
        .send()
        .await
        .map_err(|e| e.to_string())?;
    if resp.status().is_success() {
        Ok(())
    } else {
        Err(format!("capability report: http {}", resp.status()))
    }
}

#[derive(Deserialize)]
struct Job {
    id: String,
    spec: String,
    #[serde(rename = "outputName")]
    output_name: String,
}

#[derive(Deserialize)]
struct PollResp {
    job: Option<Job>,
}

async fn poll_once(client: &reqwest::Client, cfg: &WorkerCfg) -> Result<bool, String> {
    let resp: PollResp = client
        .post(format!("{}/api/worker/poll", cfg.server))
        .bearer_auth(&cfg.token)
        .send()
        .await
        .map_err(|e| e.to_string())?
        .json()
        .await
        .map_err(|e| e.to_string())?;
    let Some(job) = resp.job else {
        return Ok(false);
    };
    tracing::info!(job = %job.id, "claimed render job");
    if let Err(e) = run_job(client, cfg, &job).await {
        tracing::warn!(job = %job.id, "render failed: {e}");
        let _ = client
            .post(format!("{}/api/worker/jobs/{}/fail", cfg.server, job.id))
            .bearer_auth(&cfg.token)
            .json(&serde_json::json!({"error": e.chars().take(500).collect::<String>()}))
            .send()
            .await;
    }
    Ok(true)
}

async fn pull_file(
    client: &reqwest::Client,
    cfg: &WorkerCfg,
    job: &Job,
    rel: &str,
    dest: &std::path::Path,
) -> Result<(), String> {
    if let Some(p) = dest.parent() {
        std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
    }
    let resp = client
        .get(format!("{}/api/worker/jobs/{}/file", cfg.server, job.id))
        .bearer_auth(&cfg.token)
        .query(&[("path", rel)])
        .send()
        .await
        .map_err(|e| e.to_string())?;
    if !resp.status().is_success() {
        return Err(format!("download {rel}: http {}", resp.status()));
    }
    // Stream to disk: media files can be several GB.
    let mut f = tokio::fs::File::create(dest)
        .await
        .map_err(|e| e.to_string())?;
    let mut body = resp.bytes_stream();
    while let Some(chunk) = body.next().await {
        let chunk = chunk.map_err(|e| e.to_string())?;
        f.write_all(&chunk).await.map_err(|e| e.to_string())?;
    }
    f.flush().await.map_err(|e| e.to_string())
}

async fn run_job(client: &reqwest::Client, cfg: &WorkerCfg, job: &Job) -> Result<(), String> {
    let spec: RenderSpec = serde_json::from_str(&job.spec).map_err(|e| e.to_string())?;
    let dir = cfg.work_dir.join(&job.id);
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(dir.join("files")).map_err(|e| e.to_string())?;
    let cleanup = |d: &std::path::Path| {
        let _ = std::fs::remove_dir_all(d);
    };

    pull_file(
        client,
        cfg,
        job,
        files::PROJECT_FILE,
        &dir.join(files::PROJECT_FILE),
    )
    .await?;
    let media_total = spec.media.len();
    for (i, m) in spec.media.iter().enumerate() {
        let _ = client
            .post(format!(
                "{}/api/worker/jobs/{}/progress",
                cfg.server, job.id
            ))
            .bearer_auth(&cfg.token)
            .json(&serde_json::json!({
                "progress": 0,
                "status": format!("staging file {}/{}", i + 1, media_total),
            }))
            .send()
            .await;
        if let Err(e) = pull_file(client, cfg, job, &m.path, &dir.join("files").join(&m.name)).await
        {
            cleanup(&dir);
            return Err(e);
        }
    }

    let (client2, server, token, jid) = (
        client.clone(),
        cfg.server.clone(),
        cfg.token.clone(),
        job.id.clone(),
    );
    let mut last = std::time::Instant::now();
    let canceled = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
    let canceled2 = canceled.clone();
    let produced = render_with_cli(
        &cfg.filmcraft_cli,
        &dir,
        &spec,
        move |p, status| {
            if last.elapsed().as_secs() < 2 {
                return;
            }
            last = std::time::Instant::now();
            let (c, s, t, j, flag, txt) = (
                client2.clone(),
                server.clone(),
                token.clone(),
                jid.clone(),
                canceled2.clone(),
                status.to_string(),
            );
            tokio::spawn(async move {
                if let Ok(r) = c
                    .post(format!("{s}/api/worker/jobs/{j}/progress"))
                    .bearer_auth(&t)
                    .json(&serde_json::json!({"progress": p, "status": txt}))
                    .send()
                    .await
                {
                    if let Ok(v) = r.json::<serde_json::Value>().await {
                        if v["canceled"].as_bool().unwrap_or(false) {
                            flag.store(true, std::sync::atomic::Ordering::Relaxed);
                        }
                    }
                }
            });
        },
        move || canceled.load(std::sync::atomic::Ordering::Relaxed),
    )
    .await;
    let produced = match produced {
        Ok(p) => p,
        Err(e) => {
            cleanup(&dir);
            return Err(e);
        }
    };

    let mut up_total = 0u64;
    for f in &produced {
        up_total += tokio::fs::metadata(f)
            .await
            .map_err(|e| e.to_string())?
            .len();
    }
    let up_sent = std::sync::Arc::new(std::sync::atomic::AtomicU64::new(0));
    let up_last = std::sync::Arc::new(std::sync::atomic::AtomicU64::new(0));
    let up_start = std::time::Instant::now();
    post_upload_progress(
        client.clone(),
        cfg.server.clone(),
        cfg.token.clone(),
        job.id.clone(),
        0,
        up_total,
        up_start,
    );
    let out_name =
        files::valid_project_name_or_err(&job.output_name).unwrap_or_else(|_| "export".into());
    let multi = produced.len() > 1;
    let last_idx = produced.len() - 1;
    for (i, f) in produced.iter().enumerate() {
        let ext = f
            .extension()
            .map(|e| format!(".{}", e.to_string_lossy()))
            .unwrap_or_default();
        let base = f
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default();
        let name = if multi {
            base
        } else {
            format!("{out_name}{ext}")
        };
        // Stream the export from disk instead of buffering it in memory.
        let len = tokio::fs::metadata(f)
            .await
            .map_err(|e| e.to_string())?
            .len();
        let file = tokio::fs::File::open(f).await.map_err(|e| e.to_string())?;
        let (c, s, t, j, sent, last) = (
            client.clone(),
            cfg.server.clone(),
            cfg.token.clone(),
            job.id.clone(),
            up_sent.clone(),
            up_last.clone(),
        );
        let body = reqwest::Body::wrap_stream(
            ReaderStream::with_capacity(file, 1024 * 1024).inspect(move |chunk| {
                let Ok(b) = chunk else { return };
                let n = sent.fetch_add(b.len() as u64, std::sync::atomic::Ordering::Relaxed)
                    + b.len() as u64;
                let now = now_ms();
                if n < up_total
                    && now.saturating_sub(last.load(std::sync::atomic::Ordering::Relaxed)) < 2000
                {
                    return;
                }
                last.store(now, std::sync::atomic::Ordering::Relaxed);
                post_upload_progress(
                    c.clone(),
                    s.clone(),
                    t.clone(),
                    j.clone(),
                    n,
                    up_total,
                    up_start,
                );
            }),
        );
        let resp = client
            .post(format!(
                "{}/api/worker/jobs/{}/complete",
                cfg.server, job.id
            ))
            .bearer_auth(&cfg.token)
            .query(&[("path", name), ("done", (i == last_idx).to_string())])
            .header(reqwest::header::CONTENT_LENGTH, len)
            .body(body)
            .send()
            .await
            .map_err(|e| e.to_string())?;
        if !resp.status().is_success() {
            cleanup(&dir);
            return Err(format!("upload: http {}", resp.status()));
        }
    }
    cleanup(&dir);
    tracing::info!(job = %job.id, "render finished");
    Ok(())
}

fn post_upload_progress(
    client: reqwest::Client,
    server: String,
    token: String,
    jid: String,
    sent: u64,
    total: u64,
    start: std::time::Instant,
) {
    tokio::spawn(async move {
        let _ = client
            .post(format!("{server}/api/worker/jobs/{jid}/progress"))
            .bearer_auth(&token)
            .json(&serde_json::json!({
                "progress": if total == 0 { 1.0 } else { sent as f64 / total as f64 },
                "status": upload_status(sent, total, start),
            }))
            .send()
            .await;
    });
}
