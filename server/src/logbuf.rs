use std::collections::VecDeque;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{LazyLock, Mutex};
use std::time::{SystemTime, UNIX_EPOCH};

use tracing::field::{Field, Visit};
use tracing::{Event, Subscriber};
use tracing_subscriber::layer::{Context, Layer};
use tracing_subscriber::registry::LookupSpan;

const CAP: usize = 2000;

#[derive(Clone)]
pub struct LogEntry {
    pub seq: u64,
    pub ts: i64,
    pub level: String,
    pub msg: String,
}

static BUF: LazyLock<Mutex<VecDeque<LogEntry>>> = LazyLock::new(|| Mutex::new(VecDeque::new()));
static SEQ: AtomicU64 = AtomicU64::new(0);
static ENABLED: AtomicBool = AtomicBool::new(true);

fn level_num(l: &str) -> u8 {
    match l {
        "error" => 1,
        "warn" => 2,
        "info" => 3,
        "debug" => 4,
        _ => 5,
    }
}

struct MsgVisitor(String);

impl Visit for MsgVisitor {
    fn record_debug(&mut self, f: &Field, v: &dyn std::fmt::Debug) {
        if f.name() == "message" {
            self.0 = format!("{v:?}");
        } else if self.0.is_empty() {
            self.0 = format!("{}={v:?}", f.name());
        } else {
            self.0.push_str(&format!(" {}={v:?}", f.name()));
        }
    }
}

pub struct BufLayer;

impl<S> Layer<S> for BufLayer
where
    S: Subscriber + for<'a> LookupSpan<'a>,
{
    fn on_event(&self, e: &Event<'_>, _ctx: Context<'_, S>) {
        if !ENABLED.load(Ordering::Relaxed) {
            return;
        }
        let mut v = MsgVisitor(String::new());
        e.record(&mut v);
        if v.0.is_empty() {
            return;
        }
        let ts = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_secs() as i64;
        let level = match *e.metadata().level() {
            tracing::Level::ERROR => "error",
            tracing::Level::WARN => "warn",
            tracing::Level::INFO => "info",
            tracing::Level::DEBUG => "debug",
            _ => "trace",
        };
        let seq = SEQ.fetch_add(1, Ordering::Relaxed) + 1;
        let mut b = BUF.lock().unwrap_or_else(|p| p.into_inner());
        b.push_back(LogEntry {
            seq,
            ts,
            level: level.into(),
            msg: v.0,
        });
        while b.len() > CAP {
            b.pop_front();
        }
    }
}

pub fn tail(level: Option<&str>, after: u64) -> Vec<LogEntry> {
    let cap = level.map(level_num).unwrap_or(5);
    let b = BUF.lock().unwrap_or_else(|p| p.into_inner());
    b.iter()
        .filter(|e| e.seq > after && level_num(&e.level) <= cap)
        .cloned()
        .collect()
}

pub fn set_enabled(enabled: bool) {
    ENABLED.store(enabled, Ordering::Relaxed);
    if !enabled {
        BUF.lock().unwrap_or_else(|p| p.into_inner()).clear();
    }
}
