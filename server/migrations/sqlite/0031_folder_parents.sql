ALTER TABLE folders ADD COLUMN parent_id TEXT NOT NULL DEFAULT '';
CREATE INDEX folders_parent ON folders(parent_id);
