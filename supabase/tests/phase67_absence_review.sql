-- Phase 67 absence-review regression test.
-- Run only in an isolated/disposable Supabase database after applying both
-- Phase 67 attendance migrations. Never run against Production.
-- All synthetic rows are rolled back.

BEGIN;

INSERT INTO public.app_users (firebase_uid, full_name, role, is_active)
VALUES
  ('16720000-0000-4000-8000-000000000001', 'Phase 67 Absence Owner', 'owner', true),
  ('16720000-0000-4000-8000-000000000002', 'Phase 67 Absence Member', 'member', true)
ON CONFLICT (firebase_uid) DO UPDATE
SET full_name = EXCLUDED.full_name, role = EXCLUDED.role, is_active = true;

INSERT INTO public.attendance_shifts (
  id, name, start_time, end_time, working_days, grace_minutes, created_by_uid
)
VALUES (
  '16720000-0000-4000-8000-000000000010',
  'Phase 67 Absence Weekday Shift',
  '09:00', '17:00', ARRAY[1,2,3,4,5]::smallint[], 15,
  '16720000-0000-4000-8000-000000000001'
);

INSERT INTO public.attendance_shift_assignments (
  id, employee_uid, shift_id, effective_from, effective_to, created_by_uid
)
VALUES (
  '16720000-0000-4000-8000-000000000020',
  '16720000-0000-4000-8000-000000000002',
  '16720000-0000-4000-8000-000000000010',
  DATE '2026-12-14', DATE '2026-12-18',
  '16720000-0000-4000-8000-000000000001'
);

SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"16720000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

SELECT public.generate_attendance_schedule_days(
  '16720000-0000-4000-8000-000000000020',
  DATE '2026-12-14',
  DATE '2026-12-18'
);

UPDATE public.attendance_schedule_days
   SET status = 'absence_pending',
       notes = 'Regression test: absence reason',
       updated_by_uid = '16720000-0000-4000-8000-000000000001'
 WHERE employee_uid = '16720000-0000-4000-8000-000000000002'
   AND work_date = DATE '2026-12-14';

UPDATE public.attendance_schedule_days
   SET status = 'absent_finalized',
       updated_by_uid = '16720000-0000-4000-8000-000000000001'
 WHERE employee_uid = '16720000-0000-4000-8000-000000000002'
   AND work_date = DATE '2026-12-14';

DO $absence_finalization$
DECLARE
  finalized_at_value timestamptz;
  finalized_by_value text;
BEGIN
  SELECT finalized_at, finalized_by_uid
    INTO finalized_at_value, finalized_by_value
    FROM public.attendance_schedule_days
   WHERE employee_uid = '16720000-0000-4000-8000-000000000002'
     AND work_date = DATE '2026-12-14';

  IF finalized_at_value IS NULL
     OR finalized_by_value <> '16720000-0000-4000-8000-000000000001' THEN
    RAISE EXCEPTION 'Final absence must record the actor and timestamp';
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM public.audit_logs audit
     WHERE audit.actor_uid = '16720000-0000-4000-8000-000000000001'
       AND audit.action = 'update'
       AND audit.entity_type = 'attendance_schedule_days'
       AND audit.entity_id = (
         SELECT id::text
           FROM public.attendance_schedule_days
          WHERE employee_uid = '16720000-0000-4000-8000-000000000002'
            AND work_date = DATE '2026-12-14'
       )
       AND audit.after_data->>'status' = 'absent_finalized'
  ) THEN
    RAISE EXCEPTION 'Absence approval must be recorded in the CODEX audit log';
  END IF;

  BEGIN
    UPDATE public.attendance_schedule_days
       SET status = 'scheduled'
     WHERE employee_uid = '16720000-0000-4000-8000-000000000002'
       AND work_date = DATE '2026-12-14';
    RAISE EXCEPTION 'Finalized absence unexpectedly changed';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$absence_finalization$;

-- A real attendance event must win over a manager's absence action.
INSERT INTO public.employee_attendance (
  employee_uid, work_date, check_in_at, status, source, created_by_uid
)
VALUES (
  '16720000-0000-4000-8000-000000000002',
  DATE '2026-12-15',
  TIMESTAMPTZ '2026-12-15 07:00:00+00',
  'present', 'manual',
  '16720000-0000-4000-8000-000000000001'
);

DO $attendance_wins$
BEGIN
  BEGIN
    UPDATE public.attendance_schedule_days
       SET status = 'absence_pending',
           notes = 'Must be rejected because attendance exists'
     WHERE employee_uid = '16720000-0000-4000-8000-000000000002'
       AND work_date = DATE '2026-12-15';
    RAISE EXCEPTION 'Attendance-backed day unexpectedly became pending absence';
  EXCEPTION WHEN insufficient_privilege OR invalid_parameter_value THEN
    NULL;
  END;

  BEGIN
    UPDATE public.attendance_schedule_days
       SET status = 'absence_pending',
           notes = '   '
     WHERE employee_uid = '16720000-0000-4000-8000-000000000002'
       AND work_date = DATE '2026-12-16';
    RAISE EXCEPTION 'Absence without a reason unexpectedly succeeded';
  EXCEPTION WHEN invalid_parameter_value THEN
    NULL;
  END;
END
$attendance_wins$;

ROLLBACK;
