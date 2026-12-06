CREATE TABLE cas_objects(
  hash TEXT PRIMARY KEY,
  size BIGINT NOT NULL,
  refs INTEGER NOT NULL DEFAULT 0,
  pins INTEGER NOT NULL DEFAULT 0,
  state TEXT NOT NULL DEFAULT 'missing',
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL
);

CREATE TABLE project_files(
  project_id TEXT NOT NULL,
  path TEXT NOT NULL,
  hash TEXT NOT NULL,
  size BIGINT NOT NULL,
  modified BIGINT NOT NULL,
  rev TEXT NOT NULL,
  PRIMARY KEY(project_id, path)
);
CREATE INDEX project_files_hash ON project_files(hash);

CREATE TABLE cas_proxies(
  original_hash TEXT PRIMARY KEY,
  proxy_hash TEXT NOT NULL,
  size BIGINT NOT NULL,
  created_at BIGINT NOT NULL
);

CREATE TABLE cas_migrated(
  project_id TEXT PRIMARY KEY,
  done_at BIGINT NOT NULL
);
