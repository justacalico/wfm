use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::sync::Arc;

use futures::StreamExt;
use sha2::{Digest, Sha256};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio_util::io::InspectReader;

use crate::auth::AppState;
use crate::files::{self, FileEntry};
use crate::model::Project;
use crate::store::DbError;

pub fn valid_hash(hash: &str) -> bool {
    hash.len() == 64
        && hash
            .bytes()
            .all(|b| b.is_ascii_hexdigit() && !b.is_ascii_uppercase())
}

pub fn object_key(hash: &str) -> String {
    format!("cas/sha256/{}/{}", &hash[..2], &hash[2..])
}

pub fn project_key(project: &Project, rel: &str) -> String {
    format!(
        "{}/{}",
        project.dir.trim_matches('/'),
        rel.trim_matches('/')
    )
}

pub async fn read_key(s: &AppState, project: &Project, rel: &str) -> Result<String, String> {
    if let Some(f) =
        s.db.file_ref(&project.id, rel)
            .await
            .map_err(|e| e.to_string())?
    {
        return Ok(object_key(&f.hash));
    }
    let legacy = project_key(project, rel);
    s.blobs.head(&legacy).await.map(|_| legacy)
}

fn entry(path: String, size: u64, modified: i64, rev: String, sha256: String) -> FileEntry {
    FileEntry {
        name: path.rsplit('/').next().unwrap_or(&path).to_string(),
        path,
        kind: "file".into(),
        size,
        modified,
        rev,
        sha256,
    }
}

fn dir_entry(path: String) -> FileEntry {
    FileEntry {
        name: path.rsplit('/').next().unwrap_or(&path).to_string(),
        path,
        kind: "dir".into(),
        size: 0,
        modified: 0,
        rev: String::new(),
        sha256: String::new(),
    }
}

fn parents(path: &str) -> Vec<String> {
    let parts: Vec<&str> = path.split('/').collect();
    (1..parts.len()).map(|n| parts[..n].join("/")).collect()
}

async fn legacy_tree(
    s: &AppState,
    project: &Project,
) -> Result<(HashSet<String>, HashMap<String, crate::blobs::BlobObject>), String> {
    let mut dirs = HashSet::new();
    let mut objects = HashMap::new();
    let strip = format!("{}/", project.dir);
    let mut stack = vec![project.dir.clone()];
    let mut guard = 0usize;
    while let Some(prefix) = stack.pop() {
        guard += 1;
        if guard > 10000 {
            return Err("tree too deep".into());
        }
        let (folders, objs) = s.blobs.list(&prefix).await?;
        for d in folders {
            let rel = d.strip_prefix(&strip).unwrap_or(&d).to_string();
            if files::clean_rel_key(&rel).is_ok() {
                stack.push(d);
                dirs.insert(rel);
            }
        }
        for o in objs {
            let rel = o.key.strip_prefix(&strip).unwrap_or(&o.key).to_string();
            if files::clean_rel_key(&rel).is_ok() {
                objects.insert(rel, o);
            }
        }
    }
    Ok((dirs, objects))
}

pub async fn project_entries(s: &AppState, project: &Project) -> Result<Vec<FileEntry>, String> {
    let (mut dirs, legacy) = legacy_tree(s, project).await?;
    let mut files_out: HashMap<String, FileEntry> = legacy
        .into_iter()
        .map(|(rel, o)| {
            for d in parents(&rel) {
                dirs.insert(d);
            }
            (
                rel.clone(),
                entry(rel, o.size, o.modified, o.rev, String::new()),
            )
        })
        .collect();
    for f in
        s.db.file_refs_project(&project.id)
            .await
            .map_err(|e| e.to_string())?
    {
        for d in parents(&f.path) {
            dirs.insert(d);
        }
        files_out.insert(
            f.path.clone(),
            entry(f.path, f.size, f.modified, f.rev, f.hash),
        );
    }
    let mut out: Vec<FileEntry> = dirs.into_iter().map(dir_entry).collect();
    out.extend(files_out.into_values());
    out.sort_by(|a, b| a.path.cmp(&b.path));
    Ok(out)
}

