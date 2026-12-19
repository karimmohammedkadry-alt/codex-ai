-- Phase 67 attendance metrics regression test.
-- Run only in an isolated/disposable Supabase project after applying both
-- Phase 67 attendance migrations. Never run against Production.
-- All synthetic rows are rolled back.

BEGIN;

INSERT INTO public.app_users (firebase_uid, full_name, role, is_active)
VALUES
  ('16710000-0000-4000-8000-000000000001', 'Phase 67 Metrics Owner', 'owner', true),
  ('16710000-0000-4000-8000-000000000002', 'Phase 67 Metrics Member', 'member', true)
ON CONFLICT (firebase_uid) DO UPDATE
SET full_name = EXCLUDED.full_name, role = EXCLUDED.role, is_active = true;

INSERT INTO public.attendance_shifts (
  id, name, start_time, end_time, working_days, grace_minutes, created_by_uid
)
VALUES (
  '16710000-0000-4000-8000-000000000010',
  'Phase 67 Metrics Weekday Shift',
  '09:00', '17:00', ARRAY[1,2,3,4,5]::smallint[], 15,
  '16710000-0000-4000-8000-000000000001'
);

INSERT INTO public.attendance_shift_assignments (
  id, employee_uid, shift_id, effective_from, effective_to, created_by_uid
)
VALUES (
  '16710000-0000-4000-8000-000000000020',
  '16710000-0000-4000-8000-000000000002',
  '16710000-0000-4000-8000-000000000010',
  DATE '2027-01-04', DATE '2027-01-10',
  '16710000-0000-4000-8000-000000000001'
);

SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"16710000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

-- Attendance is deliberately inserted before its daily snapshot to verify backfill-on-snapshot.
INSERT INTO public.employee_attendance (
  employee_uid, work_date, check_in_at, check_out_at, status, source, created_by_uid
)
VALUES (
  '16710000-0000-4000-8000-000000000002',
  DATE '2027-01-04',
  TIMESTAMPTZ '2027-01-04 07:30:00+00',
  TIMESTAMPTZ '2027-01-04 15:30:00+00',
  'present', 'manual',
  '16710000-0000-4000-8000-000000000001'
);

SELECT public.generate_attendance_schedule_days(
  '16710000-0000-4000-8000-000000000020',
  DATE '2027-01-04',
  DATE '2027-01-10'
);

DO $metrics$
DECLARE
  saved_status text;
  saved_late integer;
  saved_worked integer;
BEGIN
  SELECT status, late_minutes, worked_minutes
    INTO saved_status, saved_late, saved_worked
    FROM public.attendance_schedule_days
   WHERE employee_uid = '16710000-0000-4000-8000-000000000002'
     AND work_date = DATE '2027-01-04';

  IF saved_status <> 'late' OR saved_late <> 15 OR saved_worked <> 480 THEN
    RAISE EXCEPTION 'Expected late/15/480; found %/%/%',
      saved_status, saved_late, saved_worked;
  END IF;

  BEGIN
    UPDATE public.attendance_schedule_days
       SET late_minutes = 999
     WHERE employee_uid = '16710000-0000-4000-8000-000000000002'
       AND work_date = DATE '2027-01-04';
    RAISE EXCEPTION 'Client unexpectedly edited server-calculated lateness';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$metrics$;

ROLLBACK;
