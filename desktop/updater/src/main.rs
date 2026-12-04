#![cfg_attr(all(target_os = "windows", not(test)), windows_subsystem = "windows")]

use serde::Deserialize;
use serde_json::json;
use sha2::{Digest, Sha256};
use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

#[derive(Deserialize)]
struct Release {
    tag_name: Option<String>,
    assets: Option<ReleaseAssets>,
}

#[derive(Deserialize)]
struct ReleaseAssets {
    links: Option<Vec<ReleaseLink>>,
}

#[derive(Deserialize, Clone)]
struct ReleaseLink {
    name: Option<String>,
    url: Option<String>,
    direct_asset_url: Option<String>,
}

impl ReleaseLink {
    fn href(&self) -> &str {
        self.direct_asset_url
            .as_deref()
            .or(self.url.as_deref())
            .unwrap_or("")
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum PackageKind {
    Debian,
    Rpm,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum InstallMethod {
    Archive,
    Package(PackageKind),
}

#[derive(PartialEq, Eq, Debug)]
enum InstallTarget {
    Directory(PathBuf),
    MacApp(PathBuf),
}

struct Config {
    version: String,
    exe: PathBuf,
    status_file: PathBuf,
    api_url: Option<String>,
    wait: bool,
}

fn parse_args(args: &[String]) -> Result<Config, String> {
    let mut version = String::new();
    let mut exe = PathBuf::new();
    let mut status_file = PathBuf::new();
    let mut api_url = None;
    let mut wait = true;
    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--version" if i + 1 < args.len() => {
                version = args[i + 1]
                    .trim()
                    .trim_start_matches(['v', 'V'])
                    .to_string();
                i += 1;
            }
            "--exe" if i + 1 < args.len() => {
                exe = PathBuf::from(&args[i + 1]);
                i += 1;
            }
            "--status-file" if i + 1 < args.len() => {
                status_file = PathBuf::from(&args[i + 1]);
                i += 1;
            }
            "--api-url" if i + 1 < args.len() => {
                api_url = Some(args[i + 1].clone());
                i += 1;
            }
            "--no-wait" => wait = false,
            other => return Err(format!("unknown argument: {other}")),
        }
        i += 1;
    }
    if version.is_empty() || exe.as_os_str().is_empty() || status_file.as_os_str().is_empty() {
        return Err(
            "usage: wfm-updater --version <version> --exe <path> --status-file <path> [--api-url <url>] [--no-wait]"
                .to_string(),
        );
    }
    Ok(Config {
        version,
        exe,
        status_file,
        api_url,
        wait,
    })
}

fn write_status(file: &Path, state: &str, progress: Option<f64>, message: &str, version: &str) {
    if let Some(parent) = file.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let body = json!({
        "state": state,
        "progress": progress,
        "message": message,
        "version": version,
    });
    let _ = fs::write(file, body.to_string());
}

fn install_target(exe: &Path) -> Result<InstallTarget, String> {
    for path in exe.ancestors() {
        if path.extension().is_some_and(|e| e == "app") {
            return Ok(InstallTarget::MacApp(path.to_path_buf()));
        }
    }
    exe.parent()
        .map(|p| InstallTarget::Directory(p.to_path_buf()))
        .ok_or_else(|| "cannot find the installation directory".to_string())
}

fn archive_name(version: &str, os: &str, arch: &str) -> Result<String, String> {
    match (os, arch) {
        ("windows", "x86_64") => Ok(format!("wfm-desktop-{version}-windows-x64.zip")),
        ("macos", "aarch64") => Ok(format!("wfm-desktop-{version}-macos-arm64.tar.gz")),
        ("linux", "x86_64") => Ok(format!("wfm-desktop-{version}-linux-x86_64.tar.gz")),
        ("linux", "aarch64") => Ok(format!("wfm-desktop-{version}-linux-aarch64.tar.gz")),
        _ => Err(format!("no desktop updater build for {os}/{arch}")),
    }
}

