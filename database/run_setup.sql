-- Combined schema + seed for TokenX InsForge backend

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
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  city TEXT DEFAULT 'Raipur',
  address TEXT,
  is_active BOOLEAN DEFAULT true,
  is_verified BOOLEAN DEFAULT false,
  rating NUMERIC(3,2) DEFAULT 0.0,
  queue_code TEXT,
  current_token INT DEFAULT 0,
  estimated_wait_minutes INT DEFAULT 0,
  tokens_available BOOLEAN DEFAULT true,
  logo_url TEXT,
  created_at TIMESTAMPTZ DEFAULT now()
);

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
ALTER TABLE providers ADD COLUMN IF NOT EXISTS logo_url TEXT;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS phone TEXT;
ALTER TABLE providers ADD COLUMN IF NOT EXISTS bio TEXT;

CREATE TABLE IF NOT EXISTS bookings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id UUID NOT NULL REFERENCES providers(id) ON DELETE CASCADE,
  customer_id UUID REFERENCES profiles(id),
  service TEXT,
  status TEXT DEFAULT 'upcoming' CHECK (status IN ('upcoming','in_progress','completed','cancelled','postponed')),
  token_number INT,
  token_display TEXT,
  queue_date DATE DEFAULT CURRENT_DATE,
  scheduled_time TIMESTAMPTZ,
  notes TEXT,
  fee_paid NUMERIC DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT now()
);

ALTER TABLE bookings ADD COLUMN IF NOT EXISTS token_display TEXT;
ALTER TABLE bookings ADD COLUMN IF NOT EXISTS queue_date DATE DEFAULT CURRENT_DATE;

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

ALTER TABLE reviews ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Allow public read access on reviews" ON reviews;
CREATE POLICY "Allow public read access on reviews" ON reviews FOR SELECT USING (true);
DROP POLICY IF EXISTS "Allow insert access on reviews" ON reviews;
CREATE POLICY "Allow insert access on reviews" ON reviews FOR INSERT WITH CHECK (true);
DROP POLICY IF EXISTS "Allow update access on reviews" ON reviews;
CREATE POLICY "Allow update access on reviews" ON reviews FOR UPDATE USING (true);
DROP POLICY IF EXISTS "Allow delete access on reviews" ON reviews;
CREATE POLICY "Allow delete access on reviews" ON reviews FOR DELETE USING (true);

CREATE OR REPLACE FUNCTION allocate_token(
  p_provider_id UUID,
  p_customer_id UUID,
  p_service TEXT,
  p_queue_date DATE DEFAULT CURRENT_DATE,
  p_notes TEXT DEFAULT NULL
)
RETURNS TABLE(booking_id UUID, token_number INT, token_display TEXT, queue_code TEXT)
LANGUAGE plpgsql
AS $$
DECLARE
  v_queue_code TEXT;
  v_token_number INT;
  v_booking_id UUID;
  v_token_display TEXT;
BEGIN
  SELECT p.queue_code INTO v_queue_code FROM providers p WHERE p.id = p_provider_id FOR UPDATE;
  SELECT COALESCE(MAX(b.token_number), 0) + 1 INTO v_token_number
  FROM bookings b WHERE b.provider_id = p_provider_id AND b.queue_date = p_queue_date;
  v_token_display := COALESCE(v_queue_code, 'TK') || '-' || LPAD(v_token_number::TEXT, 3, '0');
  INSERT INTO bookings (provider_id, customer_id, service, status, token_number, token_display, queue_date, notes)
  VALUES (p_provider_id, p_customer_id, p_service, 'upcoming', v_token_number, v_token_display, p_queue_date, p_notes)
  RETURNING id INTO v_booking_id;
  RETURN QUERY SELECT v_booking_id, v_token_number, v_token_display, v_queue_code;
END;
$$;

-- Seed profiles
INSERT INTO profiles (id, full_name, phone, email, role, city)
VALUES ('00000000-0000-0000-0000-000000000001', 'Manas Sharma', '+919876543210', 'manas@tokenx.app', 'customer', 'Raipur')
ON CONFLICT (id) DO NOTHING;

INSERT INTO profiles (id, full_name, phone, email, role, city)
VALUES ('00000000-0000-0000-0000-000000000002', 'Dr. Rajesh Verma', '+919123456789', 'drrajesh@tokenx.app', 'individual_provider', 'Raipur')
ON CONFLICT (id) DO NOTHING;

-- Seed providers
INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('11111111-1111-1111-1111-111111111111','00000000-0000-0000-0000-000000000002','AIIMS Raipur','Hospital','[{"name":"OPD Consultation","fee":0},{"name":"Specialist Consult","fee":500}]',0,'aiims.raipur@upi',true,true,21.2231,81.6297,'Raipur','G.E. Road, Tatibandh, Raipur, Chhattisgarh 492099',true,true,4.8,'AR',47,35,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('22222222-2222-2222-2222-222222222222','00000000-0000-0000-0000-000000000002','Ram Krishna Care Hospital','Hospital','[{"name":"General Surgery","fee":1000},{"name":"Cardiology","fee":800}]',800,'rkcare@upi',true,true,21.2433,81.6503,'Raipur','Pachpedi Naka, Raipur, Chhattisgarh 492001',true,true,4.5,'RK',12,10,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('11111111-1111-1111-1111-111111111112','00000000-0000-0000-0000-000000000002','Dr. Rajesh Verma Clinic','Clinic','[{"name":"General Consultation","fee":500},{"name":"Follow-up Visit","fee":300}]',500,'drrajesh@upi',true,false,21.2614,81.6196,'Raipur','Shankar Nagar, Raipur, Chhattisgarh 492007',true,true,4.9,'DR',5,20,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('33333333-3333-3333-3333-333333333333','00000000-0000-0000-0000-000000000002','City Diagnostics Labs','Diagnostic Lab','[{"name":"Blood Test","fee":200},{"name":"X-Ray","fee":400}]',200,'citydiag@upi',true,true,21.2514,81.6470,'Raipur','Telibandha, Raipur, Chhattisgarh 492001',true,true,4.3,'CD',8,15,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('44444444-4444-4444-4444-444444444444','00000000-0000-0000-0000-000000000002','Shri Ram Electricals','Electrician','[{"name":"Wiring Repair","fee":300},{"name":"Fan Installation","fee":200}]',300,'shriramelectrical@upi',false,false,21.2556,81.6324,'Raipur','Mowa, Raipur, Chhattisgarh 492007',true,true,4.6,'SR',0,0,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('55555555-5555-5555-5555-555555555555','00000000-0000-0000-0000-000000000002','Prasad Plumbing Services','Plumber','[{"name":"Pipe Repair","fee":250},{"name":"Tap Fix","fee":150}]',250,'prasadplumbing@upi',true,false,21.2389,81.6412,'Raipur','New Rajendra Nagar, Raipur, Chhattisgarh 492001',true,false,4.2,'PP',3,25,true)
ON CONFLICT (id) DO NOTHING;
