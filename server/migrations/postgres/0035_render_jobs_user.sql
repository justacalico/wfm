CREATE INDEX IF NOT EXISTS render_jobs_user_created
  ON render_jobs(user_id, created_at DESC);
