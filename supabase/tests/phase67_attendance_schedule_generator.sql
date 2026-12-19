-- Phase 67 attendance schedule generator regression test.
-- Run only against an isolated/disposable Supabase database after applying
-- 20261219180000_phase67_generate_attendance_schedule_days.sql.
-- Never run this fixture against Production. All rows are rolled back.

BEGIN;

CREATE TEMP TABLE phase67_test_dates ON COMMIT DROP AS
SELECT pg_catalog.date_trunc(
  'week',
  (pg_catalog.now() AT TIME ZONE 'Africa/Cairo') + interval '7 days'
)::date AS start_date;

INSERT INTO public.app_users (firebase_uid, full_name, role, is_active)
VALUES
  ('16700000-0000-4000-8000-000000000001', 'Phase 67 Test Owner', 'owner', true),
  ('16700000-0000-4000-8000-000000000002', 'Phase 67 Test Member', 'member', true),
  ('16700000-0000-4000-8000-000000000005', 'Phase 67 Test Admin', 'admin', true),
  ('16700000-0000-4000-8000-000000000006', 'Phase 67 Disabled Member', 'member', false)
ON CONFLICT (firebase_uid) DO UPDATE
SET full_name = EXCLUDED.full_name, role = EXCLUDED.role, is_active = true;

INSERT INTO public.attendance_shifts (
  id, name, start_time, end_time, working_days, grace_minutes, created_by_uid
)
VALUES (
  '16700000-0000-4000-8000-000000000010',
  'Phase 67 Regression Weekday Shift',
  '09:00', '17:00', ARRAY[1,2,3,4,5]::smallint[], 15,
  '16700000-0000-4000-8000-000000000001'
);

INSERT INTO public.attendance_shift_assignments (
  id, employee_uid, shift_id, effective_from, effective_to, created_by_uid
)
VALUES (
  '16700000-0000-4000-8000-000000000020',
  '16700000-0000-4000-8000-000000000002',
  '16700000-0000-4000-8000-000000000010',
  (SELECT start_date FROM phase67_test_dates), (SELECT start_date + 6 FROM phase67_test_dates),
  '16700000-0000-4000-8000-000000000001'
);

INSERT INTO public.attendance_shift_assignments (
  id, employee_uid, shift_id, effective_from, effective_to, created_by_uid
)
VALUES
  ('16700000-0000-4000-8000-000000000025', '16700000-0000-4000-8000-000000000005',
   '16700000-0000-4000-8000-000000000010', (SELECT start_date FROM phase67_test_dates), (SELECT start_date + 6 FROM phase67_test_dates),
   '16700000-0000-4000-8000-000000000001'),
  ('16700000-0000-4000-8000-000000000026', '16700000-0000-4000-8000-000000000006',
   '16700000-0000-4000-8000-000000000010', (SELECT start_date FROM phase67_test_dates), (SELECT start_date + 6 FROM phase67_test_dates),
   '16700000-0000-4000-8000-000000000001');

SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"16700000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

DO $owner_generation$
DECLARE
  first_count integer;
  second_count integer;
  close_count integer;
  saved_count integer;
BEGIN
  IF public.codex_cairo_business_date()
     <> (pg_catalog.now() AT TIME ZONE 'Africa/Cairo')::date THEN
    RAISE EXCEPTION 'Cairo business-date RPC did not return the server business date';
  END IF;

  first_count := public.generate_attendance_schedule_days(
    '16700000-0000-4000-8000-000000000020',
    (SELECT start_date FROM phase67_test_dates),
    (SELECT start_date + 6 FROM phase67_test_dates)
  );
  IF first_count <> 5 THEN
    RAISE EXCEPTION 'Expected 5 weekdays generated; received %', first_count;
  END IF;

  second_count := public.generate_attendance_schedule_days(
    '16700000-0000-4000-8000-000000000020',
    (SELECT start_date FROM phase67_test_dates),
    (SELECT start_date + 6 FROM phase67_test_dates)
  );
  IF second_count <> 0 THEN
    RAISE EXCEPTION 'Generator must be idempotent; second run inserted % rows', second_count;
  END IF;

  SELECT count(*) INTO saved_count
    FROM public.attendance_schedule_days
   WHERE assignment_id = '16700000-0000-4000-8000-000000000020'
     AND status = 'scheduled'
     AND grace_minutes = 15;
  IF saved_count <> 5 THEN
    RAISE EXCEPTION 'Expected 5 immutable scheduled snapshots; found %', saved_count;
  END IF;

  close_count := public.close_attendance_shift_assignment(
    '16700000-0000-4000-8000-000000000020',
    (SELECT start_date + 2 FROM phase67_test_dates)
  );
  IF close_count <> 2 THEN
    RAISE EXCEPTION 'Expected 2 future snapshots removed after assignment closure; found %', close_count;
  END IF;

  SELECT count(*) INTO saved_count
    FROM public.attendance_schedule_days
   WHERE assignment_id = '16700000-0000-4000-8000-000000000020';
  IF saved_count <> 3 THEN
    RAISE EXCEPTION 'Expected only 3 schedule snapshots through the new end date; found %', saved_count;
  END IF;

  BEGIN
    PERFORM public.generate_attendance_schedule_days(
      '16700000-0000-4000-8000-000000000020',
      (SELECT start_date - 1 FROM phase67_test_dates),
      (SELECT start_date + 6 FROM phase67_test_dates)
    );
    RAISE EXCEPTION 'Out-of-assignment date range unexpectedly succeeded';
  EXCEPTION WHEN invalid_parameter_value THEN
    NULL;
  END;

  BEGIN
    PERFORM public.generate_attendance_schedule_days(
      '16700000-0000-4000-8000-000000000020',
      (SELECT start_date FROM phase67_test_dates),
      (SELECT start_date + 6 FROM phase67_test_dates)
    );
    RAISE EXCEPTION 'Generator exceeded the closed assignment end date';
  EXCEPTION WHEN invalid_parameter_value THEN
    NULL;
  END;

  SELECT pg_catalog.set_config(
    'request.jwt.claims',
    '{"sub":"16700000-0000-4000-8000-000000000002","role":"authenticated"}',
    true
  );

  BEGIN
    PERFORM public.generate_attendance_schedule_days(
      '16700000-0000-4000-8000-000000000020',
      (SELECT start_date FROM phase67_test_dates),
      (SELECT start_date + 6 FROM phase67_test_dates)
    );
    RAISE EXCEPTION 'Member unexpectedly generated team schedule snapshots';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  SELECT pg_catalog.set_config(
    'request.jwt.claims',
    '{"sub":"16700000-0000-4000-8000-000000000005","role":"authenticated"}',
    true
  );
  IF public.generate_attendance_schedule_days(
    '16700000-0000-4000-8000-000000000025',
    (SELECT start_date FROM phase67_test_dates),
    (SELECT start_date + 6 FROM phase67_test_dates)
  ) <> 5 THEN
    RAISE EXCEPTION 'Admin should be allowed to generate their team's schedule';
  END IF;

  SELECT pg_catalog.set_config(
    'request.jwt.claims',
    '{"sub":"16700000-0000-4000-8000-000000000006","role":"authenticated"}',
    true
  );
  BEGIN
    PERFORM public.generate_attendance_schedule_days(
      '16700000-0000-4000-8000-000000000026',
      (SELECT start_date FROM phase67_test_dates),
      (SELECT start_date + 6 FROM phase67_test_dates)
    );
    RAISE EXCEPTION 'Disabled account unexpectedly generated schedule snapshots';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$owner_generation$;

ROLLBACK;