fn package_name(version: &str, arch: &str, kind: PackageKind) -> Result<String, String> {
    let suffix = match arch {
        "x86_64" => "linux-x86_64",
        "aarch64" => "linux-aarch64",
        _ => return Err(format!("no Linux updater build for {arch}")),
    };
    let ext = match kind {
        PackageKind::Debian => "deb",
        PackageKind::Rpm => "rpm",
    };
    Ok(format!("wfm-desktop-{version}-{suffix}.{ext}"))
}

fn checksum_for(checksums: &str, name: &str) -> Option<String> {
    for line in checksums.lines() {
        let mut parts = line.split_whitespace();
        let Some(hash) = parts.next() else {
            continue;
        };
        let Some(file) = parts.next() else {
            continue;
        };
        if file.trim_start_matches('*') == name && hash.len() == 64 {
            return Some(hash.to_ascii_lowercase());
        }
    }
    None
}

fn select_link<'a>(links: &'a [ReleaseLink], name: &str) -> Result<&'a ReleaseLink, String> {
    links
        .iter()
        .find(|l| l.name.as_deref() == Some(name) && !l.href().is_empty())
        .ok_or_else(|| format!("release asset is missing: {name}"))
}

fn asset_url(api_url: &str, href: &str) -> Result<String, String> {
    if href.starts_with("https://") || href.starts_with("http://") {
        return Ok(href.to_string());
    }
    url::Url::parse(api_url)
        .map_err(|e| e.to_string())?
        .join(href)
        .map(|u| u.to_string())
        .map_err(|e| e.to_string())
}

fn client() -> Result<reqwest::blocking::Client, String> {
    reqwest::blocking::Client::builder()
        .user_agent("wfm-updater")
        .timeout(Duration::from_secs(60 * 30))
        .build()
        .map_err(|e| e.to_string())
}

fn fetch_release(client: &reqwest::blocking::Client, api_url: &str) -> Result<Release, String> {
    let release: Release = client
        .get(api_url)
        .send()
        .map_err(|e| e.to_string())?
        .error_for_status()
        .map_err(|e| e.to_string())?
        .json()
        .map_err(|e| e.to_string())?;
    Ok(release)
}

fn download_checked(
    client: &reqwest::blocking::Client,
    url: &str,
    dest: &Path,
    expected: Option<&str>,
    status_file: &Path,
    version: &str,
) -> Result<(), String> {
    let mut response = client
        .get(url)
        .send()
        .map_err(|e| e.to_string())?
        .error_for_status()
        .map_err(|e| e.to_string())?;
    let total = response.content_length().unwrap_or(0);
    let mut file = fs::File::create(dest).map_err(|e| e.to_string())?;
    let mut hasher = Sha256::new();
    let mut buf = [0u8; 65536];
    let mut done = 0u64;
    let mut last = Instant::now() - Duration::from_secs(1);
    loop {
        let n = response.read(&mut buf).map_err(|e| e.to_string())?;
        if n == 0 {
            break;
        }
        file.write_all(&buf[..n]).map_err(|e| e.to_string())?;
        hasher.update(&buf[..n]);
        done += n as u64;
        if last.elapsed() >= Duration::from_millis(200) {
            let progress = (total > 0).then(|| done as f64 / total as f64);
            write_status(status_file, "downloading", progress, "", version);
            last = Instant::now();
        }
    }
    write_status(status_file, "verifying", None, "", version);
    let digest = hex::encode(hasher.finalize());
    if let Some(expected) = expected {
        if digest != expected.to_ascii_lowercase() {
            let _ = fs::remove_file(dest);
            return Err("downloaded asset failed checksum verification".to_string());
        }
    }
    Ok(())
}

fn safe_tar_path(path: &Path) -> bool {
    !path.is_absolute()
        && path
            .components()
            .all(|c| !matches!(c, std::path::Component::ParentDir))
}

