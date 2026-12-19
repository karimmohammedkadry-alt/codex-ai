-- Phase 67: server-side generation of immutable Cairo attendance schedule snapshots.
-- This migration is branch-only until separately reviewed and approved for Production.

CREATE OR REPLACE FUNCTION public.generate_attendance_schedule_days(
  p_assignment_id uuid,
  p_from date,
  p_to date
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  actor_uid text;
  assignment_row public.attendance_shift_assignments%ROWTYPE;
  shift_row public.attendance_shifts%ROWTYPE;
  inserted_count integer := 0;
BEGIN
  IF NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('attendance.manage') THEN
    RAISE EXCEPTION 'Attendance management permission is required'
      USING ERRCODE = '42501';
  END IF;

  actor_uid := private.current_firebase_uid();
  IF actor_uid IS NULL THEN
    RAISE EXCEPTION 'An active CODEX user is required'
      USING ERRCODE = '42501';
  END IF;

  IF p_assignment_id IS NULL OR p_from IS NULL OR p_to IS NULL
     OR p_to < p_from OR p_to - p_from > 90 THEN
    RAISE EXCEPTION 'A valid date range of at most 91 calendar days is required'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
    INTO assignment_row
    FROM public.attendance_shift_assignments
   WHERE id = p_assignment_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Shift assignment was not found'
      USING ERRCODE = 'P0002';
  END IF;

  IF p_from < assignment_row.effective_from
     OR (assignment_row.effective_to IS NOT NULL AND p_to > assignment_row.effective_to) THEN
    RAISE EXCEPTION 'Snapshot range must stay within the assignment effective dates'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
    INTO shift_row
    FROM public.attendance_shifts
   WHERE id = assignment_row.shift_id
     AND is_active;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'The assigned shift is not active'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.attendance_schedule_days (
    employee_uid,
    assignment_id,
    work_date
  )
  SELECT
    assignment_row.employee_uid,
    assignment_row.id,
    calendar_day::date
  FROM pg_catalog.generate_series(p_from, p_to, interval '1 day') AS calendar_day
  WHERE extract(isodow FROM calendar_day)::smallint = ANY(shift_row.working_days)
  ON CONFLICT (employee_uid, work_date) DO NOTHING;

  GET DIAGNOSTICS inserted_count = ROW_COUNT;
  RETURN inserted_count;
END;
$function$;

REVOKE ALL ON FUNCTION public.generate_attendance_schedule_days(uuid, date, date)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_attendance_schedule_days(uuid, date, date)
  TO authenticated;
