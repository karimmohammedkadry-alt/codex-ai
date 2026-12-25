-- Attendance shift schema regression test.
-- Safe to run on a connected project: all fixtures are inside one transaction and rolled back.
-- Exercises the Owner management path and Member own-row visibility using synthetic identities.

BEGIN;

INSERT INTO public.app_users(firebase_uid, full_name, role, is_active)
VALUES
 ('15170000-0000-4000-8000-000000000001','Attendance Schema Test Owner','owner',true),
 ('15170000-0000-4000-8000-000000000002','Attendance Schema Test Member','member',true)
ON CONFLICT (firebase_uid) DO UPDATE
SET role=EXCLUDED.role, is_active=true, full_name=EXCLUDED.full_name;

SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"15170000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

INSERT INTO public.attendance_shifts(
  name,start_time,end_time,working_days,grace_minutes,created_by_uid
)
VALUES (
  'Regression Shift 1517','09:00','17:00',
  ARRAY[1,2,3,4,5]::smallint[],10,
  '15170000-0000-4000-8000-000000000001'
);

INSERT INTO public.attendance_shift_assignments(
  employee_uid,shift_id,effective_from,effective_to,created_by_uid
)
SELECT
  '15170000-0000-4000-8000-000000000002',
  id,'2026-12-15',NULL,
  '15170000-0000-4000-8000-000000000001'
FROM public.attendance_shifts
WHERE name='Regression Shift 1517';

DO $test$
DECLARE
  v_shift uuid;
  v_assignment uuid;
  v_count integer;
BEGIN
  SELECT id INTO v_shift
    FROM public.attendance_shifts
   WHERE name='Regression Shift 1517';

  SELECT id INTO v_assignment
    FROM public.attendance_shift_assignments
   WHERE employee_uid='15170000-0000-4000-8000-000000000002'
     AND shift_id=v_shift;

  BEGIN
    INSERT INTO public.attendance_shift_assignments(
      employee_uid,shift_id,effective_from,effective_to,created_by_uid
    )
    VALUES (
      '15170000-0000-4000-8000-000000000002',
      v_shift,'2026-12-20',NULL,
      '15170000-0000-4000-8000-000000000001'
    );
    RAISE EXCEPTION 'Overlapping shift assignment unexpectedly succeeded';
  EXCEPTION WHEN SQLSTATE '23P01' THEN
    NULL;
  END;

  INSERT INTO public.attendance_schedule_days(
    employee_uid,assignment_id,shift_id,work_date,
    scheduled_start_at,scheduled_end_at,grace_minutes,created_by_uid
  )
  VALUES (
    '15170000-0000-4000-8000-000000000002',
    v_assignment,v_shift,'2026-12-16',
    pg_catalog.now(),pg_catalog.now()+interval '1 hour',0,
    '15170000-0000-4000-8000-000000000001'
  );

  SELECT count(*) INTO v_count
    FROM public.attendance_schedule_days
   WHERE employee_uid='15170000-0000-4000-8000-000000000002'
     AND work_date='2026-12-16'
     AND grace_minutes=10
     AND scheduled_start_at =
       ('2026-12-16 09:00:00'::timestamp AT TIME ZONE 'Africa/Cairo')
     AND scheduled_end_at =
       ('2026-12-16 17:00:00'::timestamp AT TIME ZONE 'Africa/Cairo')
     AND status='scheduled';

  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Schedule snapshot did not copy shift rules';
  END IF;
END;
$test$;

SELECT pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"15170000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);

DO $member_test$
DECLARE
  n integer;
BEGIN
  SELECT count(*) INTO n
    FROM public.attendance_shift_assignments
   WHERE employee_uid='15170000-0000-4000-8000-000000000002';
  IF n <> 1 THEN
    RAISE EXCEPTION 'Member cannot read own shift assignment';
  END IF;

  SELECT count(*) INTO n
    FROM public.attendance_shifts
   WHERE name='Regression Shift 1517';
  IF n <> 1 THEN
    RAISE EXCEPTION 'Member cannot read assigned shift';
  END IF;

  SELECT count(*) INTO n
    FROM public.attendance_schedule_days
   WHERE employee_uid='15170000-0000-4000-8000-000000000002';
  IF n <> 1 THEN
    RAISE EXCEPTION 'Member cannot read own schedule snapshot';
  END IF;

  BEGIN
    INSERT INTO public.attendance_shifts(
      name,start_time,end_time,created_by_uid
    )
    VALUES (
      'Forbidden Member Shift','09:00','17:00',
      '15170000-0000-4000-8000-000000000002'
    );
    RAISE EXCEPTION 'Member unexpectedly created a shift';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$member_test$;

ROLLBACK;
