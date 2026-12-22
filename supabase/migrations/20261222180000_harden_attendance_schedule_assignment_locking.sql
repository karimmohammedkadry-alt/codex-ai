-- Stage 3: serialize schedule generation against assignment closure and
-- constrain closure checks to the assignment being closed.
-- Development branch only; no Production migration is performed here.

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

  -- Serialize with close_attendance_shift_assignment(), which takes the same
  -- row lock before shortening the assignment or deleting future snapshots.
  SELECT *
    INTO assignment_row
    FROM public.attendance_shift_assignments
   WHERE id = p_assignment_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Shift assignment was not found'
      USING ERRCODE = 'P0002';
  END IF;

  IF p_from < assignment_row.effective_from
     OR (assignment_row.effective_to IS NOT NULL AND p_to > assignment_row.effective_to) THEN
    RAISE EXCEPTION 'Snapshot range must stay within the assignment effective dates'
      USING ERRCODE = '22023';
  END IF;

  -- Prevent a concurrent shift deactivation/edit while its schedule is copied.
  SELECT *
    INTO shift_row
    FROM public.attendance_shifts
   WHERE id = assignment_row.shift_id
     AND is_active
   FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'The assigned shift is not active'
      USING ERRCODE = '22023';
  END IF;

  -- A conflicting snapshot from another assignment must never be silently
  -- accepted by ON CONFLICT DO NOTHING; it indicates stale/corrupt scheduling.
  IF EXISTS (
    SELECT 1
      FROM public.attendance_schedule_days existing
     WHERE existing.employee_uid = assignment_row.employee_uid
       AND existing.work_date BETWEEN p_from AND p_to
       AND existing.assignment_id IS DISTINCT FROM assignment_row.id
  ) THEN
    RAISE EXCEPTION 'A schedule snapshot for another assignment already exists in this range'
      USING ERRCODE = '23505';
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
  FROM pg_catalog.generate_series(p_from, p_to, interval '1 day') AS generated(calendar_day)
  WHERE extract(isodow FROM calendar_day)::smallint = ANY(shift_row.working_days)
  ON CONFLICT (employee_uid, work_date) DO NOTHING;

  GET DIAGNOSTICS inserted_count = ROW_COUNT;
  RETURN inserted_count;
END;
$function$;

CREATE OR REPLACE FUNCTION public.close_attendance_shift_assignment(
  p_assignment_id uuid,
  p_effective_to date
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  actor_uid text;
  assignment_row public.attendance_shift_assignments%ROWTYPE;
  removed_count integer := 0;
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

  SELECT *
    INTO assignment_row
    FROM public.attendance_shift_assignments
   WHERE id = p_assignment_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Shift assignment was not found'
      USING ERRCODE = 'P0002';
  END IF;

  IF p_effective_to IS NULL
     OR p_effective_to < assignment_row.effective_from
     OR (assignment_row.effective_to IS NOT NULL
         AND p_effective_to > assignment_row.effective_to) THEN
    RAISE EXCEPTION 'The new end date must be within the existing assignment period'
      USING ERRCODE = '22023';
  END IF;

  -- Only attendance that falls inside this assignment can block its closure.
  -- A later assignment for the same employee must not prevent closing this one.
  IF EXISTS (
    SELECT 1
      FROM public.employee_attendance attendance
     WHERE attendance.employee_uid = assignment_row.employee_uid
       AND attendance.work_date > p_effective_to
       AND (assignment_row.effective_to IS NULL
            OR attendance.work_date <= assignment_row.effective_to)
  ) THEN
    RAISE EXCEPTION 'Attendance exists after the requested assignment end date'
      USING ERRCODE = '23514';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM public.attendance_schedule_days schedule
     WHERE schedule.assignment_id = assignment_row.id
       AND schedule.work_date > p_effective_to
       AND schedule.work_date < (pg_catalog.now() AT TIME ZONE 'Africa/Cairo')::date
       AND schedule.status = 'scheduled'
  ) THEN
    RAISE EXCEPTION 'Past scheduled days must be reviewed before closing the assignment'
      USING ERRCODE = '23514';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM public.attendance_schedule_days schedule
     WHERE schedule.assignment_id = assignment_row.id
       AND schedule.work_date > p_effective_to
       AND schedule.status <> 'scheduled'
  ) THEN
    RAISE EXCEPTION 'Reviewed or attended schedule days exist after the requested end date'
      USING ERRCODE = '23514';
  END IF;

  DELETE FROM public.attendance_schedule_days schedule
   WHERE schedule.assignment_id = assignment_row.id
     AND schedule.work_date > p_effective_to
     AND schedule.work_date >= (pg_catalog.now() AT TIME ZONE 'Africa/Cairo')::date
     AND schedule.status = 'scheduled';

  GET DIAGNOSTICS removed_count = ROW_COUNT;

  UPDATE public.attendance_shift_assignments
     SET effective_to = p_effective_to,
         updated_by_uid = actor_uid,
         updated_at = pg_catalog.now()
   WHERE id = assignment_row.id;

  RETURN removed_count;
END;
$function$;

REVOKE ALL ON FUNCTION public.close_attendance_shift_assignment(uuid, date)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.close_attendance_shift_assignment(uuid, date)
  TO authenticated;

REVOKE ALL ON FUNCTION public.generate_attendance_schedule_days(uuid, date, date)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_attendance_schedule_days(uuid, date, date)
  TO authenticated;
