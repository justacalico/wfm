use std::collections::{HashMap, HashSet};
use std::sync::{Arc, OnceLock};

use serde_json::Value;
use tokio::io::AsyncWriteExt;
use tokio::sync::Notify;

use crate::auth::AppState;

pub const DEFAULT_JOBS: u32 = 2;
pub const MAX_JOBS: u32 = 8;

pub async fn job_limit(s: &AppState) -> u32 {
    s.db.setting_get("proxy_jobs")
        .await
        .ok()
        .flatten()
        .and_then(|v| v.parse::<u32>().ok())
        .filter(|v| (1..=MAX_JOBS).contains(v))
        .unwrap_or(DEFAULT_JOBS)
}

pub async fn policy(s: &AppState) -> String {
    match s
        .db
        .setting_get("proxy_policy")
        .await
        .ok()
        .flatten()
        .as_deref()
    {
        Some("proxy") => "proxy".into(),
        Some("raw") => "raw".into(),
        _ => "user".into(),
    }
}

struct Gate {
    running: std::sync::Mutex<u32>,
    notify: Notify,
}

fn gate() -> &'static Gate {
    static GATE: OnceLock<Gate> = OnceLock::new();
    GATE.get_or_init(|| Gate {
        running: std::sync::Mutex::new(0),
        notify: Notify::new(),
    })
}

struct Permit;

impl Drop for Permit {
    fn drop(&mut self) {
        let g = gate();
        let mut r = g.running.lock().unwrap_or_else(|e| e.into_inner());
        *r = r.saturating_sub(1);
        drop(r);
        g.notify.notify_one();
    }
}

async fn enter_gate(s: &AppState) -> Permit {
    let g = gate();
    loop {
        let limit = job_limit(s).await;
        {
            let mut r = g.running.lock().unwrap_or_else(|e| e.into_inner());
            if *r < limit {
                *r += 1;
                return Permit;
            }
        }
        g.notify.notified().await;
    }
}

/// Originals whose proxies are queued or being transcoded right now, as project-relative paths.
pub fn generating(s: &AppState, project_dir: &str) -> Vec<String> {
    let prefix = format!("{}/", project_dir.trim_matches('/'));
    let jobs = s.proxy_jobs.lock().unwrap_or_else(|e| e.into_inner());
    let mut out: Vec<String> = jobs
        .iter()
        .filter_map(|job| job.strip_prefix(&prefix))
        .filter_map(proxy_original)
        .collect();
    out.sort();
    out
}

const VIDEO_EXTS: &[&str] = &[
    "mp4", "mov", "mkv", "webm", "avi", "m4v", "mts", "m2ts", "mxf", "mpg", "mpeg", "ts", "wmv",
];

fn ext(path: &str) -> String {
    path.rsplit('.').next().unwrap_or("").to_ascii_lowercase()
}

pub fn video_key(path: &str) -> bool {
    VIDEO_EXTS.contains(&ext(path).as_str())
}

pub fn generated_proxy(path: &str) -> bool {
    let lower = path.to_ascii_lowercase();
    lower.ends_with(".proxy.mp4") && lower.split('/').any(|p| p == "proxies")
}

pub fn proxy_original(path: &str) -> Option<String> {
    if !generated_proxy(path) {
        return None;
    }
    let lower = path.to_ascii_lowercase();
    let at = lower
        .rfind("/proxies/")
        .map(|i| i + 1)
        .or(if lower.starts_with("proxies/") {
            Some(0)
        } else {
            None
        })?;
    let parent = &path[..at];
    let name = &path[at + "Proxies/".len()..];
    let original = name.strip_suffix(".proxy.mp4")?;
    Some(format!("{parent}{original}"))
}

pub fn proxy_key(path: &str) -> Option<String> {
    if generated_proxy(path) || !video_key(path) {
        return None;
    }
    let name = path.rsplit('/').next()?;
    let parent = path.rsplit_once('/').map(|(d, _)| d).unwrap_or("");
    Some(if parent.is_empty() {
        format!("Proxies/{name}.proxy.mp4")
    } else {
        format!("{parent}/Proxies/{name}.proxy.mp4")
    })
}

fn proxy_target(path: &str) -> Option<String> {
    if path.starts_with("Exports/") {
        return None;
    }
    proxy_key(path)
}

pub fn files_name(path: &str) -> String {
    path.chars()
        .map(|c| if c == '/' || c == '\\' { '_' } else { c })
        .collect()
}

fn rel_matches(stored: &str, rel: &str) -> bool {
    let stored = stored.replace('\\', "/");
    stored == rel || stored.strip_prefix("/files/") == Some(files_name(rel).as_str())
}