fn extract_tar_gz(archive: &Path, dest: &Path) -> Result<(), String> {
    let file = fs::File::open(archive).map_err(|e| e.to_string())?;
    let decoder = flate2::read::GzDecoder::new(file);
    let mut tar = tar::Archive::new(decoder);
    for entry in tar.entries().map_err(|e| e.to_string())? {
        let mut entry = entry.map_err(|e| e.to_string())?;
        let path = entry.path().map_err(|e| e.to_string())?.to_path_buf();
        if !safe_tar_path(&path) {
            return Err(format!("unsafe path in archive: {}", path.display()));
        }
        if !entry.unpack_in(dest).map_err(|e| e.to_string())? {
            return Err(format!("unsafe path in archive: {}", path.display()));
        }
    }
    Ok(())
}

fn extract_zip(archive: &Path, dest: &Path) -> Result<(), String> {
    let file = fs::File::open(archive).map_err(|e| e.to_string())?;
    let mut zip = zip::ZipArchive::new(file).map_err(|e| e.to_string())?;
    for i in 0..zip.len() {
        let mut entry = zip.by_index(i).map_err(|e| e.to_string())?;
        let Some(path) = entry.enclosed_name() else {
            return Err("unsafe path in archive".to_string());
        };
        let out = dest.join(path);
        if entry.name().ends_with('/') {
            fs::create_dir_all(&out).map_err(|e| e.to_string())?;
            continue;
        }
        if let Some(parent) = out.parent() {
            fs::create_dir_all(parent).map_err(|e| e.to_string())?;
        }
        let mut file = fs::File::create(&out).map_err(|e| e.to_string())?;
        std::io::copy(&mut entry, &mut file).map_err(|e| e.to_string())?;
        #[cfg(unix)]
        if let Some(mode) = entry.unix_mode() {
            use std::os::unix::fs::PermissionsExt;
            let _ = fs::set_permissions(&out, fs::Permissions::from_mode(mode));
        }
    }
    Ok(())
}

fn extract_archive(archive: &Path, dest: &Path) -> Result<(), String> {
    fs::create_dir_all(dest).map_err(|e| e.to_string())?;
    if archive.extension().is_some_and(|e| e == "zip") {
        extract_zip(archive, dest)
    } else {
        extract_tar_gz(archive, dest)
    }
}

fn unique_path(parent: &Path, label: &str) -> PathBuf {
    let n = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_nanos();
    parent.join(format!(".wfm-{label}-{}-{n}", std::process::id()))
}

fn writable_dir(path: &Path) -> bool {
    let probe = unique_path(path, "probe");
    match fs::File::create(&probe) {
        Ok(_) => {
            let _ = fs::remove_file(&probe);
            true
        }
        Err(_) => false,
    }
}

fn command_exists(name: &str) -> bool {
    std::env::var_os("PATH")
        .is_some_and(|path| std::env::split_paths(&path).any(|dir| dir.join(name).is_file()))
}

fn target_parent_writable(target: &InstallTarget) -> bool {
    let path = match target {
        InstallTarget::Directory(p) => p.parent(),
        InstallTarget::MacApp(p) => p.parent(),
    };
    path.is_some_and(writable_dir)
}

fn linux_package_method() -> Option<PackageKind> {
    if command_exists("dpkg") {
        return Some(PackageKind::Debian);
    }
    if command_exists("rpm") {
        return Some(PackageKind::Rpm);
    }
    None
}

fn packaged_linux_install(target: &InstallTarget) -> bool {
    matches!(target, InstallTarget::Directory(path) if path == Path::new("/opt/wfm"))
}

fn install_method(target: &InstallTarget, os: &str) -> InstallMethod {
    if target_parent_writable(target) {
        return InstallMethod::Archive;
    }
    if os == "linux" && packaged_linux_install(target) && command_exists("pkexec") {
        if let Some(kind) = linux_package_method() {
            return InstallMethod::Package(kind);
        }
    }
    InstallMethod::Archive
}

fn wait_for_exit(wait: bool) {
    if !wait {
        return;
    }
    let mut stdin = std::io::stdin();
    let mut buf = [0u8; 1024];
    loop {
        match stdin.read(&mut buf) {
            Ok(0) | Err(_) => break,
            Ok(_) => {}
        }
    }
}

