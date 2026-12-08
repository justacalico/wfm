ALTER TABLE youtube_uploads
  ADD COLUMN show_on_wfm INTEGER NOT NULL DEFAULT 0;
CREATE INDEX youtube_uploads_wfm
  ON youtube_uploads(show_on_wfm, status, finished_at DESC);
