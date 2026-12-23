-- Enforce separation of duties and immutable submitted evidence at the database boundary.
-- The existing employee_target_updates_guard_review trigger already calls this function.
CREATE OR REPLACE FUNCTION public.guard_employee_target_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  v_actor_uid text := private.current_firebase_uid();
BEGIN
  IF NEW.target_id IS DISTINCT FROM OLD.target_id
     OR NEW.employee_uid IS DISTINCT FROM OLD.employee_uid
     OR NEW.submitted_by_uid IS DISTINCT FROM OLD.submitted_by_uid
     OR NEW.progress_value IS DISTINCT FROM OLD.progress_value
     OR NEW.note IS DISTINCT FROM OLD.note
     OR NEW.evidence_url IS DISTINCT FROM OLD.evidence_url
     OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'Submitted progress identity, quantity, and evidence cannot be changed'
      USING ERRCODE = '42501';
  END IF;

  IF OLD.status <> 'pending' THEN
    RAISE EXCEPTION 'Reviewed progress entries are immutable'
      USING ERRCODE = '55000';
  END IF;

  IF NEW.status NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'A pending entry can only be approved or rejected'
      USING ERRCODE = '22023';
  END IF;

  IF v_actor_uid IS NULL
     OR NOT private.is_active_codex_account()
     OR NEW.reviewed_by_uid IS DISTINCT FROM v_actor_uid
     OR NEW.reviewed_at IS NULL THEN
    RAISE EXCEPTION 'A valid active reviewer identity and timestamp are required'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.submitted_by_uid IS NOT DISTINCT FROM v_actor_uid THEN
    RAISE EXCEPTION 'The submitter cannot review their own progress update'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$function$;
