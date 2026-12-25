-- Harden completion checks against RLS visibility gaps and concurrent child writes.
-- The completion trigger must inspect all project rows regardless of the actor's
-- per-module SELECT permissions. The fixed empty search_path and qualified
-- object names keep this SECURITY DEFINER function narrowly scoped.

ALTER FUNCTION private.guard_project_completion() SECURITY DEFINER;

CREATE OR REPLACE FUNCTION private.guard_project_completion()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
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
    PERFORM 1 FROM public.projects p WHERE p.id = NEW.id FOR UPDATE;

    SELECT pg_catalog.count(*)::integer INTO v_open_tasks
      FROM public.tasks t WHERE t.project_id = NEW.id
       AND t.status NOT IN ('done', 'cancelled');

    SELECT pg_catalog.count(*)::integer INTO v_incomplete_phases
      FROM public.project_phases p WHERE p.project_id = NEW.id
       AND p.status <> 'completed';

    SELECT pg_catalog.count(*)::integer INTO v_unpassed_qa
      FROM public.project_qa_cases q WHERE q.project_id = NEW.id
       AND q.status <> 'passed';

    SELECT pg_catalog.count(*)::integer INTO v_unclosed_bugs
      FROM public.project_bugs b WHERE b.project_id = NEW.id
       AND b.status <> 'closed';

    SELECT pg_catalog.count(*)::integer INTO v_unsuccessful_environments
      FROM (
        SELECT DISTINCT ON (d.environment) d.environment, d.status
          FROM public.project_deployments d
         WHERE d.project_id = NEW.id
         ORDER BY d.environment, d.created_at DESC, d.id DESC
      ) latest
     WHERE latest.status <> 'succeeded';

    IF v_open_tasks > 0 OR v_incomplete_phases > 0 OR v_unpassed_qa > 0
       OR v_unclosed_bugs > 0 OR v_unsuccessful_environments > 0 THEN
      RAISE EXCEPTION
        'Project cannot be completed: % unfinished tasks, % incomplete phases, % QA cases not passed, % bugs not closed, % deployment environments without a latest successful deployment.',
        v_open_tasks, v_incomplete_phases, v_unpassed_qa, v_unclosed_bugs,
        v_unsuccessful_environments USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.guard_project_completion() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.prevent_project_child_mutation_after_completion()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_new_project_id uuid;
  v_old_project_id uuid;
  v_project_status text;
BEGIN
  IF TG_OP IN ('INSERT', 'UPDATE') THEN
    v_new_project_id := nullif(pg_catalog.to_jsonb(NEW)->>'project_id', '')::uuid;
  END IF;
  IF TG_OP = 'UPDATE' THEN
    v_old_project_id := nullif(pg_catalog.to_jsonb(OLD)->>'project_id', '')::uuid;
  END IF;

  IF v_new_project_id IS NOT NULL THEN
    SELECT p.status INTO v_project_status FROM public.projects p
     WHERE p.id = v_new_project_id FOR SHARE;
    IF v_project_status = 'completed' THEN
      RAISE EXCEPTION 'Reopen the project before changing its tasks, phases, QA, bugs or deployments.'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  IF v_old_project_id IS NOT NULL AND v_old_project_id IS DISTINCT FROM v_new_project_id THEN
    SELECT p.status INTO v_project_status FROM public.projects p
     WHERE p.id = v_old_project_id FOR SHARE;
    IF v_project_status = 'completed' THEN
      RAISE EXCEPTION 'Reopen the source project before moving records out of it.'
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.prevent_project_child_mutation_after_completion() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_freeze_completed_project_tasks ON public.tasks;
CREATE TRIGGER trg_freeze_completed_project_tasks BEFORE INSERT OR UPDATE ON public.tasks
FOR EACH ROW EXECUTE FUNCTION private.prevent_project_child_mutation_after_completion();

DROP TRIGGER IF EXISTS trg_freeze_completed_project_phases ON public.project_phases;
CREATE TRIGGER trg_freeze_completed_project_phases BEFORE INSERT OR UPDATE ON public.project_phases
FOR EACH ROW EXECUTE FUNCTION private.prevent_project_child_mutation_after_completion();

DROP TRIGGER IF EXISTS trg_freeze_completed_project_qa ON public.project_qa_cases;
CREATE TRIGGER trg_freeze_completed_project_qa BEFORE INSERT OR UPDATE ON public.project_qa_cases
FOR EACH ROW EXECUTE FUNCTION private.prevent_project_child_mutation_after_completion();

DROP TRIGGER IF EXISTS trg_freeze_completed_project_bugs ON public.project_bugs;
CREATE TRIGGER trg_freeze_completed_project_bugs BEFORE INSERT OR UPDATE ON public.project_bugs
FOR EACH ROW EXECUTE FUNCTION private.prevent_project_child_mutation_after_completion();

DROP TRIGGER IF EXISTS trg_freeze_completed_project_deployments ON public.project_deployments;
CREATE TRIGGER trg_freeze_completed_project_deployments BEFORE INSERT OR UPDATE ON public.project_deployments
FOR EACH ROW EXECUTE FUNCTION private.prevent_project_child_mutation_after_completion();
