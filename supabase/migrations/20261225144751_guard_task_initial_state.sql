CREATE OR REPLACE FUNCTION private.guard_codex_task_initial_state()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.status IS DISTINCT FROM 'todo'
     OR NEW.started_at IS NOT NULL
     OR NEW.completed_at IS NOT NULL THEN
    RAISE EXCEPTION
      'New tasks must start in todo state; use the guarded task status transition to advance them'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.guard_codex_task_initial_state()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_guard_task_initial_state ON public.tasks;

CREATE TRIGGER trg_guard_task_initial_state
BEFORE INSERT ON public.tasks
FOR EACH ROW
EXECUTE FUNCTION private.guard_codex_task_initial_state();
