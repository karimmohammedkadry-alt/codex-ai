-- Prevent project completion until its recorded delivery workflow is complete.
-- Empty optional collections (QA, bugs, deployments) do not block completion.
-- If deployments exist, the latest record for each environment must have succeeded.

CREATE OR REPLACE FUNCTION private.guard_project_completion()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_open_tasks integer := 0;
  v_incomplete_phases integer := 0;
  v_unpassed_qa integer := 0;
  v_unclosed_bugs integer := 0;
  v_unsuccessful_environments integer := 0;
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status
     AND NEW.status = 'completed' THEN

    SELECT pg_catalog.count(*)::integer
      INTO v_open_tasks
      FROM public.tasks t
     WHERE t.project_id = NEW.id
       AND t.status NOT IN ('done', 'cancelled');

    SELECT pg_catalog.count(*)::integer
      INTO v_incomplete_phases
      FROM public.project_phases p
     WHERE p.project_id = NEW.id
       AND p.status <> 'completed';

    SELECT pg_catalog.count(*)::integer
      INTO v_unpassed_qa
      FROM public.project_qa_cases q
     WHERE q.project_id = NEW.id
       AND q.status <> 'passed';

    SELECT pg_catalog.count(*)::integer
      INTO v_unclosed_bugs
      FROM public.project_bugs b
     WHERE b.project_id = NEW.id
       AND b.status <> 'closed';

    SELECT pg_catalog.count(*)::integer
      INTO v_unsuccessful_environments
      FROM (
        SELECT DISTINCT ON (d.environment)
               d.environment,
               d.status
          FROM public.project_deployments d
         WHERE d.project_id = NEW.id
         ORDER BY d.environment, d.created_at DESC, d.id DESC
      ) latest
     WHERE latest.status <> 'succeeded';

    IF v_open_tasks > 0
       OR v_incomplete_phases > 0
       OR v_unpassed_qa > 0
       OR v_unclosed_bugs > 0
       OR v_unsuccessful_environments > 0 THEN
      RAISE EXCEPTION
        'Project cannot be completed: % unfinished tasks, % incomplete phases, % QA cases not passed, % bugs not closed, % deployment environments without a latest successful deployment.',
        v_open_tasks,
        v_incomplete_phases,
        v_unpassed_qa,
        v_unclosed_bugs,
        v_unsuccessful_environments
        USING ERRCODE = '23514';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.guard_project_completion() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_guard_project_completion ON public.projects;
CREATE TRIGGER trg_guard_project_completion
BEFORE UPDATE OF status
ON public.projects
FOR EACH ROW
EXECUTE FUNCTION private.guard_project_completion();