fn swap_paths(current: &Path, staged: &Path, backup: &Path) -> Result<(), String> {
    fs::rename(current, backup)
        .map_err(|e| format!("cannot move the current installation aside: {e}"))?;
    if let Err(e) = fs::rename(staged, current) {
        let _ = fs::rename(backup, current);
        return Err(format!("cannot install the new version: {e}"));
    }
    Ok(())
}

fn restore_backup(current: &Path, backup: &Path) -> Result<(), String> {
    let parent = current
        .parent()
        .ok_or_else(|| "cannot find the installation directory".to_string())?;
    let failed = unique_path(parent, "failed");
    fs::rename(current, &failed)
        .map_err(|e| format!("cannot remove a partial installation: {e}"))?;
    fs::rename(backup, current)
        .map_err(|e| format!("cannot restore the previous installation: {e}"))?;
    let _ = fs::remove_dir_all(&failed);
    Ok(())
}

fn install_extracted(target: &InstallTarget, scratch: &Path) -> Result<PathBuf, String> {
    match target {
        InstallTarget::Directory(current) => {
            let parent = current
                .parent()
                .ok_or_else(|| "cannot find the installation directory".to_string())?;
            let backup = unique_path(parent, "backup");
            swap_paths(current, scratch, &backup)?;
            Ok(backup)
        }
        InstallTarget::MacApp(current) => {
            let staged = scratch.join(
                current
                    .file_name()
                    .ok_or_else(|| "cannot find the app bundle name".to_string())?,
            );
            if !staged.exists() {
                return Err("the downloaded archive does not contain the app bundle".to_string());
            }
            let parent = current
                .parent()
                .ok_or_else(|| "cannot find the app installation directory".to_string())?;
            let backup = unique_path(parent, "backup");
            swap_paths(current, &staged, &backup)?;
            Ok(backup)
        }
    }
}

fn run_package_installer(kind: PackageKind, package: &Path) -> Result<(), String> {
    let tool = match kind {
        PackageKind::Debian => "dpkg",
        PackageKind::Rpm => "rpm",
    };
    let install_arg = match kind {
        PackageKind::Debian => "-i",
        PackageKind::Rpm => "-U",
    };
    let status = Command::new("pkexec")
        .arg(tool)
        .arg(install_arg)
        .arg(package)
        .status()
        .map_err(|e| e.to_string())?;
    if status.success() {
        Ok(())
    } else {
        Err(format!("system package installer failed with {status}"))
    }
}

fn launch(exe: &Path) -> Result<(), String> {
    Command::new(exe)
        .spawn()
        .map(|_| ())
        .map_err(|e| format!("cannot relaunch WFM: {e}"))
}

fn release_api(version: &str) -> String {
    format!("https://gitlab.com/api/v4/projects/HttpAnimations%2Fwfm/releases/v{version}")
}

