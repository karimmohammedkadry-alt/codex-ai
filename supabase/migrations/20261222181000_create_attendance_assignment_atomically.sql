-- Make assignment creation and initial schedule generation one transaction.
-- Development branch only; this migration has not been applied to Production.

CREATE OR REPLACE FUNCTION public.create_attendance_shift_assignment(
  p_employee_uid text,
  p_shift_id uuid,
  p_effective_from date,
  p_schedule_to date
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  actor_uid text;
  new_assignment_id uuid;
  generated_count integer;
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

  IF p_employee_uid IS NULL OR p_shift_id IS NULL
     OR p_effective_from IS NULL OR p_schedule_to IS NULL
     OR p_schedule_to < p_effective_from
     OR p_schedule_to - p_effective_from > 90 THEN
    RAISE EXCEPTION 'A valid assignment and schedule range of at most 91 days is required'
      USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM public.app_users employee
     WHERE employee.firebase_uid = p_employee_uid
       AND employee.is_active = true
  ) THEN
    RAISE EXCEPTION 'The selected employee is missing or inactive'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.attendance_shift_assignments (
    employee_uid, shift_id, effective_from, effective_to,
    created_by_uid, updated_by_uid
  )
  VALUES (
    p_employee_uid, p_shift_id, p_effective_from, NULL,
    actor_uid, actor_uid
  )
  RETURNING id INTO new_assignment_id;

  -- The nested RPC runs in this transaction. Any schedule-generation error
  -- rolls back the assignment insert as well.
  generated_count := public.generate_attendance_schedule_days(
    new_assignment_id, p_effective_from, p_schedule_to
  );

  RETURN generated_count;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_attendance_shift_assignment(text, uuid, date, date)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_attendance_shift_assignment(text, uuid, date, date)
  TO authenticated;
