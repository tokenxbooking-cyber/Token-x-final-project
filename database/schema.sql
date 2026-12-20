-- TokenX Database Schema for InsForge
-- Run this in full to set up / migrate all tables.
-- All ALTER ... ADD COLUMN IF NOT EXISTS statements are idempotent.

-- ─────────────────────────────────────────────────────────────────────────────
-- 1. Profiles
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS profiles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  full_name TEXT,
  phone TEXT UNIQUE,
  email TEXT,
  role TEXT CHECK (role IN ('customer','individual_provider','business_admin')),
  city TEXT,
  upi_id TEXT,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- ─────────────────────────────────────────────────────────────────────────────
-- 2. Providers
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS providers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID REFERENCES profiles(id) ON DELETE CASCADE,
  business_name TEXT NOT NULL,
  category TEXT,
  services JSONB DEFAULT '[]'::jsonb,
  fee NUMERIC DEFAULT 0,
  working_hours JSONB DEFAULT '{}'::jsonb,
  is_open BOOLEAN DEFAULT false,
  upi_id TEXT,
  is_business BOOLEAN DEFAULT false,
  -- ─── Map / location fields ─────────────────────────────────────────────────
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  city TEXT DEFAULT 'Raipur',
  address TEXT,
  -- ─── Status & quality fields ───────────────────────────────────────────────
  is_active BOOLEAN DEFAULT true,
  is_verified BOOLEAN DEFAULT false,
  rating NUMERIC(3,2) DEFAULT 0.0,
  -- ─── Queue fields ──────────────────────────────────────────────────────────
  queue_code TEXT,                        -- e.g. 'DR', 'PT', 'SA' — stable prefix
  current_token INT DEFAULT 0,            -- kept for legacy, unused by new system
  estimated_wait_minutes INT DEFAULT 0,
  tokens_available BOOLEAN DEFAULT true,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- Migration: add queue_code if upgrading an existing database
ALTER TABLE providers ADD COLUMN IF NOT EXISTS queue_code TEXT;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS latitude DOUBLE PRECISION;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS longitude DOUBLE PRECISION;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS city TEXT DEFAULT 'Raipur';
ALTER TABLE providers ADD COLUMN IF NOT EXISTS address TEXT;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS is_active BOOLEAN DEFAULT true;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS is_verified BOOLEAN DEFAULT false;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS rating NUMERIC(3,2) DEFAULT 0.0;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS current_token INT DEFAULT 0;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS estimated_wait_minutes INT DEFAULT 0;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS tokens_available BOOLEAN DEFAULT true;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS phone TEXT;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS logo_url TEXT;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS bio TEXT;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS owner_name TEXT;