fn update(cfg: &Config) -> Result<(), String> {
    write_status(&cfg.status_file, "preparing", None, "", &cfg.version);
    let os = std::env::consts::OS;
    let arch = std::env::consts::ARCH;
    let target = install_target(&cfg.exe)?;
    let method = install_method(&target, os);
    if method == InstallMethod::Archive && !target_parent_writable(&target) {
        return Err("the installation directory is not writable".to_string());
    }
    let asset_name = match method {
        InstallMethod::Archive => archive_name(&cfg.version, os, arch)?,
        InstallMethod::Package(kind) => package_name(&cfg.version, arch, kind)?,
    };
    let api_url = cfg
        .api_url
        .clone()
        .unwrap_or_else(|| release_api(&cfg.version));
    let client = client()?;
    let release = fetch_release(&client, &api_url)?;
    let expected_tag = format!("v{}", cfg.version);
    if release.tag_name.as_deref() != Some(expected_tag.as_str()) {
        return Err(format!(
            "release tag mismatch: expected {expected_tag}, got {}",
            release.tag_name.as_deref().unwrap_or("none")
        ));
    }
    let links = release.assets.and_then(|a| a.links).unwrap_or_default();
    let checksums_link = select_link(&links, "SHA256SUMS.txt")?;
    let asset_link = select_link(&links, &asset_name)?;
    let work = unique_path(&std::env::temp_dir(), "work");
    fs::create_dir_all(&work).map_err(|e| e.to_string())?;
    let checksums_file = work.join("SHA256SUMS.txt");
    let checksums_url = asset_url(&api_url, checksums_link.href())?;
    download_checked(
        &client,
        &checksums_url,
        &checksums_file,
        None,
        &cfg.status_file,
        &cfg.version,
    )?;
    let checksums = fs::read_to_string(&checksums_file).map_err(|e| e.to_string())?;
    let expected = checksum_for(&checksums, &asset_name)
        .ok_or_else(|| format!("release checksum is missing: {asset_name}"))?;
    let archive = work.join(&asset_name);
    let url = asset_url(&api_url, asset_link.href())?;
    download_checked(
        &client,
        &url,
        &archive,
        Some(&expected),
        &cfg.status_file,
        &cfg.version,
    )?;
    let scratch = unique_path(&work, "new");
    if method == InstallMethod::Archive {
        extract_archive(&archive, &scratch)?;
    }
    write_status(&cfg.status_file, "ready", Some(1.0), "", &cfg.version);
    wait_for_exit(cfg.wait);
    write_status(&cfg.status_file, "installing", None, "", &cfg.version);
    let installed = match method {
        InstallMethod::Archive => install_extracted(&target, &scratch).map(Some),
        InstallMethod::Package(kind) => run_package_installer(kind, &archive).map(|_| None),
    };
    let backup = match installed {
        Ok(backup) => backup,
        Err(e) => {
            let _ = launch(&cfg.exe);
            write_status(&cfg.status_file, "error", None, &e, &cfg.version);
            return Err(e);
        }
    };
    write_status(&cfg.status_file, "relaunching", None, "", &cfg.version);
    if let Err(e) = launch(&cfg.exe) {
        if let Some(backup) = backup.as_ref() {
            let current = match &target {
                InstallTarget::Directory(p) | InstallTarget::MacApp(p) => p,
            };
            let _ = restore_backup(current, backup);
            let _ = launch(&cfg.exe);
        }
        write_status(&cfg.status_file, "error", None, &e, &cfg.version);
        return Err(e);
    }
    if let Some(backup) = backup {
        let _ = fs::remove_dir_all(backup);
    }
    let _ = fs::remove_dir_all(&work);
    write_status(&cfg.status_file, "done", Some(1.0), "", &cfg.version);
    Ok(())
}

