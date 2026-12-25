-- Prevent an AI action requester from approving or rejecting their own request.
-- A separate authorized AI manager must perform the review.
CREATE OR REPLACE FUNCTION public.review_codex_ai_action(p_log_id uuid, p_decision text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_actor_uid text;
  v_status text;
  v_requested_by_uid text;
BEGIN
  v_actor_uid := private.current_firebase_uid();

  IF v_actor_uid IS NULL
     OR NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('ai.view')
     OR NOT private.has_codex_permission('ai.manage') THEN
    RAISE EXCEPTION 'Insufficient permissions to review AI actions'
      USING ERRCODE = '42501';
  END IF;

  IF p_log_id IS NULL OR p_decision IS NULL OR p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Invalid AI action review decision'
      USING ERRCODE = '22023';
  END IF;

  SELECT approval_status, requested_by_uid
    INTO v_status, v_requested_by_uid
    FROM public.ai_action_logs
   WHERE id = p_log_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'AI action log not found';
  END IF;

  IF v_requested_by_uid = v_actor_uid THEN
    RAISE EXCEPTION 'AI action requests must be reviewed by a different authorized user'
      USING ERRCODE = '42501';
  END IF;

  IF v_status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending AI actions can be reviewed';
  END IF;

  UPDATE public.ai_action_logs
     SET approval_status = p_decision,
         reviewed_by_uid = v_actor_uid,
         reviewed_at = pg_catalog.now()
   WHERE id = p_log_id;
END;
$function$;
