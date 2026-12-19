-- Phase 67: calculate attendance lateness and worked minutes from immutable Cairo schedule snapshots.
-- This migration is branch-only until separately reviewed and approved for Production.
-- It does not auto-finalize absences, deduct breaks, calculate overtime, or implement Leave Management.

ALTER TABLE public.attendance_schedule_days
  ADD COLUMN late_minutes integer NOT NULL DEFAULT 0
    CHECK (late_minutes >= 0),
  ADD COLUMN worked_minutes integer
    CHECK (worked_minutes IS NULL OR worked_minutes >= 0);

-- Allow only the trusted attendance synchronization trigger to update calculated fields.
-- The existing manager-facing path remains unchanged and snapshot fields stay immutable.
CREATE OR REPLACE FUNCTION private.prepare_attendance_schedule_day()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  assignment_row public.attendance_shift_assignments%ROWTYPE;
  shift_row public.attendance_shifts%ROWTYPE;
  local_weekday integer;
  actor_uid text;
BEGIN
  IF TG_OP = 'UPDATE'
     AND current_user = 'postgres'
     AND pg_catalog.current_setting('codex.internal_attendance_schedule_sync', true) = 'on' THEN
    IF NEW.employee_uid IS DISTINCT FROM OLD.employee_uid
       OR NEW.assignment_id IS DISTINCT FROM OLD.assignment_id
       OR NEW.shift_id IS DISTINCT FROM OLD.shift_id
       OR NEW.work_date IS DISTINCT FROM OLD.work_date
       OR NEW.scheduled_start_at IS DISTINCT FROM OLD.scheduled_start_at
       OR NEW.scheduled_end_at IS DISTINCT FROM OLD.scheduled_end_at
       OR NEW.grace_minutes IS DISTINCT FROM OLD.grace_minutes THEN
      RAISE EXCEPTION 'Schedule snapshot fields are immutable'
        USING ERRCODE = '42501';
    END IF;

    IF NEW.status NOT IN ('present', 'late') THEN
      RAISE EXCEPTION 'Internal attendance sync may only set present or late'
        USING ERRCODE = '42501';
    END IF;

    NEW.updated_at := pg_catalog.now();
    RETURN NEW;
  END IF;

  IF NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('attendance.manage') THEN
    RAISE EXCEPTION 'Attendance management permission is required to create or update schedule days'
      USING ERRCODE = '42501';
  END IF;

  actor_uid := private.current_firebase_uid();
  IF actor_uid IS NULL THEN
    RAISE EXCEPTION 'An active CODEX user is required'
      USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT' THEN
    SELECT *
      INTO assignment_row
      FROM public.attendance_shift_assignments
     WHERE id = NEW.assignment_id
       AND employee_uid = NEW.employee_uid
       AND NEW.work_date >= effective_from
       AND (effective_to IS NULL OR NEW.work_date <= effective_to);

    IF NOT FOUND THEN
      RAISE EXCEPTION 'No matching employee shift assignment exists for this work date'
        USING ERRCODE = '23503';
    END IF;

    SELECT *
      INTO shift_row
      FROM public.attendance_shifts
     WHERE id = assignment_row.shift_id
       AND is_active;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'The assigned shift is not active'
        USING ERRCODE = '23503';
    END IF;

    local_weekday := extract(isodow FROM NEW.work_date)::integer;
    NEW.shift_id := shift_row.id;

    IF NOT (local_weekday::smallint = ANY(shift_row.working_days)) THEN
      RAISE EXCEPTION 'The selected work date is not a scheduled working day'
        USING ERRCODE = '22023';
    END IF;

    NEW.scheduled_start_at :=
      ((NEW.work_date + shift_row.start_time) AT TIME ZONE shift_row.timezone);
    NEW.scheduled_end_at :=
      ((NEW.work_date + shift_row.end_time) AT TIME ZONE shift_row.timezone);
    NEW.grace_minutes := shift_row.grace_minutes;
    NEW.status := 'scheduled';
    NEW.late_minutes := 0;
    NEW.worked_minutes := NULL;
    NEW.finalized_at := NULL;
    NEW.finalized_by_uid := NULL;
    NEW.created_by_uid := actor_uid;
    NEW.updated_by_uid := actor_uid;
    NEW.created_at := pg_catalog.now();
    NEW.updated_at := pg_catalog.now();
    RETURN NEW;
  END IF;

  IF NEW.employee_uid IS DISTINCT FROM OLD.employee_uid
     OR NEW.assignment_id IS DISTINCT FROM OLD.assignment_id
     OR NEW.shift_id IS DISTINCT FROM OLD.shift_id
     OR NEW.work_date IS DISTINCT FROM OLD.work_date
     OR NEW.scheduled_start_at IS DISTINCT FROM OLD.scheduled_start_at
     OR NEW.scheduled_end_at IS DISTINCT FROM OLD.scheduled_end_at
     OR NEW.grace_minutes IS DISTINCT FROM OLD.grace_minutes THEN
    RAISE EXCEPTION 'Schedule snapshot fields are immutable; create a new audited correction workflow'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.late_minutes IS DISTINCT FROM OLD.late_minutes
     OR NEW.worked_minutes IS DISTINCT FROM OLD.worked_minutes THEN
    RAISE EXCEPTION 'Calculated attendance metrics are server-managed'
      USING ERRCODE = '42501';
  END IF;

  IF OLD.status = 'absent_finalized' AND NEW.status IS DISTINCT FROM OLD.status THEN
    RAISE EXCEPTION 'Finalized absence is immutable; use a separately audited correction workflow'
      USING ERRCODE = '42501';
  END IF;

  IF OLD.status IN ('present', 'late') AND NEW.status IS DISTINCT FROM OLD.status THEN
    RAISE EXCEPTION 'Attendance-derived status cannot be changed manually'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.status IN ('present', 'late') AND NEW.status IS DISTINCT FROM OLD.status THEN
    RAISE EXCEPTION 'Present and late statuses are derived only from attendance records'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.status = 'absence_pending' AND OLD.status NOT IN ('scheduled', 'absence_pending') THEN
    RAISE EXCEPTION 'Only a scheduled day can be moved to pending absence'
      USING ERRCODE = '22023';
  END IF;

  IF NEW.status = 'absent_finalized' AND OLD.status IS DISTINCT FROM 'absence_pending' THEN
    RAISE EXCEPTION 'Absence must be reviewed as pending before final approval'
      USING ERRCODE = '22023';
  END IF;

  IF NEW.status IN ('absence_pending', 'absent_finalized')
     AND NULLIF(pg_catalog.btrim(NEW.notes), '') IS NULL THEN
    RAISE EXCEPTION 'An absence reason is required'
      USING ERRCODE = '22023';
  END IF;

  IF NEW.status IN ('absence_pending', 'absent_finalized')
     AND NEW.work_date >= (pg_catalog.now() AT TIME ZONE 'Africa/Cairo')::date THEN
    RAISE EXCEPTION 'A future or current work date cannot be finalized as absent'
      USING ERRCODE = '22023';
  END IF;

  IF NEW.status IN ('absence_pending', 'absent_finalized')
     AND EXISTS (
       SELECT 1
         FROM public.employee_attendance attendance
        WHERE attendance.employee_uid = NEW.employee_uid
          AND attendance.work_date = NEW.work_date
     ) THEN
    RAISE EXCEPTION 'Attendance exists for this employee and work date'
      USING ERRCODE = '22023';
  END IF;

  IF NEW.status = 'absent_finalized' AND OLD.status IS DISTINCT FROM 'absent_finalized' THEN
    NEW.finalized_at := pg_catalog.now();
    NEW.finalized_by_uid := actor_uid;
  ELSIF NEW.status IS DISTINCT FROM 'absent_finalized' THEN
    NEW.finalized_at := NULL;
    NEW.finalized_by_uid := NULL;
  END IF;

  NEW.updated_by_uid := actor_uid;
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION private.sync_attendance_schedule_metrics()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  target_employee_uid text;
  target_work_date date;
  check_in timestamptz;
  check_out timestamptz;