fn main() {
    let args = std::env::args().skip(1).collect::<Vec<_>>();
    let code = match parse_args(&args) {
        Ok(cfg) => match update(&cfg) {
            Ok(()) => 0,
            Err(e) => {
                write_status(&cfg.status_file, "error", None, &e, &cfg.version);
                eprintln!("wfm-updater: {e}");
                1
            }
        },
        Err(e) => {
            eprintln!("wfm-updater: {e}");
            2
        }
    };
    std::process::exit(code);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_versions_and_required_args() {
        let args = vec![
            "--version".into(),
            "v1.2.3".into(),
            "--exe".into(),
            "/opt/wfm/wfm".into(),
            "--status-file".into(),
            "/tmp/status.json".into(),
            "--no-wait".into(),
        ];
        let cfg = parse_args(&args).unwrap();
        assert_eq!(cfg.version, "1.2.3");
        assert!(!cfg.wait);
        assert!(parse_args(&["--version".into(), "1".into()]).is_err());
        assert!(parse_args(&["--bogus".into()]).is_err());
    }

    #[test]
    fn selects_exact_platform_assets() {
        assert_eq!(
            archive_name("9.9.1", "windows", "x86_64").unwrap(),
            "wfm-desktop-9.9.1-windows-x64.zip"
        );
        assert_eq!(
            archive_name("9.9.1", "macos", "aarch64").unwrap(),
            "wfm-desktop-9.9.1-macos-arm64.tar.gz"
        );
        assert_eq!(
            archive_name("9.9.1", "linux", "x86_64").unwrap(),
            "wfm-desktop-9.9.1-linux-x86_64.tar.gz"
        );
        assert_eq!(
            archive_name("9.9.1", "linux", "aarch64").unwrap(),
            "wfm-desktop-9.9.1-linux-aarch64.tar.gz"
        );
        assert!(archive_name("9.9.1", "macos", "x86_64").is_err());
        assert_eq!(
            package_name("9.9.1", "x86_64", PackageKind::Debian).unwrap(),
            "wfm-desktop-9.9.1-linux-x86_64.deb"
        );
        assert_eq!(
            package_name("9.9.1", "aarch64", PackageKind::Rpm).unwrap(),
            "wfm-desktop-9.9.1-linux-aarch64.rpm"
        );
    }

    #[test]
    fn reads_release_checksums() {
        let sums = "abc123  other.zip\n0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef *wfm-desktop-1.2.3-windows-x64.zip\n";
        assert_eq!(
            checksum_for(sums, "wfm-desktop-1.2.3-windows-x64.zip").as_deref(),
            Some("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef")
        );
        assert_eq!(checksum_for(sums, "missing.zip"), None);
    }

    #[test]
    fn finds_app_and_directory_targets() {
        assert_eq!(
            install_target(Path::new("/opt/wfm/wfm")).unwrap(),
            InstallTarget::Directory(PathBuf::from("/opt/wfm"))
        );
        assert_eq!(
            install_target(Path::new("/Applications/wfm.app/Contents/MacOS/wfm")).unwrap(),
            InstallTarget::MacApp(PathBuf::from("/Applications/wfm.app"))
        );
    }

    #[test]
    fn rejects_archive_parent_traversal() {
        assert!(!safe_tar_path(Path::new("../wfm")));
        assert!(!safe_tar_path(Path::new("/tmp/wfm")));
        assert!(safe_tar_path(Path::new("wfm/bin")));
    }

    fn temp_root(label: &str) -> PathBuf {
        let n = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let root = std::env::temp_dir().join(format!(
            "wfm-updater-test-{label}-{}-{n}",
            std::process::id()
        ));
        fs::create_dir_all(&root).unwrap();
        root
    }

    fn release_server(
        listener: std::net::TcpListener,
        files: Vec<(String, Vec<u8>)>,
        release: Vec<u8>,
    ) {
        std::thread::spawn(move || {
            for _ in 0..=files.len() {
                let (mut socket, _) = listener.accept().unwrap();
                let mut buf = [0u8; 8192];
                let n = socket.read(&mut buf).unwrap();
                let request = String::from_utf8_lossy(&buf[..n]);
                let path = request.split_whitespace().nth(1).unwrap_or("/").to_string();
                let (body, status) = if path == "/release.json" {
                    (release.clone(), "200 OK")
                } else if let Some((_, body)) = files.iter().find(|(name, _)| *name == path) {
                    (body.clone(), "200 OK")
                } else {
                    (b"not found".to_vec(), "404 Not Found")
                };
                let head = format!(
                    "HTTP/1.1 {status}\r\ncontent-length: {}\r\nconnection: close\r\n\r\n",
                    body.len()
                );
                socket.write_all(head.as_bytes()).unwrap();
                socket.write_all(&body).unwrap();
            }
        });
    }

    fn linux_bundle(version: &str, text: &str) -> (Vec<u8>, String) {
        let mut gz = flate2::write::GzEncoder::new(Vec::new(), flate2::Compression::fast());
        {
            let mut tar = tar::Builder::new(&mut gz);
            let app = format!("#!/bin/sh\n# {version}\n# {}\nexit 0\n", text);
            let mut header = tar::Header::new_gnu();
            header.set_mode(0o755);
            header.set_size(app.len() as u64);
            header.set_cksum();
            tar.append_data(&mut header, "wfm", app.as_bytes()).unwrap();
            let data = b"new data\n";
            let mut header = tar::Header::new_gnu();
            header.set_mode(0o644);
            header.set_size(data.len() as u64);
            header.set_cksum();
            tar.append_data(&mut header, "data.txt", &data[..]).unwrap();
            tar.finish().unwrap();
        }
        let bytes = gz.finish().unwrap();
        let mut hasher = Sha256::new();
        hasher.update(&bytes);
        (bytes, hex::encode(hasher.finalize()))
    }

    #[test]
    fn installs_a_verified_exact_release() {
        let root = temp_root("install");
        let install = root.join("install");
        fs::create_dir_all(&install).unwrap();
        let exe = install.join("wfm");
        fs::write(&exe, "#!/bin/sh\n# old\nexit 0\n").unwrap();
        fs::write(install.join("data.txt"), "old data\n").unwrap();
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            fs::set_permissions(&exe, fs::Permissions::from_mode(0o755)).unwrap();
        }
        let asset_name =
            archive_name("9.9.1", std::env::consts::OS, std::env::consts::ARCH).unwrap();
        let (asset, sha) = linux_bundle("9.9.1", "new");
        let sums = format!("{sha}  {asset_name}\n").into_bytes();
        let base = format!("http://PLACEHOLDER");
        let release = json!({
            "tag_name": "v9.9.1",
            "assets": {"links": [
                {"name": "SHA256SUMS.txt", "direct_asset_url": format!("{base}/SHA256SUMS.txt")},
                {"name": asset_name, "direct_asset_url": format!("{base}/{asset_name}")},
            ]}
        })
        .to_string()
        .into_bytes();
        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let addr = listener.local_addr().unwrap();
        let release = String::from_utf8(release)
            .unwrap()
            .replace("http://PLACEHOLDER", &format!("http://{addr}"))
            .into_bytes();
        release_server(
            listener,
            vec![
                ("/SHA256SUMS.txt".into(), sums),
                (format!("/{asset_name}"), asset),
            ],
            release,
        );
        let api = format!("http://{addr}/release.json");
        let status = root.join("status.json");
        update(&Config {
            version: "9.9.1".into(),
            exe: exe.clone(),
            status_file: status.clone(),
            api_url: Some(api),
            wait: false,
        })
        .unwrap();
        let installed = fs::read_to_string(&exe).unwrap();
        assert!(installed.contains("new"));
        assert_eq!(
            fs::read_to_string(install.join("data.txt")).unwrap(),
            "new data\n"
        );
        let written: serde_json::Value =
            serde_json::from_str(&fs::read_to_string(status).unwrap()).unwrap();
        assert_eq!(written["state"], "done");
        std::thread::sleep(Duration::from_millis(50));
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn extracts_windows_style_zip_archives() {
        let root = temp_root("zip");
        let archive = root.join("bundle.zip");
        let mut writer = zip::ZipWriter::new(fs::File::create(&archive).unwrap());
        writer
            .start_file("wfm.exe", zip::write::SimpleFileOptions::default())
            .unwrap();
        writer.write_all(b"new exe").unwrap();
        writer
            .start_file(
                "craft/wfm-webview.exe",
                zip::write::SimpleFileOptions::default(),
            )
            .unwrap();
        writer.write_all(b"helper").unwrap();
        writer.finish().unwrap();
        let out = root.join("out");
        extract_archive(&archive, &out).unwrap();
        assert_eq!(fs::read(out.join("wfm.exe")).unwrap(), b"new exe");
        assert_eq!(
            fs::read(out.join("craft").join("wfm-webview.exe")).unwrap(),
            b"helper"
        );
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn selects_links_and_resolves_relative_urls() {
        let links = vec![
            ReleaseLink {
                name: Some("asset.zip".into()),
                url: Some("/uploads/asset.zip".into()),
                direct_asset_url: None,
            },
            ReleaseLink {
                name: Some("other.zip".into()),
                url: None,
                direct_asset_url: Some("https://example.com/other.zip".into()),
            },
        ];
        assert_eq!(
            select_link(&links, "asset.zip").unwrap().href(),
            "/uploads/asset.zip"
        );
        assert!(select_link(&links, "missing.zip").is_err());
        assert_eq!(
            asset_url("https://gitlab.com/api/release", "/uploads/asset.zip").unwrap(),
            "https://gitlab.com/uploads/asset.zip"
        );
        assert_eq!(
            asset_url("https://gitlab.com/api/release", "https://x.test/a.zip").unwrap(),
            "https://x.test/a.zip"
        );
    }
}
