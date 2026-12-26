-- Phase 1 / Project lifecycle integrity.
-- QA outcomes must carry an auditable result; bug and deployment statuses
-- must follow the supported workflow rather than jumping to terminal states.

CREATE OR REPLACE FUNCTION private.guard_project_qa_case_transition()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_uid text := private.current_firebase_uid();
BEGIN
  IF NEW.status = 'not_run' THEN
    NEW.actual_result := NULL;
    NEW.tested_at := NULL;
    NEW.tested_by_uid := NULL;
    RETURN NEW;
  END IF;

  IF nullif(pg_catalog.btrim(coalesce(NEW.actual_result, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Record the actual test result before setting a QA outcome.'
      USING ERRCODE = '23514';
  END IF;

  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'An authenticated CODEX user is required to record a QA result.'
      USING ERRCODE = '42501';
  END IF;

  NEW.tested_at := pg_catalog.clock_timestamp();
  NEW.tested_by_uid := v_uid;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.guard_project_qa_case_transition() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_guard_project_qa_case_transition ON public.project_qa_cases;
CREATE TRIGGER trg_guard_project_qa_case_transition
BEFORE INSERT OR UPDATE OF status, actual_result
ON public.project_qa_cases
FOR EACH ROW
EXECUTE FUNCTION private.guard_project_qa_case_transition();

CREATE OR REPLACE FUNCTION private.guard_project_bug_transition()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_uid text := private.current_firebase_uid();
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
    RETURN NEW;
  END IF;

  IF NOT (
    (OLD.status = 'open' AND NEW.status = 'in_progress')
    OR (OLD.status = 'in_progress' AND NEW.status IN ('open', 'fixed'))
    OR (OLD.status = 'fixed' AND NEW.status IN ('in_progress', 'verified'))
    OR (OLD.status = 'verified' AND NEW.status IN ('fixed', 'closed'))
    OR (OLD.status = 'closed' AND NEW.status = 'open')
  ) THEN
    RAISE EXCEPTION 'Invalid bug status transition: % -> %.', OLD.status, NEW.status
      USING ERRCODE = '23514';
  END IF;

  IF NEW.status = 'fixed' THEN
    IF v_uid IS NULL THEN
      RAISE EXCEPTION 'An authenticated CODEX user is required to resolve a bug.'
        USING ERRCODE = '42501';
    END IF;
    NEW.resolved_at := pg_catalog.clock_timestamp();
    NEW.fixed_by_uid := v_uid;
  ELSIF NEW.status IN ('open', 'in_progress') THEN
    NEW.resolved_at := NULL;
    NEW.fixed_by_uid := NULL;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.guard_project_bug_transition() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_guard_project_bug_transition ON public.project_bugs;
CREATE TRIGGER trg_guard_project_bug_transition
BEFORE UPDATE OF status
ON public.project_bugs
FOR EACH ROW
EXECUTE FUNCTION private.guard_project_bug_transition();

CREATE OR REPLACE FUNCTION private.guard_project_deployment_transition()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_uid text := private.current_firebase_uid();
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
    RETURN NEW;
  END IF;

  IF NOT (
    (OLD.status = 'planned' AND NEW.status = 'running')
    OR (OLD.status = 'running' AND NEW.status IN ('succeeded', 'failed'))
    OR (OLD.status = 'failed' AND NEW.status = 'running')
    OR (OLD.status = 'succeeded' AND NEW.status = 'rolled_back')
  ) THEN
    RAISE EXCEPTION 'Invalid deployment status transition: % -> %.', OLD.status, NEW.status
      USING ERRCODE = '23514';
  END IF;

  IF NEW.status = 'succeeded' THEN
    IF v_uid IS NULL THEN
      RAISE EXCEPTION 'An authenticated CODEX user is required to record deployment success.'
        USING ERRCODE = '42501';
    END IF;
    NEW.deployed_at := pg_catalog.clock_timestamp();
    NEW.deployed_by_uid := v_uid;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.guard_project_deployment_transition() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_guard_project_deployment_transition ON public.project_deployments;
CREATE TRIGGER trg_guard_project_deployment_transition
BEFORE UPDATE OF status
ON public.project_deployments
FOR EACH ROW
EXECUTE FUNCTION private.guard_project_deployment_transition();