pub async fn list_entries(
    s: &AppState,
    project: &Project,
    prefix: &str,
) -> Result<Vec<FileEntry>, String> {
    let prefix = prefix.trim_matches('/');
    let mut out = Vec::new();
    let mut dirs = HashSet::new();
    let mut files_out = HashMap::new();
    for e in project_entries(s, project).await? {
        if e.path == prefix || !e.path.starts_with(&format!("{prefix}/")) {
            continue;
        }
        let rest = &e.path[prefix.len() + 1..];
        if let Some((first, _)) = rest.split_once('/') {
            dirs.insert(format!("{prefix}/{first}"));
        } else if e.kind == "file" {
            files_out.insert(e.path.clone(), e);
        }
    }
    out.extend(dirs.into_iter().map(dir_entry));
    out.extend(files_out.into_values());
    out.sort_by(|a, b| {
        (b.kind == "dir")
            .cmp(&(a.kind == "dir"))
            .then(a.name.cmp(&b.name))
    });
    Ok(out)
}

pub async fn usage_project(s: &AppState, project: &Project) -> u64 {
    let mut total = s.db.project_file_bytes(&project.id).await.unwrap_or(0);
    if let Ok((_, legacy)) = legacy_tree(s, project).await {
        let indexed: HashSet<String> =
            s.db.file_refs_project(&project.id)
                .await
                .unwrap_or_default()
                .into_iter()
                .map(|f| f.path)
                .collect();
        for (path, o) in legacy {
            if !indexed.contains(&path) {
                total = total.saturating_add(o.size);
            }
        }
    }
    total
}

pub async fn usage_owner(s: &AppState, owner: &crate::model::User) -> u64 {
    let mut total = 0u64;
    if let Ok(projects) = s.db.projects_by_owner(&owner.id).await {
        for p in projects {
            total = total.saturating_add(usage_project(s, &p).await);
        }
    }
    total
}

pub async fn hash_file(path: &Path) -> Result<(String, u64), String> {
    let mut f = tokio::fs::File::open(path)
        .await
        .map_err(|e| e.to_string())?;
    let mut h = Sha256::new();
    let mut size = 0u64;
    let mut buf = vec![0u8; 1024 * 1024];
    loop {
        let n = f.read(&mut buf).await.map_err(|e| e.to_string())?;
        if n == 0 {
            break;
        }
        size += n as u64;
        h.update(&buf[..n]);
    }
    Ok((hex::encode(h.finalize()), size))
}

async fn pin_upload(s: &AppState, hash: &str, size: u64) -> Result<(), String> {
    for _ in 0..20 {
        match s.db.cas_pin_upload(hash, size, AppState::now()).await {
            Ok(()) => return Ok(()),
            Err(DbError::Conflict) => {
                tokio::time::sleep(std::time::Duration::from_millis(100)).await
            }
            Err(e) => return Err(e.to_string()),
        }
    }
    Err("object is being reclaimed".into())
}

pub async fn store_hashed_spool(
    s: &AppState,
    project: &Project,
    rel: &str,
    tmp: &Path,
    hash: &str,
    size: u64,
) -> Result<(), String> {
    store_hashed_spool_progress(s, project, rel, tmp, hash, size, None).await
}

pub async fn store_hashed_spool_progress(
    s: &AppState,
    project: &Project,
    rel: &str,
    tmp: &Path,
    hash: &str,
    size: u64,
    progress: Option<Box<dyn FnMut(&[u8]) + Send>>,
) -> Result<(), String> {
    pin_upload(s, hash, size).await?;
    let key = object_key(hash);
    let result = async {
        let present = s.blobs.head(&key).await.ok() == Some(size);
        if !present {
            let f = tokio::fs::File::open(tmp)
                .await
                .map_err(|e| e.to_string())?;
            if let Some(mut progress) = progress {
                let mut reader = InspectReader::new(f, move |bytes| progress(bytes));
                s.blobs.put(&key, size, &mut reader).await?;
            } else {
                let mut f = f;
                s.blobs.put(&key, size, &mut f).await?;
            }
            if s.blobs.head(&key).await.ok() != Some(size) {
                let _ = s.blobs.delete(&key).await;
                return Err("stored object failed verification".into());
            }
        }
        s.db.file_ref_put(
            &project.id,
            rel,
            hash,
            size,
            AppState::now(),
            &crate::model::new_id(),
            true,
        )
        .await
        .map_err(|e| e.to_string())
    }
    .await;
    if result.is_err() {
        let _ = s.db.cas_unpin(hash, false, AppState::now()).await;
    }
    result
}

