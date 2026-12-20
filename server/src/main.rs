mod api;
mod auth;
mod blobs;
mod cas;
mod config;
mod dev;
mod files;
mod model;
mod provider;
mod proxies;
mod render;
mod store;
mod web;
mod worker;
mod youtube;
mod zip;

use std::collections::{HashMap, HashSet};
use std::net::SocketAddr;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, RwLock};

use auth::AppState;

mod logbuf;

#[tokio::main]
async fn main() {
    use tracing_subscriber::prelude::*;
    tracing_subscriber::registry()
        .with(
            tracing_subscriber::EnvFilter::try_from_default_env().unwrap_or_else(|_| "info".into()),
        )
        .with(tracing_subscriber::fmt::layer())
        .with(logbuf::BufLayer)
        .init();

    let cfg = match config::Config::load() {
        Ok(c) => c,
        Err(e) => {
            eprintln!("wfm: {e}");
            std::process::exit(2);
        }
    };

    render::check_cli(&cfg.filmcraft_cli).await;

    if let Some(w) = cfg.worker.clone() {
        if let Err(e) = worker::run(w).await {
            tracing::error!("worker failed: {e}");
            std::process::exit(1);
        }
        return;
    }

    let db = match store::connect(&cfg.effective_db_url()).await {
        Ok(d) => d,
        Err(e) => {
            eprintln!("wfm: database: {e}");
            std::process::exit(1);
        }
    };

    let blobs = match blobs::connect(&cfg).await {
        Ok(b) => b,
        Err(e) => {
            tracing::error!("media storage: {e}");
            std::process::exit(1);
        }
    };

    if let Some(mode) = cfg.dev {
        let media = dev::media_root(&cfg.data_dir, &cfg.media_path);
        match mode {
            config::DevMode::Seeded => match dev::ensure_seeded(&db, &media).await {
                Ok(seed) => dev::print_ready(&cfg.addr, &cfg.data_dir, seed),
                Err(e) => {
                    eprintln!("wfm: dev data: {e}");
                    eprintln!("wfm: delete {} and run again", cfg.data_dir.display());
                    std::process::exit(1);
                }
            },
            config::DevMode::None => dev::print_empty(&cfg.addr, &cfg.data_dir),
        }
    }

    let state = Arc::new(AppState {
        cfg: cfg.clone(),
        db,
        blobs,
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
        trusted: RwLock::new(cfg.trusted_proxies.clone()),
        enforce_https: AtomicBool::new(cfg.enforce_https.unwrap_or(false)),
    });
    if let Ok(Some(v)) = state.db.setting_get("server_logs").await {
        logbuf::set_enabled(v != "false");
    }
    if let Ok(Some(v)) = state.db.setting_get("trusted_proxies").await {
        match auth::parse_nets(&v) {
            Ok(nets) => *state.trusted.write().unwrap() = nets,
            Err(e) => tracing::warn!("stored trusted_proxies invalid: {e}"),
        }
    }
    if state.cfg.enforce_https.is_none() {
        if let Ok(Some(v)) = state.db.setting_get("enforce_https").await {
            state.enforce_https.store(v == "true", Ordering::Relaxed);
        }
    }

    cas::spawn_migration(state.clone());
    render::spawn_janitor(state.clone());
    render::spawn_internal_worker(state.clone());
    youtube::spawn_worker(state.clone());
    let cors = web::cors_layer(&state);
    let app = api::router(state.clone())
        .merge(web::router(state.clone()))
        .layer(axum::middleware::from_fn_with_state(
            state.clone(),
            web::enforce_https,
        ))
        .layer(
            tower_http::trace::TraceLayer::new_for_http()
                .make_span_with(
                    tower_http::trace::DefaultMakeSpan::new().level(tracing::Level::INFO),
                )
                .on_response(
                    tower_http::trace::DefaultOnResponse::new().level(tracing::Level::DEBUG),
                ),
        )
        .layer(cors)
        .layer(axum::middleware::from_fn(web::security_headers));

    let addr: SocketAddr = state
        .cfg
        .addr
        .parse()
        .ok()
        .or_else(|| {
            // Bare "8080" or ":8080" means all interfaces on that port.
            state
                .cfg
                .addr
                .trim_start_matches(':')
                .parse::<u16>()
                .ok()
                .map(|p| SocketAddr::from(([0, 0, 0, 0], p)))
        })
        .or_else(|| format!("0.0.0.0{}", state.cfg.addr).parse().ok())
        .unwrap_or_else(|| {
            tracing::warn!(addr = %state.cfg.addr, "cannot parse listen addr, using 0.0.0.0:8080");
            SocketAddr::from(([0, 0, 0, 0], 8080))
        });
    let listener = match tokio::net::TcpListener::bind(addr).await {
        Ok(l) => l,
        Err(e) => {
            eprintln!("wfm: bind {addr}: {e}");
            std::process::exit(1);
        }
    };
    tracing::info!(
        "wfm listening on http://{addr} (data: {})",
        state.cfg.data_dir.display()
    );
    if let Err(e) = axum::serve(
        listener,
        app.into_make_service_with_connect_info::<SocketAddr>(),
    )
    .with_graceful_shutdown(shutdown())
    .await
    {
        tracing::error!("server error: {e}");
    }
}

async fn shutdown() {
    let _ = tokio::signal::ctrl_c().await;
    tracing::info!("shutting down");
}
