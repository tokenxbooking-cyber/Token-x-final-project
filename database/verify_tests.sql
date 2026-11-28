-- Test 1: Token Generation
SELECT * FROM allocate_token(
  '11111111-1111-1111-1111-111111111111', 
  '00000000-0000-0000-0000-000000000001', 
  'Test 1', 0, '2026-09-19'
);
SELECT * FROM allocate_token(
  '11111111-1111-1111-1111-111111111111', 
  '00000000-0000-0000-0000-000000000001', 
  'Test 2', 0, '2026-09-19'
);

-- Test 2: Provider Isolation
SELECT * FROM allocate_token(
  '11111111-1111-1111-1111-111111111112', 
  '00000000-0000-0000-0000-000000000001', 
  'Test 3', 0, '2026-09-19'
);

-- Test 3: Daily Reset
SELECT * FROM allocate_token(
  '11111111-1111-1111-1111-111111111111', 
  '00000000-0000-0000-0000-000000000001', 
  'Test 4', 0, '2026-09-20'
);

SELECT id, provider_id, customer_id, token_number, token_display, queue_date, status 
FROM bookings 
ORDER BY created_at ASC;
