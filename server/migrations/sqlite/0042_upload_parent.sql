ALTER TABLE youtube_uploads
  ADD COLUMN parent_id TEXT NOT NULL DEFAULT '';
CREATE INDEX youtube_uploads_parent
  ON youtube_uploads(parent_id);
