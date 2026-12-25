-- Static regression assertions for attendance assignment lifecycle hardening.
-- Requires the migration to be applied in an isolated database before execution.
DO $$
DECLARE
  generate_definition text;
  close_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.generate_attendance_schedule_days(uuid,date,date)'::regprocedure
  ) INTO generate_definition;

  SELECT pg_get_functiondef(
    'public.close_attendance_shift_assignment(uuid,date)'::regprocedure
  ) INTO close_definition;

  IF position('FOR UPDATE' IN upper(generate_definition)) = 0 THEN
    RAISE EXCEPTION 'Schedule generation must lock its assignment row';
  END IF;

  IF position('FOR SHARE' IN upper(generate_definition)) = 0 THEN
    RAISE EXCEPTION 'Schedule generation must lock the active shift row';
  END IF;

  IF position('existing.assignment_id IS DISTINCT FROM assignment_row.id' IN generate_definition) = 0 THEN
    RAISE EXCEPTION 'Schedule generation must reject conflicting snapshots from another assignment';
  END IF;

  IF position('attendance.work_date <= assignment_row.effective_to' IN close_definition) = 0 THEN
    RAISE EXCEPTION 'Assignment closure must scope attendance checks to the assignment end date';
  END IF;

  IF position('FOR UPDATE' IN upper(close_definition)) = 0 THEN
    RAISE EXCEPTION 'Assignment closure must lock its assignment row';
  END IF;
END;
$$;
