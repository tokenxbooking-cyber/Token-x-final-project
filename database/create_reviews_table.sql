-- ============================================================================
-- TokenX Supabase Migration: Reviews & Ratings Table
-- ============================================================================
-- Run this in your Supabase Dashboard -> SQL Editor (https://supabase.com/dashboard/project/dswwboenmqplhyodyzjy/sql)
-- to enable permanent multi-device customer reviews for provider businesses.
-- ============================================================================

CREATE TABLE IF NOT EXISTS reviews (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id UUID NOT NULL REFERENCES providers(id) ON DELETE CASCADE,
  customer_id UUID REFERENCES profiles(id) ON DELETE SET NULL,
  customer_name TEXT DEFAULT 'Verified Customer',
  rating NUMERIC(2,1) NOT NULL CHECK (rating >= 1 AND rating <= 5),
  comment TEXT,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- Index for fast lookup by provider
CREATE INDEX IF NOT EXISTS idx_reviews_provider_id ON reviews(provider_id);
CREATE INDEX IF NOT EXISTS idx_reviews_created_at ON reviews(created_at DESC);

-- Enable Row Level Security
ALTER TABLE reviews ENABLE ROW LEVEL SECURITY;

-- Allow public read access on reviews
DROP POLICY IF EXISTS "Allow public read access on reviews" ON reviews;
CREATE POLICY "Allow public read access on reviews"
  ON reviews FOR SELECT
  USING (true);

-- Allow inserting reviews
DROP POLICY IF EXISTS "Allow insert access on reviews" ON reviews;
CREATE POLICY "Allow insert access on reviews"
  ON reviews FOR INSERT
  WITH CHECK (true);

-- Allow updating reviews
DROP POLICY IF EXISTS "Allow update access on reviews" ON reviews;
CREATE POLICY "Allow update access on reviews"
  ON reviews FOR UPDATE
  USING (true);

-- Allow deleting reviews
DROP POLICY IF EXISTS "Allow delete access on reviews" ON reviews;
CREATE POLICY "Allow delete access on reviews"
  ON reviews FOR DELETE
  USING (true);
