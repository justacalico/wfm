ALTER TABLE render_nodes ADD COLUMN internal INTEGER NOT NULL DEFAULT 0;
INSERT OR IGNORE INTO render_nodes(id,name,token_hash,disabled,created_at,last_seen,offline_notified,internal)
VALUES('internal','local-0','',1,strftime('%s','now'),0,0,1);
