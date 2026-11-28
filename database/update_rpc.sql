CREATE OR REPLACE FUNCTION allocate_token(
  p_provider_id UUID,
  p_customer_id UUID,
  p_service      TEXT,
  p_notes        TEXT DEFAULT 'Paid via UPI',
  p_queue_date   DATE DEFAULT CURRENT_DATE
)
RETURNS TABLE (
  booking_id    UUID,
  token_number  INT,
  token_display TEXT,
  queue_code    TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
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

  -- Insert the booking (using fee_paid)
  INSERT INTO bookings (
    provider_id, customer_id, token_number, token_display,
    queue_date, service, status, notes
  )
  VALUES (
    p_provider_id, p_customer_id, v_next_seq, v_token_disp,
    p_queue_date, p_service, 'upcoming', COALESCE(p_notes, 'Paid via UPI')
  )
  RETURNING id INTO v_booking_id;

  RETURN QUERY SELECT v_booking_id, v_next_seq, v_token_disp, v_queue_code;
END;
$$;
