-- Freeze deletions as well as inserts/updates for completed projects.
-- Cascaded deletes from deleting the parent project remain possible because the
-- parent row is no longer visible when its FK cascade reaches child rows.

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
  IF TG_OP IN ('UPDATE', 'DELETE') THEN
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

  IF v_old_project_id IS NOT NULL
     AND (TG_OP = 'DELETE' OR v_old_project_id IS DISTINCT FROM v_new_project_id) THEN
    SELECT p.status INTO v_project_status FROM public.projects p
     WHERE p.id = v_old_project_id FOR SHARE;
    IF v_project_status = 'completed' THEN
      RAISE EXCEPTION 'Reopen the source project before changing or removing its records.'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_freeze_completed_project_tasks ON public.tasks;
CREATE TRIGGER trg_freeze_completed_project_tasks BEFORE INSERT OR UPDATE OR DELETE ON public.tasks
FOR EACH ROW EXECUTE FUNCTION private.prevent_project_child_mutation_after_completion();

DROP TRIGGER IF EXISTS trg_freeze_completed_project_phases ON public.project_phases;
CREATE TRIGGER trg_freeze_completed_project_phases BEFORE INSERT OR UPDATE OR DELETE ON public.project_phases
FOR EACH ROW EXECUTE FUNCTION private.prevent_project_child_mutation_after_completion();

DROP TRIGGER IF EXISTS trg_freeze_completed_project_qa ON public.project_qa_cases;
CREATE TRIGGER trg_freeze_completed_project_qa BEFORE INSERT OR UPDATE OR DELETE ON public.project_qa_cases
FOR EACH ROW EXECUTE FUNCTION private.prevent_project_child_mutation_after_completion();

DROP TRIGGER IF EXISTS trg_freeze_completed_project_bugs ON public.project_bugs;
CREATE TRIGGER trg_freeze_completed_project_bugs BEFORE INSERT OR UPDATE OR DELETE ON public.project_bugs
FOR EACH ROW EXECUTE FUNCTION private.prevent_project_child_mutation_after_completion();

DROP TRIGGER IF EXISTS trg_freeze_completed_project_deployments ON public.project_deployments;
CREATE TRIGGER trg_freeze_completed_project_deployments BEFORE INSERT OR UPDATE OR DELETE ON public.project_deployments
FOR EACH ROW EXECUTE FUNCTION private.prevent_project_child_mutation_after_completion();