pub async fn store_spool(
    s: &AppState,
    project: &Project,
    rel: &str,
    tmp: &Path,
) -> Result<(String, u64), String> {
    let (hash, size) = hash_file(tmp).await?;
    store_hashed_spool(s, project, rel, tmp, &hash, size).await?;
    Ok((hash, size))
}

pub async fn reference_existing_object(
    s: &AppState,
    project: &Project,
    rel: &str,
    hash: &str,
    size: u64,
) -> Result<bool, String> {
    let pinned = match s.db.cas_pin_existing(hash, size, AppState::now()).await {
        Ok(v) => v,
        Err(DbError::Conflict) => false,
        Err(e) => return Err(e.to_string()),
    };
    if !pinned || s.blobs.head(&object_key(hash)).await.ok() != Some(size) {
        if pinned {
            let _ = s.db.cas_unpin(hash, false, AppState::now()).await;
        }
        return Ok(false);
    }
    match s
        .db
        .file_ref_put(
            &project.id,
            rel,
            hash,
            size,
            AppState::now(),
            &crate::model::new_id(),
            true,
        )
        .await
    {
        Ok(()) => Ok(true),
        Err(e) => {
            let _ = s.db.cas_unpin(hash, false, AppState::now()).await;
            Err(e.to_string())
        }
    }
}

pub async fn instant_reference(
    s: &AppState,
    project: &Project,
    rel: &str,
    hash: &str,
    size: u64,
    user_id: &str,
) -> Result<bool, String> {
    if !valid_hash(hash) {
        return Ok(false);
    }
    let pinned = match s.db.cas_pin_existing(hash, size, AppState::now()).await {
        Ok(v) => v,
        Err(DbError::Conflict) => false,
        Err(e) => return Err(e.to_string()),
    };
    if !pinned {
        return Ok(false);
    }
    let ok = async {
        let owner_refs =
            s.db.file_refs_hash_owner(user_id, hash)
                .await
                .map_err(|e| e.to_string())?;
        let key = object_key(hash);
        if owner_refs == 0 || s.blobs.head(&key).await.ok() != Some(size) {
            return Ok(false);
        }
        let mut head = Vec::new();
        if size > 0 {
            let (_, _, mut stream) = s
                .blobs
                .get_range(&key, 0, size.saturating_sub(1).min(511))
                .await?;
            while let Some(chunk) = stream.next().await {
                head.extend_from_slice(&chunk.map_err(|e| e.to_string())?);
                if head.len() >= 512 {
                    break;
                }
            }
        }
        if !files::sniff_ok(rel, &head) {
            return Ok(false);
        }
        s.db.file_ref_put(
            &project.id,
            rel,
            hash,
            size,
            AppState::now(),
            &crate::model::new_id(),
            true,
        )
        .await
        .map_err(|e| e.to_string())?;
        Ok(true)
    }
    .await;
    match ok {
        Ok(v) => {
            if !v {
                let _ = s.db.cas_unpin(hash, false, AppState::now()).await;
            }
            Ok(v)
        }
        Err(e) => {
            let _ = s.db.cas_unpin(hash, false, AppState::now()).await;
            Err(e)
        }
    }
}

pub async fn copy_blob_to_hashed_spool(
    s: &AppState,
    key: &str,
    tmp: &Path,
) -> Result<(String, u64), String> {
    let (_, mut stream) = s.blobs.get(key).await?;
    let mut f = tokio::fs::File::create(tmp)
        .await
        .map_err(|e| e.to_string())?;
    let mut h = Sha256::new();
    let mut size = 0u64;
    while let Some(chunk) = stream.next().await {
        let b = chunk.map_err(|e| e.to_string())?;
        size += b.len() as u64;
        h.update(&b);
        f.write_all(&b).await.map_err(|e| e.to_string())?;
    }
    f.flush().await.map_err(|e| e.to_string())?;
    Ok((hex::encode(h.finalize()), size))
}

