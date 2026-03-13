-- ============================================================
-- Phase 2 — Supabase Database Foundation
-- Run this entire script in the Supabase SQL Editor (one shot)
-- ============================================================

-- 2.2  Enable extensions
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ============================================================
-- 2.3  Profiles table
-- ============================================================
CREATE TABLE profiles (
  id               uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
  email            text UNIQUE NOT NULL,
  resume_json      jsonb,
  voice_answers    jsonb,
  master_embedding vector(768),
  created_at       timestamptz DEFAULT now(),
  updated_at       timestamptz DEFAULT now()
);

-- ============================================================
-- 2.4  Jobs Raw table
-- ============================================================
CREATE TABLE jobs_raw (
  id           uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
  title        text NOT NULL,
  company      text NOT NULL,
  location     text NOT NULL,
  description  text,
  source_url   text,
  source_board text,
  scraped_at   timestamptz DEFAULT now(),
  status       text DEFAULT 'unprocessed',
  CONSTRAINT   jobs_raw_unique UNIQUE (title, company, location)
);

-- ============================================================
-- 2.5  Jobs Qualified table
-- ============================================================
CREATE TABLE jobs_qualified (
  id                   uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
  job_id               uuid REFERENCES jobs_raw(id) ON DELETE CASCADE,
  match_score          integer,
  justification        text,
  matched_skills       text[],
  contact_name         text,
  contact_title        text,
  contact_email        text,
  email_subject        text,
  email_draft          text,
  tailored_resume_json jsonb,
  sent_at              timestamptz
);

-- ============================================================
-- 2.6  Row-Level Security
-- ============================================================

-- profiles
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own profile"
  ON profiles FOR SELECT
  USING (auth.uid() = id);

CREATE POLICY "Users can insert own profile"
  ON profiles FOR INSERT
  WITH CHECK (auth.uid() = id);

CREATE POLICY "Users can update own profile"
  ON profiles FOR UPDATE
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- jobs_raw  (single-user app: allow all ops for any authenticated user)
ALTER TABLE jobs_raw ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Authenticated users can view jobs"
  ON jobs_raw FOR SELECT
  USING (auth.role() = 'authenticated');

CREATE POLICY "Authenticated users can insert jobs"
  ON jobs_raw FOR INSERT
  WITH CHECK (auth.role() = 'authenticated');

CREATE POLICY "Authenticated users can update jobs"
  ON jobs_raw FOR UPDATE
  USING (auth.role() = 'authenticated')
  WITH CHECK (auth.role() = 'authenticated');

-- jobs_qualified  (single-user: allow all ops for any authenticated user)
ALTER TABLE jobs_qualified ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Authenticated users can view qualified jobs"
  ON jobs_qualified FOR SELECT
  USING (auth.role() = 'authenticated');

CREATE POLICY "Authenticated users can insert qualified jobs"
  ON jobs_qualified FOR INSERT
  WITH CHECK (auth.role() = 'authenticated');

CREATE POLICY "Authenticated users can update qualified jobs"
  ON jobs_qualified FOR UPDATE
  USING (auth.role() = 'authenticated')
  WITH CHECK (auth.role() = 'authenticated');

-- ============================================================
-- 2.7  pgvector index (IVFFlat cosine similarity)
-- ============================================================
CREATE INDEX ON profiles
  USING ivfflat (master_embedding vector_cosine_ops)
  WITH (lists = 100);
