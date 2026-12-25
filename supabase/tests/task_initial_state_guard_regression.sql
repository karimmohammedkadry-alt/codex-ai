-- Static catalog regression for the Production task initial-state guard.
DO $$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(p.oid)
    INTO v_definition
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'private'
     AND p.proname = 'guard_codex_task_initial_state'
     AND p.prokind = 'f';

  IF v_definition IS NULL
     OR position('TODO' IN upper(v_definition)) = 0
     OR position('STARTED_AT' IN upper(v_definition)) = 0
     OR position('COMPLETED_AT' IN upper(v_definition)) = 0 THEN
    RAISE EXCEPTION 'Task initial-state function is missing required guards';
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public'
       AND c.relname = 'tasks'
       AND t.tgname = 'trg_guard_task_initial_state'
       AND NOT t.tgisinternal
       AND (t.tgtype & 4) = 4
  ) THEN
    RAISE EXCEPTION 'Task initial-state INSERT trigger is missing';
  END IF;

  IF has_function_privilege('anon', 'private.guard_codex_task_initial_state()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'private.guard_codex_task_initial_state()', 'EXECUTE') THEN
    RAISE EXCEPTION 'Trigger-only task initial-state function must not be client executable';
  END IF;
END;
$$;