pub async fn migrate_project(s: &AppState, project: &Project) -> Result<(), String> {
    if s.db.cas_migration_done(&project.id).await.unwrap_or(false) {
        return Ok(());
    }
    let (_, legacy) = legacy_tree(s, project).await?;
    for (rel, obj) in legacy {
        if s.db
            .file_ref(&project.id, &rel)
            .await
            .map_err(|e| e.to_string())?
            .is_some()
        {
            let _ = s.blobs.delete(&project_key(project, &rel)).await;
            continue;
        }
        let tmp = s
            .cfg
            .data_dir
            .join("tmp")
            .join(format!("cas-migrate-{}", crate::model::new_id()));
        if let Some(parent) = tmp.parent() {
            let _ = tokio::fs::create_dir_all(parent).await;
        }
        let legacy_key = project_key(project, &rel);
        let hashed = copy_blob_to_hashed_spool(s, &legacy_key, &tmp).await;
        let result = match hashed {
            Ok((hash, size)) => {
                pin_upload(s, &hash, size).await?;
                let key = object_key(&hash);
                let write_result = async {
                    if s.blobs.head(&key).await.ok() != Some(size) {
                        let mut f = tokio::fs::File::open(&tmp)
                            .await
                            .map_err(|e| e.to_string())?;
                        s.blobs.put(&key, size, &mut f).await?;
                    }
                    s.db.file_ref_insert_missing(
                        &project.id,
                        &rel,
                        &hash,
                        size,
                        obj.modified,
                        &obj.rev,
                    )
                    .await
                    .map_err(|e| e.to_string())
                }
                .await;
                if write_result.is_err() {
                    let _ = s.db.cas_unpin(&hash, false, AppState::now()).await;
                } else {
                    let _ = s.db.cas_unpin(&hash, true, AppState::now()).await;
                }
                write_result.map(|_| ())
            }
            Err(e) => Err(e),
        };
        let _ = tokio::fs::remove_file(&tmp).await;
        result?;
        let _ = s.blobs.delete(&legacy_key).await;
    }
    s.db.cas_migration_mark(&project.id, AppState::now())
        .await
        .map_err(|e| e.to_string())
}

pub async fn migrate_once(s: &Arc<AppState>) {
    let users = match s.db.user_ids_all().await {
        Ok(v) => v,
        Err(e) => {
            tracing::warn!("cas migration users: {e}");
            return;
        }
    };
    for uid in users {
        let projects = match s.db.projects_by_owner(&uid).await {
            Ok(v) => v,
            Err(_) => continue,
        };
        for p in projects {
            if let Err(e) = migrate_project(s, &p).await {
                tracing::warn!("cas migration project {}: {e}", p.id);
            }
        }
    }
}

pub fn spawn_migration(s: Arc<AppState>) {
    tokio::spawn(async move {
        loop {
            migrate_once(&s).await;
            collect_garbage(&s).await;
            tokio::time::sleep(std::time::Duration::from_secs(3600)).await;
        }
    });
}

pub async fn collect_garbage(s: &Arc<AppState>) {
    let now = AppState::now();
    let _ = s.db.cas_reset_pins(now - 24 * 3600).await;
    let objects = match s.db.cas_collect_candidates(now - 300, 100).await {
        Ok(v) => v,
        Err(e) => {
            tracing::warn!("cas garbage scan: {e}");
            return;
        }
    };
    for object in objects {
        if !s
            .db
            .cas_mark_collecting(&object.hash, now)
            .await
            .unwrap_or(false)
            && object.state != "collecting"
        {
            continue;
        }
        let key = object_key(&object.hash);
        if let Err(e) = s.blobs.delete(&key).await {
            if e != "not found" {
                tracing::warn!("cas garbage delete {key}: {e}");
            }
        }
        let _ =
            s.db.cas_finish_collecting(&object.hash, AppState::now())
                .await;
    }
}

pub fn tmp_path(s: &AppState, prefix: &str) -> PathBuf {
    s.cfg
        .data_dir
        .join("tmp")
        .join(format!("{prefix}-{}", crate::model::new_id()))
}
