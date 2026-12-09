CREATE TABLE provider_accounts(
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  provider TEXT NOT NULL,
  access_token_enc TEXT NOT NULL,
  refresh_token_enc TEXT NOT NULL,
  expires_at INTEGER NOT NULL DEFAULT 0,
  scope TEXT NOT NULL DEFAULT '',
  external_id TEXT NOT NULL DEFAULT '',
  external_title TEXT NOT NULL DEFAULT '',
  connected_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);
CREATE INDEX provider_accounts_user_provider
  ON provider_accounts(user_id, provider, connected_at);
CREATE UNIQUE INDEX provider_accounts_external_unique
  ON provider_accounts(user_id, provider, external_id)
  WHERE external_id <> '';

INSERT INTO provider_accounts(
  id,user_id,provider,access_token_enc,refresh_token_enc,expires_at,scope,
  external_id,external_title,connected_at,updated_at
)
SELECT
  'youtube-' || user_id || '-' || channel_id,
  user_id,
  'youtube',
  access_token_enc,
  refresh_token_enc,
  expires_at,
  scope,
  channel_id,
  channel_title,
  connected_at,
  updated_at
FROM youtube_connections;

ALTER TABLE youtube_uploads
  ADD COLUMN account_id TEXT NOT NULL DEFAULT '';
UPDATE youtube_uploads
  SET account_id='youtube-' || user_id || '-' || (
    SELECT channel_id FROM youtube_connections
    WHERE youtube_connections.user_id=youtube_uploads.user_id
  )
  WHERE EXISTS(
    SELECT 1 FROM youtube_connections
    WHERE youtube_connections.user_id=youtube_uploads.user_id
  );
DROP TABLE youtube_connections;
CREATE INDEX youtube_uploads_account
  ON youtube_uploads(account_id);
