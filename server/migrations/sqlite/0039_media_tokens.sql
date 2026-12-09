CREATE TABLE media_tokens(
  token_hash TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  project_id TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL
);
CREATE INDEX media_tokens_project ON media_tokens(project_id);
CREATE INDEX media_tokens_expires ON media_tokens(expires_at);
