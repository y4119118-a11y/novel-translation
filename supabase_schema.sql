-- supabase_schema.sql
-- Init schema for Novel Translation (tables + functions + seed data)
-- Run via Supabase SQL editor or supabase CLI (p.sql)

-- Enable pgcrypto for gen_random_uuid()
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- Projects
CREATE TABLE IF NOT EXISTS projects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text UNIQUE,
  name text NOT NULL,
  description text,
  settings jsonb DEFAULT '{}'::jsonb,
  views bigint DEFAULT 0,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

-- Chapters
CREATE TABLE IF NOT EXISTS chapters (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid REFERENCES projects(id) ON DELETE CASCADE,
  title text,
  content_source text,
  content_translation text,
  is_public boolean DEFAULT false,
  order_index integer DEFAULT 0,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

-- Glossary
CREATE TABLE IF NOT EXISTS glossary_terms (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid REFERENCES projects(id) ON DELETE CASCADE,
  term text NOT NULL,
  definition text NOT NULL,
  created_at timestamptz DEFAULT now()
);

-- Translation jobs (lightweight queue)
CREATE TABLE IF NOT EXISTS translation_jobs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  chapter_id uuid REFERENCES chapters(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending', -- pending | processing | completed | failed | cancelled
  progress integer DEFAULT 0,
  result jsonb,
  attempts integer DEFAULT 0,
  last_error text,
  started_at timestamptz,
  completed_at timestamptz,
  next_run_at timestamptz,
  created_at timestamptz DEFAULT now()
);

-- Workspace members (simple)
CREATE TABLE IF NOT EXISTS workspace_members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid,
  user_id uuid,
  role text DEFAULT 'member',
  created_at timestamptz DEFAULT now()
);

-- Function: increment_project_view
CREATE OR REPLACE FUNCTION increment_project_view(p_project_id uuid)
RETURNS void LANGUAGE sql AS $$
  UPDATE projects SET views = views + 1, updated_at = now() WHERE id = p_project_id;
$$;

-- Trigger: auto-update updated_at
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

CREATE TRIGGER projects_set_updated_at BEFORE UPDATE ON projects
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER chapters_set_updated_at BEFORE UPDATE ON chapters
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Seed demo project + chapter
INSERT INTO projects (slug, name, description)
VALUES ('demo-novel', 'Demo Novel', 'Demo project for local testing')
ON CONFLICT (slug) DO NOTHING;

-- Link demo chapter
WITH p AS (SELECT id FROM projects WHERE slug = 'demo-novel' LIMIT 1)
INSERT INTO chapters (project_id, title, content_source, is_public)
SELECT p.id, 'Chapter 1', 'Đây là nội dung chương mẫu.', true FROM p
ON CONFLICT DO NOTHING;

-- Example glossary terms
WITH p AS (SELECT id FROM projects WHERE slug = 'demo-novel' LIMIT 1)
INSERT INTO glossary_terms (project_id, term, definition)
SELECT p.id, 'nhân vật', 'Một nhân vật trong truyện' FROM p
ON CONFLICT DO NOTHING;

-- Note for operators:
-- - Create a Storage bucket named 'covers' (public) for project images.
-- - If you use Supabase CLI, run `supabase db push` or execute this file in SQL Editor.

-- End of file
