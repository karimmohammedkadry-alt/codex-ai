-- Static regression assertions for atomic assignment + initial schedule creation.
-- Requires the migration to be applied in an isolated database before execution.
DO $$
DECLARE
  definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_attendance_shift_assignment(text,uuid,date,date)'::regprocedure
  ) INTO definition;

  IF position('INSERT INTO public.attendance_shift_assignments' IN upper(definition)) = 0 THEN
    RAISE EXCEPTION 'Atomic assignment RPC must create the assignment';
  END IF;

  IF position('public.generate_attendance_schedule_days' IN definition) = 0 THEN
    RAISE EXCEPTION 'Atomic assignment RPC must generate schedule snapshots';
  END IF;

  IF position('private.has_codex_permission(''attendance.manage'')' IN definition) = 0 THEN
    RAISE EXCEPTION 'Atomic assignment RPC must enforce attendance.manage';
  END IF;

  IF position('employee.is_active = true' IN definition) = 0 THEN
    RAISE EXCEPTION 'Atomic assignment RPC must reject inactive employees';
  END IF;
END;
$$;