fn attach(proxy_rel: &str) -> String {
    format!("/files/{}", files_name(proxy_rel))
}

pub fn attach_refs(bytes: &[u8], available: &HashMap<String, String>) -> Vec<u8> {
    let Ok(mut doc) = serde_json::from_slice::<Value>(bytes) else {
        return bytes.to_vec();
    };
    let Some(items) = doc
        .get_mut("project")
        .and_then(|p| p.get_mut("items"))
        .and_then(Value::as_object_mut)
    else {
        return bytes.to_vec();
    };
    let mut changed = false;
    for item in items.values_mut() {
        let Some(media) = item
            .get_mut("kind")
            .and_then(|k| k.get_mut("Media"))
            .and_then(Value::as_object_mut)
        else {
            continue;
        };
        if media.get("proxy").is_some_and(|p| !p.is_null()) {
            continue;
        }
        let Some(path) = media
            .get("media")
            .and_then(|m| m.get("File"))
            .and_then(|f| f.get("path"))
            .and_then(Value::as_str)
            .map(str::to_string)
        else {
            continue;
        };
        let Some((_, proxy_rel)) = available.iter().find(|(rel, _)| rel_matches(&path, rel)) else {
            continue;
        };
        media.insert(
            "proxy".into(),
            serde_json::json!({"File": {"path": attach(proxy_rel)}}),
        );
        changed = true;
    }
    if changed {
        serde_json::to_vec(&doc).unwrap_or_else(|_| bytes.to_vec())
    } else {
        bytes.to_vec()
    }
}

fn project_id_from_dir(dir: &str) -> &str {
    dir.rsplit('/').next().unwrap_or(dir)
}

async fn project_objects(s: &AppState, dir: &str) -> Result<Vec<String>, String> {
    if let Ok(project) = s.db.project_by_id(project_id_from_dir(dir)).await {
        return Ok(crate::cas::project_entries(s, &project)
            .await?
            .into_iter()
            .filter(|e| e.kind == "file")
            .map(|e| e.path)
            .collect());
    }
    let strip = format!("{dir}/");
    let mut out = Vec::new();
    let mut stack = vec![dir.to_string()];
    let mut guard = 0usize;
    while let Some(prefix) = stack.pop() {
        guard += 1;
        if guard > 10000 {
            return Err("tree too deep".into());
        }
        let (folders, objects) = s.blobs.list(&prefix).await?;
        stack.extend(folders);
        for o in objects {
            out.push(o.key.strip_prefix(&strip).unwrap_or(&o.key).to_string());
        }
    }
    Ok(out)
}

pub async fn attach_document(s: &Arc<AppState>, dir: &str, bytes: &[u8]) -> Vec<u8> {
    if policy(s).await == "raw" {
        return bytes.to_vec();
    }
    let Ok(paths) = project_objects(s, dir).await else {
        return bytes.to_vec();
    };
    let existing: HashSet<&str> = paths.iter().map(String::as_str).collect();
    let jobs: HashSet<String> = s
        .proxy_jobs
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .clone();
    let mut available = HashMap::new();
    for rel in &paths {
        let Some(proxy) = proxy_target(rel) else {
            continue;
        };
        if existing.contains(proxy.as_str()) || jobs.contains(&format!("{dir}/{proxy}")) {
            available.insert(rel.clone(), proxy);
        } else {
            spawn_generate(s.clone(), dir.to_string(), rel.clone());
        }
    }
    attach_refs(bytes, &available)
}

pub async fn cleanup(s: &AppState) {
    let mut stack = vec![String::new()];
    let mut guard = 0usize;
    while let Some(prefix) = stack.pop() {
        guard += 1;
        if guard > 10000 {
            tracing::warn!("proxy cleanup stopped: tree too deep");
            return;
        }
        let (folders, objects) = match s.blobs.list(&prefix).await {
            Ok(v) => v,
            Err(e) => {
                tracing::warn!("proxy cleanup list {prefix}: {e}");
                continue;
            }
        };
        stack.extend(folders);
        for object in objects {
            let key = object.key;
            if !generated_proxy(&key) {
                continue;
            }
            if s.proxy_jobs
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .contains(&key)
            {
                continue;
            }
            let export = key.split('/').any(|part| part == "Exports");
            let original = proxy_original(&key);
            let small_or_missing = match original.as_deref() {
                Some(path) => match s.blobs.head(path).await {
                    Ok(size) => size < 100 * 1024 * 1024,
                    Err(_) => true,
                },
                None => true,
            };
            if export || small_or_missing {
                tracing::info!("proxy cleanup removing {key}");
                if let Err(e) = s.blobs.delete(&key).await {
                    tracing::warn!("proxy cleanup remove {key}: {e}");
                }
            }
        }
    }
}