BEGIN
  IF TG_TABLE_NAME = 'employee_attendance' THEN
    target_employee_uid := NEW.employee_uid;
    target_work_date := NEW.work_date;
    check_in := NEW.check_in_at;
    check_out := NEW.check_out_at;
  ELSE
    target_employee_uid := NEW.employee_uid;
    target_work_date := NEW.work_date;
    SELECT attendance.check_in_at, attendance.check_out_at
      INTO check_in, check_out
      FROM public.employee_attendance attendance
     WHERE attendance.employee_uid = target_employee_uid
       AND attendance.work_date = target_work_date;
  END IF;

  IF check_in IS NULL THEN
    RETURN NEW;
  END IF;

  PERFORM pg_catalog.set_config('codex.internal_attendance_schedule_sync', 'on', true);

  UPDATE public.attendance_schedule_days schedule
     SET status = CASE
           WHEN check_in > schedule.scheduled_start_at
                + pg_catalog.make_interval(mins => schedule.grace_minutes)
             THEN 'late'
           ELSE 'present'
         END,
         late_minutes = GREATEST(
           0,
           FLOOR(extract(epoch FROM (
             check_in - (
               schedule.scheduled_start_at
               + pg_catalog.make_interval(mins => schedule.grace_minutes)
             )
           )) / 60)::integer
         ),
         worked_minutes = CASE
           WHEN check_out IS NOT NULL AND check_out > check_in
             THEN FLOOR(extract(epoch FROM (check_out - check_in)) / 60)::integer
           ELSE NULL
         END
   WHERE schedule.employee_uid = target_employee_uid
     AND schedule.work_date = target_work_date
     AND schedule.status NOT IN ('absent_finalized', 'excused', 'non_working_day');

  PERFORM pg_catalog.set_config('codex.internal_attendance_schedule_sync', 'off', true);
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.sync_attendance_schedule_metrics()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS employee_attendance_sync_schedule_metrics
  ON public.employee_attendance;
CREATE TRIGGER employee_attendance_sync_schedule_metrics
AFTER INSERT OR UPDATE OF check_in_at, check_out_at
ON public.employee_attendance
FOR EACH ROW
EXECUTE FUNCTION private.sync_attendance_schedule_metrics();

DROP TRIGGER IF EXISTS attendance_schedule_day_sync_existing_attendance
  ON public.attendance_schedule_days;
CREATE TRIGGER attendance_schedule_day_sync_existing_attendance
AFTER INSERT
ON public.attendance_schedule_days
FOR EACH ROW
EXECUTE FUNCTION private.sync_attendance_schedule_metrics();
