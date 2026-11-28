-- Migration: Allow 'expired' status in bookings table
-- Run this in the Supabase / InsForge SQL Editor

ALTER TABLE bookings DROP CONSTRAINT IF EXISTS bookings_status_check;
ALTER TABLE bookings ADD CONSTRAINT bookings_status_check
  CHECK (status IN ('upcoming', 'in_progress', 'completed', 'postponed', 'expired', 'cancelled'));

-- Update any past unattended bookings to 'expired'
UPDATE bookings
SET status = 'expired'
WHERE queue_date < CURRENT_DATE
  AND status NOT IN ('completed', 'cancelled');
