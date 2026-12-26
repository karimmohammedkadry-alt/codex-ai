-- Phase 1 / Security & Data Integrity
-- Prevent moving a task to another project while it participates in dependencies.
-- This preserves the invariant enforced by private.validate_task_dependency()
-- after the dependency rows have already been created.

CREATE OR REPLACE FUNCTION private.prevent_task_project_change_with_dependencies()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.project_id IS DISTINCT FROM OLD.project_id
     AND EXISTS (
       SELECT 1
         FROM public.task_dependencies AS dependency
        WHERE dependency.task_id = OLD.id
           OR dependency.depends_on_task_id = OLD.id
     ) THEN
    RAISE EXCEPTION
      'A task participating in dependencies cannot be moved to another project. Remove or rebuild its dependencies first.'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.prevent_task_project_change_with_dependencies() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.prevent_task_project_change_with_dependencies() FROM anon;
REVOKE ALL ON FUNCTION private.prevent_task_project_change_with_dependencies() FROM authenticated;

DROP TRIGGER IF EXISTS trg_prevent_task_project_change_with_dependencies ON public.tasks;

CREATE TRIGGER trg_prevent_task_project_change_with_dependencies
BEFORE UPDATE OF project_id ON public.tasks
FOR EACH ROW
EXECUTE FUNCTION private.prevent_task_project_change_with_dependencies();

COMMENT ON FUNCTION private.prevent_task_project_change_with_dependencies() IS
  'Blocks project reassignment for tasks that are predecessors or successors in task dependency links.';
