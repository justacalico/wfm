ALTER TABLE render_nodes ADD COLUMN disabled_at INTEGER NOT NULL DEFAULT 0;
UPDATE render_nodes SET disabled_at=strftime('%s','now') WHERE disabled=1;
