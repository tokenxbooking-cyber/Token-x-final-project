-- ============================================================================
-- TokenX Supabase Migration: Notifications Table
-- ============================================================================
-- Run this in your Supabase Dashboard -> SQL Editor (https://supabase.com/dashboard/project/dswwboenmqplhyodyzjy/sql)
-- to enable multi-device notifications for Customers and Providers.
-- ============================================================================

CREATE TABLE IF NOT EXISTS notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  type TEXT NOT NULL DEFAULT 'System', -- 'Queue', 'Booking', 'Payment', 'System'
  is_read BOOLEAN NOT NULL DEFAULT false,
  metadata JSONB DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- Index for fast user notification lookups
CREATE INDEX IF NOT EXISTS idx_notifications_user_id ON notifications(user_id);
CREATE INDEX IF NOT EXISTS idx_notifications_created_at ON notifications(created_at DESC);

-- Enable Row Level Security
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

-- Allow read access
DROP POLICY IF EXISTS "Allow all read notifications" ON notifications;
CREATE POLICY "Allow all read notifications"
  ON notifications FOR SELECT
  USING (true);

-- Allow insert access
DROP POLICY IF EXISTS "Allow all insert notifications" ON notifications;
CREATE POLICY "Allow all insert notifications"
  ON notifications FOR INSERT
  WITH CHECK (true);

-- Allow update access (mark as read)
DROP POLICY IF EXISTS "Allow all update notifications" ON notifications;
CREATE POLICY "Allow all update notifications"
  ON notifications FOR UPDATE
  USING (true);

-- Allow delete access
DROP POLICY IF EXISTS "Allow all delete notifications" ON notifications;
CREATE POLICY "Allow all delete notifications"
  ON notifications FOR DELETE
  USING (true);
