ALTER TABLE render_nodes ADD COLUMN disabled_at BIGINT NOT NULL DEFAULT 0;
UPDATE render_nodes SET disabled_at=extract(epoch from now())::bigint WHERE disabled=1;