-- ─────────────────────────────────────────────────────────────────────────────
-- 3. Staff
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS staff (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id UUID REFERENCES providers(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  role TEXT,
  is_online BOOLEAN DEFAULT true,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- ─────────────────────────────────────────────────────────────────────────────
-- 4. Bookings / Tokens  (PRIMARY QUEUE SOURCE OF TRUTH)
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS bookings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id UUID NOT NULL REFERENCES providers(id) ON DELETE CASCADE,
  customer_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  staff_id UUID REFERENCES staff(id),

  -- Token fields
  token_number   INT NOT NULL,                        -- numeric sequence per provider per day
  token_display  TEXT,                                -- e.g. 'DR-007'  (generated on insert)
  queue_date     DATE NOT NULL DEFAULT CURRENT_DATE,  -- resets sequence each calendar day

  service TEXT,
  status TEXT DEFAULT 'upcoming'
    CHECK (status IN ('upcoming','in_progress','completed','postponed','expired','cancelled')),
  scheduled_at TIMESTAMPTZ,
  amount_paid NUMERIC DEFAULT 0,
  checked_in_at TIMESTAMPTZ,
  completed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT now(),

  -- Uniqueness: one token_number per provider per queue day
  UNIQUE (provider_id, queue_date, token_number)
);

-- Migration: add new columns to existing databases
ALTER TABLE bookings ADD COLUMN IF NOT EXISTS token_display TEXT;
ALTER TABLE bookings ADD COLUMN IF NOT EXISTS queue_date DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE bookings ADD COLUMN IF NOT EXISTS checked_in_at TIMESTAMPTZ;
ALTER TABLE bookings ADD COLUMN IF NOT EXISTS completed_at TIMESTAMPTZ;

-- Update status CHECK to include 'cancelled' (safe on Postgres 12+)
ALTER TABLE bookings DROP CONSTRAINT IF EXISTS bookings_status_check;
ALTER TABLE bookings ADD CONSTRAINT bookings_status_check
  CHECK (status IN ('upcoming','in_progress','completed','postponed','expired','cancelled'));

-- Unique index (if table already existed without it)
CREATE UNIQUE INDEX IF NOT EXISTS bookings_provider_date_token_uniq
  ON bookings (provider_id, queue_date, token_number);

-- ─────────────────────────────────────────────────────────────────────────────
-- 5. Payment Splits
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS payment_splits (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id UUID REFERENCES bookings(id) ON DELETE CASCADE,
  total_amount NUMERIC NOT NULL,
  platform_fee NUMERIC NOT NULL,
  provider_payout NUMERIC NOT NULL,
  settled BOOLEAN DEFAULT false,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- ─────────────────────────────────────────────────────────────────────────────
-- 6. Reviews & Ratings
-- ─────────────────────────────────────────────────────────────────────────────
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

CREATE INDEX IF NOT EXISTS idx_reviews_provider_id ON reviews(provider_id);
CREATE INDEX IF NOT EXISTS idx_reviews_created_at ON reviews(created_at DESC);

-- ─────────────────────────────────────────────────────────────────────────────
-- 7. Enable RLS
-- ─────────────────────────────────────────────────────────────────────────────
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE providers ENABLE ROW LEVEL SECURITY;
ALTER TABLE staff ENABLE ROW LEVEL SECURITY;
ALTER TABLE bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE payment_splits ENABLE ROW LEVEL SECURITY;
ALTER TABLE reviews ENABLE ROW LEVEL SECURITY;

-- ─────────────────────────────────────────────────────────────────────────────
-- 7. RLS Policies
-- ─────────────────────────────────────────────────────────────────────────────

-- Profiles
DROP POLICY IF EXISTS "Users can view all profiles" ON profiles;
DROP POLICY IF EXISTS "Users can insert their own profile" ON profiles;
DROP POLICY IF EXISTS "Users can update their own profile" ON profiles;
CREATE POLICY "Users can view all profiles" ON profiles FOR SELECT USING (true);
CREATE POLICY "Users can insert their own profile" ON profiles FOR INSERT WITH CHECK (auth.uid() = id);
CREATE POLICY "Users can update their own profile" ON profiles FOR UPDATE USING (auth.uid() = id);

-- Providers
DROP POLICY IF EXISTS "Anyone can view providers" ON providers;
DROP POLICY IF EXISTS "Provider owner can insert" ON providers;
DROP POLICY IF EXISTS "Provider owner can update" ON providers;
CREATE POLICY "Anyone can view providers" ON providers FOR SELECT USING (true);
CREATE POLICY "Provider owner can insert" ON providers FOR INSERT WITH CHECK (auth.uid() = profile_id);
CREATE POLICY "Provider owner can update" ON providers FOR UPDATE USING (auth.uid() = profile_id);

-- Staff
DROP POLICY IF EXISTS "Anyone can view staff" ON staff;
DROP POLICY IF EXISTS "Owner can manage staff" ON staff;
CREATE POLICY "Anyone can view staff" ON staff FOR SELECT USING (true);
CREATE POLICY "Owner can manage staff" ON staff FOR ALL USING (
  provider_id IN (SELECT id FROM providers WHERE profile_id = auth.uid())
);

-- Bookings: customers see their own; providers see their queue
DROP POLICY IF EXISTS "Customer and Provider can view bookings" ON bookings;
DROP POLICY IF EXISTS "Customer can insert booking" ON bookings;
DROP POLICY IF EXISTS "Provider can update booking" ON bookings;
DROP POLICY IF EXISTS "Customer can cancel booking" ON bookings;

CREATE POLICY "Customer and Provider can view bookings" ON bookings FOR SELECT
  USING (
    customer_id = auth.uid()
    OR provider_id IN (SELECT id FROM providers WHERE profile_id = auth.uid())
  );

CREATE POLICY "Customer can insert booking" ON bookings FOR INSERT
  WITH CHECK (customer_id = auth.uid());

CREATE POLICY "Provider can update booking status" ON bookings FOR UPDATE
  USING (provider_id IN (SELECT id FROM providers WHERE profile_id = auth.uid()));

-- Customers can cancel their own upcoming bookings
CREATE POLICY "Customer can cancel own booking" ON bookings FOR UPDATE
  USING (customer_id = auth.uid() AND status IN ('upcoming'));

-- Payment Splits
DROP POLICY IF EXISTS "Customer and Provider can view splits" ON payment_splits;
DROP POLICY IF EXISTS "Customer can insert split on booking" ON payment_splits;
CREATE POLICY "Customer and Provider can view splits" ON payment_splits FOR SELECT
  USING (
    booking_id IN (
      SELECT id FROM bookings
      WHERE customer_id = auth.uid()
         OR provider_id IN (SELECT id FROM providers WHERE profile_id = auth.uid())
    )
  );
CREATE POLICY "Customer can insert split on booking" ON payment_splits FOR INSERT
  WITH CHECK (
    booking_id IN (SELECT id FROM bookings WHERE customer_id = auth.uid())
  );

-- Reviews
DROP POLICY IF EXISTS "Allow public read access on reviews" ON reviews;
CREATE POLICY "Allow public read access on reviews" ON reviews FOR SELECT USING (true);
DROP POLICY IF EXISTS "Allow insert access on reviews" ON reviews;
CREATE POLICY "Allow insert access on reviews" ON reviews FOR INSERT WITH CHECK (true);
DROP POLICY IF EXISTS "Allow update access on reviews" ON reviews;
CREATE POLICY "Allow update access on reviews" ON reviews FOR UPDATE USING (true);
DROP POLICY IF EXISTS "Allow delete access on reviews" ON reviews;
CREATE POLICY "Allow delete access on reviews" ON reviews FOR DELETE USING (true);

-- ─────────────────────────────────────────────────────────────────────────────
-- 8. Provider Locations (Real-time GPS Tracking)
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS provider_locations (
  provider_id UUID PRIMARY KEY REFERENCES providers(id) ON DELETE CASCADE,
  latitude DOUBLE PRECISION NOT NULL,
  longitude DOUBLE PRECISION NOT NULL,
  heading DOUBLE PRECISION,
  speed DOUBLE PRECISION,
  accuracy DOUBLE PRECISION,
  is_online BOOLEAN DEFAULT true,
  updated_at TIMESTAMPTZ DEFAULT now()
);

ALTER TABLE provider_locations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Provider owner can insert location" ON provider_locations;
DROP POLICY IF EXISTS "Provider owner can update location" ON provider_locations;
DROP POLICY IF EXISTS "Customer can view active tracking location" ON provider_locations;

CREATE POLICY "Provider owner can insert location"
  ON provider_locations FOR INSERT
  WITH CHECK (provider_id IN (SELECT id FROM providers WHERE profile_id = auth.uid()));

CREATE POLICY "Provider owner can update location"
  ON provider_locations FOR UPDATE
  USING (provider_id IN (SELECT id FROM providers WHERE profile_id = auth.uid()));

CREATE POLICY "Customer can view active tracking location"
  ON provider_locations FOR SELECT
  USING (
    auth.uid() IN (
      SELECT customer_id FROM bookings
      WHERE provider_id = provider_locations.provider_id
        AND status IN ('upcoming', 'in_progress')
    )
    OR provider_id IN (SELECT id FROM providers WHERE profile_id = auth.uid())
  );

-- ─────────────────────────────────────────────────────────────────────────────
-- 9. Atomic Token Allocation Function
--    Guarantees no two simultaneous inserts get the same token_number.
--    Called by the Flutter app via: POST /rest/v1/rpc/allocate_token
-- ─────────────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION allocate_token(
  p_provider_id UUID,
  p_customer_id UUID,
  p_service      TEXT,
  p_amount_paid  NUMERIC,
  p_queue_date   DATE DEFAULT CURRENT_DATE
)
RETURNS TABLE (
  booking_id    UUID,
  token_number  INT,
  token_display TEXT,
  queue_code    TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
  v_next_seq    INT;
  v_queue_code  TEXT;
  v_token_disp  TEXT;
  v_booking_id  UUID;
BEGIN
  -- 1. Lock this provider's row to serialize concurrent token requests for the same provider
  PERFORM 1 FROM providers WHERE id = p_provider_id FOR UPDATE;

  -- 2. Safely calculate the next token for this provider's daily queue
  SELECT COALESCE(MAX(b.token_number), 0) + 1
    INTO v_next_seq
    FROM bookings b
   WHERE b.provider_id = p_provider_id
     AND b.queue_date  = p_queue_date;

  -- Get the provider's queue_code
  SELECT p.queue_code INTO v_queue_code
    FROM providers p
   WHERE p.id = p_provider_id;

  IF v_queue_code IS NULL OR v_queue_code = '' THEN
    v_queue_code := 'TK';        -- fallback if not set
  END IF;

  -- Build display token e.g. DR-007
  v_token_disp := v_queue_code || '-' || LPAD(v_next_seq::TEXT, 3, '0');

  -- Insert the booking
  INSERT INTO bookings (
    provider_id, customer_id, token_number, token_display,
    queue_date, service, amount_paid, status
  )
  VALUES (
    p_provider_id, p_customer_id, v_next_seq, v_token_disp,
    p_queue_date, p_service, p_amount_paid, 'upcoming'
  )
  RETURNING id INTO v_booking_id;

  RETURN QUERY SELECT v_booking_id, v_next_seq, v_token_disp, v_queue_code;
END;
$$;

-- ─────────────────────────────────────────────────────────────────────────────
-- 10. Queue Code Generation Helper
--     Generate a unique 2-letter code for a new provider.
--     Called once at provider profile setup.
-- ─────────────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION generate_queue_code(p_business_name TEXT)
RETURNS TEXT
LANGUAGE plpgsql
AS $$
DECLARE
  v_base    TEXT;
  v_code    TEXT;
  v_exists  BOOLEAN;
  v_suffix  INT := 0;
  v_words   TEXT[];
BEGIN
  -- Split name into words, take first letter of each of the first 2 words
  v_words := string_to_array(upper(trim(p_business_name)), ' ');
  IF array_length(v_words, 1) >= 2 THEN
    v_base := substr(v_words[1], 1, 1) || substr(v_words[2], 1, 1);
  ELSE
    v_base := substr(v_words[1], 1, 2);
  END IF;
  v_base := regexp_replace(v_base, '[^A-Z]', '', 'g');
  IF length(v_base) < 2 THEN v_base := 'TK'; END IF;

  v_code := v_base;
  LOOP
    SELECT EXISTS (
      SELECT 1 FROM providers WHERE queue_code = v_code
    ) INTO v_exists;
    EXIT WHEN NOT v_exists;
    v_suffix := v_suffix + 1;
    v_code := v_base || v_suffix::TEXT;
  END LOOP;

  RETURN v_code;
END;
$$;
