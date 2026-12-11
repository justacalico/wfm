ALTER TABLE youtube_uploads
  ADD COLUMN thumbnail_mime TEXT NOT NULL DEFAULT '';
ALTER TABLE youtube_uploads
  ADD COLUMN thumbnail_size INTEGER NOT NULL DEFAULT 0;
