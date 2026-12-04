ALTER TABLE render_nodes ADD COLUMN internal INTEGER NOT NULL DEFAULT 0;
INSERT INTO render_nodes(id,name,token_hash,disabled,created_at,last_seen,offline_notified,internal)
VALUES('internal','local-0','',1,EXTRACT(EPOCH FROM now())::BIGINT,0,0,1)
ON CONFLICT(id) DO NOTHING;
