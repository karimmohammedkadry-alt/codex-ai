-- Use PostgreSQL server time as the authoritative self-service attendance timestamp.
-- Keep manager correction/import behavior unchanged.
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

  IF NEW.check_out_at IS NOT NULL
     OR NEW.status IS DISTINCT FROM 'present'
     OR NEW.source IS DISTINCT FROM 'self'
     OR NEW.notes IS NOT NULL THEN
    RAISE EXCEPTION 'Self check-in cannot set check-out, status, source, or manager notes'
      USING ERRCODE = '42501';
  END IF;

  -- Ignore device clock values; the database is authoritative.
  NEW.check_in_at := server_now;
  NEW.created_at := server_now;
  NEW.updated_at := server_now;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.guard_employee_attendance_self_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO ''
AS $function$
BEGIN
  IF private.has_codex_permission('attendance.manage') THEN
    NEW.updated_at := pg_catalog.now();
    RETURN NEW;
  END IF;

  IF auth.uid() IS NULL OR OLD.employee_uid <> auth.uid()::text THEN
    RAISE EXCEPTION 'You may only update your own attendance record';
  END IF;

  IF (NEW.id, NEW.employee_uid, NEW.work_date, NEW.check_in_at, NEW.status, NEW.source, NEW.notes, NEW.created_by_uid, NEW.created_at)
     IS DISTINCT FROM
     (OLD.id, OLD.employee_uid, OLD.work_date, OLD.check_in_at, OLD.status, OLD.source, OLD.notes, OLD.created_by_uid, OLD.created_at) THEN
    RAISE EXCEPTION 'Employees may only register check-out time';
  END IF;

  IF OLD.check_out_at IS NOT NULL OR NEW.check_out_at IS NULL THEN
    RAISE EXCEPTION 'Attendance check-out can only be recorded once';
  END IF;

  -- A non-null value signals the check-out action; its client timestamp is ignored.
  NEW.check_out_at := pg_catalog.now();
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$function$;
