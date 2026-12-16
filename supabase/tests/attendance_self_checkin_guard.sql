-- Behavioral regression checks for employee self check-in hardening.
-- Run while authenticated as an active non-manager employee in a non-Production
-- test project. Every attempted INSERT is expected to fail and is rolled back
-- by its exception subtransaction; this script creates no attendance records.

BEGIN;

DO $test$
DECLARE
  actor_uid text := private.current_firebase_uid();
  today_cairo date := (pg_catalog.now() AT TIME ZONE 'Africa/Cairo')::date;
BEGIN
  IF actor_uid IS NULL OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Run this test as an authenticated active CODEX employee';
  END IF;

  IF private.has_codex_permission('attendance.manage') THEN
    RAISE EXCEPTION 'Run this test as a non-manager employee to test self-service restrictions';
  END IF;

  -- Backdated work date must be rejected.
  BEGIN
    INSERT INTO public.employee_attendance (
      employee_uid, work_date, check_in_at, status, source, created_by_uid
    ) VALUES (
      actor_uid, today_cairo - 1, pg_catalog.now(), 'present', 'self', actor_uid
    );
    RAISE EXCEPTION 'Backdated self check-in unexpectedly succeeded';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  -- Client-supplied future timestamp must be rejected.
  BEGIN
    INSERT INTO public.employee_attendance (
      employee_uid, work_date, check_in_at, status, source, created_by_uid
    ) VALUES (
      actor_uid, today_cairo, pg_catalog.now() + interval '1 hour',
      'present', 'self', actor_uid
    );
    RAISE EXCEPTION 'Future self check-in unexpectedly succeeded';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  -- Self-service cannot mark the employee late/absent or attach manager notes.
  BEGIN
    INSERT INTO public.employee_attendance (
      employee_uid, work_date, check_in_at, status, source, notes, created_by_uid
    ) VALUES (
      actor_uid, today_cairo, pg_catalog.now(), 'late', 'self',
      'forged manager note', actor_uid
    );
    RAISE EXCEPTION 'Self check-in with forged status/notes unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  -- Self-service cannot create a completed attendance row in one request.
  BEGIN
    INSERT INTO public.employee_attendance (
      employee_uid, work_date, check_in_at, check_out_at,
      status, source, created_by_uid
    ) VALUES (
      actor_uid, today_cairo, pg_catalog.now(), pg_catalog.now(),
      'present', 'self', actor_uid
    );
    RAISE EXCEPTION 'Self check-in with check-out unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$test$;

ROLLBACK;