pub fn spawn_generate(s: Arc<AppState>, project_dir: String, rel: String) {
    let Some(proxy_rel) = proxy_target(&rel) else {
        return;
    };
    let job = format!("{project_dir}/{proxy_rel}");
    if !s.proxy_jobs.lock().unwrap().insert(job.clone()) {
        return;
    }
    tokio::spawn(async move {
        tracing::info!("proxy generate {project_dir}/{rel} started");
        match generate(&s, &project_dir, &rel, &proxy_rel).await {
            Ok(()) => tracing::info!("proxy generate {project_dir}/{rel} done"),
            Err(e) => tracing::warn!("proxy generate {project_dir}/{rel}: {e}"),
        }
        s.proxy_jobs.lock().unwrap().remove(&job);
    });
}

async fn generate(
    s: &AppState,
    project_dir: &str,
    rel: &str,
    proxy_rel: &str,
) -> Result<(), String> {
    let project =
        s.db.project_by_id(project_id_from_dir(project_dir))
            .await
            .ok();
    let src_key = match &project {
        Some(project) => crate::cas::read_key(s, project, rel)
            .await
            .unwrap_or_else(|_| format!("{}/{}", project_dir.trim_matches('/'), rel)),
        None => format!("{}/{}", project_dir.trim_matches('/'), rel),
    };
    let dst_key = format!("{}/{}", project_dir.trim_matches('/'), proxy_rel);
    let tmp = s
        .cfg
        .data_dir
        .join("tmp")
        .join(format!("proxy-{}", crate::model::new_id()));
    if let Some(parent) = tmp.parent() {
        tokio::fs::create_dir_all(parent)
            .await
            .map_err(|e| e.to_string())?;
    }
    let input = tmp.with_extension("input");
    let output = tmp.with_extension("mp4");
    let result = async {
        if policy(s).await == "raw" {
            return Ok(());
        }
        if s.blobs.head(&src_key).await? < 100 * 1024 * 1024 {
            return Ok(());
        }
        let original_hash = match &project {
            Some(project) => {
                s.db.file_ref(&project.id, rel)
                    .await
                    .ok()
                    .flatten()
                    .map(|f| f.hash)
            }
            None => None,
        };
        if let Some(hash) = original_hash.as_deref() {
            if let Some(proxy) = s.db.cas_proxy_get(hash).await.ok().flatten() {
                if let Some(project) = &project {
                    if crate::cas::reference_existing_object(
                        s,
                        project,
                        proxy_rel,
                        &proxy.proxy_hash,
                        proxy.size,
                    )
                    .await?
                    {
                        return Ok(());
                    }
                }
            }
        }
        let _permit = enter_gate(s).await;
        let (_, stream) = s.blobs.get(&src_key).await?;
        let mut reader = tokio_util::io::StreamReader::new(stream);
        let mut file = tokio::fs::File::create(&input)
            .await
            .map_err(|e| e.to_string())?;
        tokio::io::copy(&mut reader, &mut file)
            .await
            .map_err(|e| e.to_string())?;
        file.flush().await.map_err(|e| e.to_string())?;
        drop(file);
        let status = tokio::time::timeout(
            std::time::Duration::from_secs(20 * 60),
            tokio::process::Command::new(&s.cfg.ffmpeg)
                .arg("-y")
                .arg("-hide_banner")
                .arg("-loglevel")
                .arg("error")
                .arg("-i")
                .arg(&input)
                .arg("-map")
                .arg("0:v:0")
                .arg("-map")
                .arg("0:a?")
                .arg("-vf")
                .arg("scale='min(960,iw)':-2")
                .arg("-fps_mode")
                .arg("passthrough")
                .arg("-c:v")
                .arg("libx264")
                .arg("-preset")
                .arg("veryfast")
                .arg("-crf")
                .arg("28")
                .arg("-maxrate")
                .arg("1500k")
                .arg("-bufsize")
                .arg("3000k")
                .arg("-pix_fmt")
                .arg("yuv420p")
                .arg("-c:a")
                .arg("aac")
                .arg("-b:a")
                .arg("96k")
                .arg("-movflags")
                .arg("+faststart")
                .arg(&output)
                .stdout(std::process::Stdio::null())
                .stderr(std::process::Stdio::null())
                .status(),
        )
        .await
        .map_err(|_| "proxy transcode timed out".to_string())?
        .map_err(|e| e.to_string())?;
        if !status.success() {
            return Err("proxy transcode failed".into());
        }
        if let Some(project) = &project {
            match crate::cas::store_spool(s, project, proxy_rel, &output).await {
                Ok((proxy_hash, proxy_size)) => {
                    if let Some(original_hash) = original_hash.as_deref() {
                        let _ =
                            s.db.cas_proxy_put(
                                original_hash,
                                &proxy_hash,
                                proxy_size,
                                crate::auth::AppState::now(),
                            )
                            .await;
                    }
                    Ok(())
                }
                Err(e) => Err(e),
            }
        } else {
            let bytes = tokio::fs::read(&output).await.map_err(|e| e.to_string())?;
            let mut cur = std::io::Cursor::new(bytes);
            s.blobs
                .put(&dst_key, cur.get_ref().len() as u64, &mut cur)
                .await
        }
    }
    .await;
    let _ = tokio::fs::remove_file(&input).await;
    let _ = tokio::fs::remove_file(&output).await;
    result
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn proxy_paths_are_deterministic_and_sidecars_are_excluded() {
        assert_eq!(
            proxy_key("Raw/A-Roll/clip one.MOV").as_deref(),
            Some("Raw/A-Roll/Proxies/clip one.MOV.proxy.mp4")
        );
        assert!(proxy_key("Raw/A-Roll/Proxies/clip one.MOV.proxy.mp4").is_none());
        assert!(proxy_key("Audio/music.wav").is_none());
        assert_eq!(
            proxy_original("Raw/A-Roll/Proxies/clip one.MOV.proxy.mp4").as_deref(),
            Some("Raw/A-Roll/clip one.MOV")
        );
        assert_eq!(
            proxy_original("Proxies/clip.MOV.proxy.mp4").as_deref(),
            Some("clip.MOV")
        );
    }

    #[test]
    fn exports_are_not_proxy_targets() {
        assert!(proxy_target("Exports/final.mp4").is_none());
        assert!(proxy_target("Exports/Versions/final.mp4").is_none());
        assert_eq!(
            proxy_target("Raw/Exports/final.mp4").as_deref(),
            Some("Raw/Exports/Proxies/final.mp4.proxy.mp4")
        );
        assert_eq!(
            proxy_target("Raw/clip.mp4").as_deref(),
            Some("Raw/Proxies/clip.mp4.proxy.mp4")
        );
    }

    #[test]
    fn project_documents_gain_proxy_references() {
        let doc = serde_json::json!({
            "project": {"items": {"1": {"kind": {"Media": {
                "media": {"File": {"path": "/files/Raw_A-Roll_clip.MOV"}},
                "proxy": null
            }}}}}
        });
        let out = attach_refs(
            &serde_json::to_vec(&doc).unwrap(),
            &HashMap::from([(
                "Raw/A-Roll/clip.MOV".to_string(),
                "Raw/A-Roll/Proxies/clip.MOV.proxy.mp4".to_string(),
            )]),
        );
        let v: Value = serde_json::from_slice(&out).unwrap();
        assert_eq!(
            v["project"]["items"]["1"]["kind"]["Media"]["proxy"]["File"]["path"],
            "/files/Raw_A-Roll_Proxies_clip.MOV.proxy.mp4"
        );
    }

    #[test]
    fn similarly_named_media_do_not_share_a_proxy() {
        let doc = serde_json::json!({
            "project": {"items": {"1": {"kind": {"Media": {
                "media": {"File": {"path": "Raw/2024/clip.MOV"}},
                "proxy": null
            }}}}}
        });
        let bytes = serde_json::to_vec(&doc).unwrap();
        let out = attach_refs(
            &bytes,
            &HashMap::from([(
                "Raw/clip.MOV".to_string(),
                "Raw/Proxies/clip.MOV.proxy.mp4".to_string(),
            )]),
        );
        let v: Value = serde_json::from_slice(&out).unwrap();
        assert!(v["project"]["items"]["1"]["kind"]["Media"]["proxy"].is_null());
    }

    #[test]
    fn existing_proxy_references_are_kept() {
        let doc = serde_json::json!({
            "project": {"items": {"1": {"kind": {"Media": {
                "media": {"File": {"path": "/files/Raw_clip.MOV"}},
                "proxy": {"File": {"path": "/files/custom.mov"}}
            }}}}}
        });
        let bytes = serde_json::to_vec(&doc).unwrap();
        let out = attach_refs(
            &bytes,
            &HashMap::from([(
                "Raw/clip.MOV".to_string(),
                "Raw/Proxies/clip.MOV.proxy.mp4".to_string(),
            )]),
        );
        let v: Value = serde_json::from_slice(&out).unwrap();
        assert_eq!(
            v["project"]["items"]["1"]["kind"]["Media"]["proxy"]["File"]["path"],
            "/files/custom.mov"
        );
    }
}
