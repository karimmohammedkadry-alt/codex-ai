-- Prevent employees from fabricating or backdating their own check-in rows.
-- Managers with attendance.manage retain the existing correction/import workflow.
-- This complements guard_employee_attendance_self_update(), which already limits
-- self-service updates to a single check-out near server time.

CREATE OR REPLACE FUNCTION public.guard_employee_attendance_self_insert()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  actor_uid text;
  server_now timestamptz := pg_catalog.now();
  cairo_today date := (pg_catalog.now() AT TIME ZONE 'Africa/Cairo')::date;
BEGIN
  IF NOT private.is_active_codex_account() THEN
    RAISE EXCEPTION 'An active CODEX account is required to register attendance'
      USING ERRCODE = '42501';
  END IF;

  IF private.has_codex_permission('attendance.manage') THEN
    NEW.created_at := server_now;
    NEW.updated_at := server_now;
    RETURN NEW;
  END IF;

  actor_uid := private.current_firebase_uid();

  IF actor_uid IS NULL
     OR auth.uid() IS NULL
     OR NEW.employee_uid IS DISTINCT FROM actor_uid
     OR NEW.created_by_uid IS DISTINCT FROM actor_uid THEN
    RAISE EXCEPTION 'Employees may only register their own attendance'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.work_date IS DISTINCT FROM cairo_today THEN
    RAISE EXCEPTION 'Self check-in must use the current Africa/Cairo work date'
      USING ERRCODE = '22023';
  END IF;

  IF NEW.check_in_at < server_now - interval '5 minutes'
     OR NEW.check_in_at > server_now + interval '1 minute' THEN
    RAISE EXCEPTION 'Check-in time must be close to the current server time'
      USING ERRCODE = '22023';
  END IF;

  IF NEW.check_out_at IS NOT NULL
     OR NEW.status IS DISTINCT FROM 'present'
     OR NEW.source IS DISTINCT FROM 'self'
     OR NEW.notes IS NOT NULL THEN
    RAISE EXCEPTION 'Self check-in cannot set check-out, status, source, or manager notes'
      USING ERRCODE = '42501';
  END IF;

  -- Timestamps are server-authored; do not accept client-provided audit times.
  NEW.created_at := server_now;
  NEW.updated_at := server_now;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS employee_attendance_guard_self_insert
  ON public.employee_attendance;
CREATE TRIGGER employee_attendance_guard_self_insert
BEFORE INSERT ON public.employee_attendance
FOR EACH ROW
EXECUTE FUNCTION public.guard_employee_attendance_self_insert();
