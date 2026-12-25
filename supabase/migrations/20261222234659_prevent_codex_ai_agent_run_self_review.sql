CREATE OR REPLACE FUNCTION public.review_codex_ai_agent_run(
  p_run_id uuid,
  p_decision text,
  p_comment text DEFAULT NULL::text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_uid text := private.current_firebase_uid();
  v_run public.codex_ai_agent_runs%ROWTYPE;
  v_approval public.codex_ai_agent_run_approvals%ROWTYPE;
BEGIN
  IF v_uid IS NULL
     OR NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('ai.manage') THEN
    RAISE EXCEPTION 'Insufficient permissions to review AI agent runs'
      USING ERRCODE = '42501';
  END IF;

  IF p_run_id IS NULL OR p_decision IS NULL OR p_decision NOT IN ('approved','rejected') THEN
    RAISE EXCEPTION 'Invalid AI agent run decision'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_run
    FROM public.codex_ai_agent_runs
   WHERE id = p_run_id
   FOR UPDATE;

  IF NOT FOUND OR v_run.status <> 'awaiting_approval' THEN
    RAISE EXCEPTION 'AI agent run is not awaiting approval'
      USING ERRCODE = 'P0002';
  END IF;

  IF pg_catalog.jsonb_typeof(v_run.tool_trace) IS DISTINCT FROM 'object'
     OR v_run.tool_trace->>'version' IS DISTINCT FROM '1'
     OR v_run.tool_trace->>'plan_ready' IS DISTINCT FROM 'true'
     OR pg_catalog.jsonb_typeof(v_run.tool_trace->'calls') IS DISTINCT FROM 'array'
     OR NULLIF(v_run.tool_trace->>'planned_at', '') IS NULL THEN
    RAISE EXCEPTION 'AI agent plan is not finalized; review is not allowed yet'
      USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_approval
    FROM public.codex_ai_agent_run_approvals
   WHERE run_id = p_run_id
     AND decision = 'pending'
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending AI agent approval record not found'
      USING ERRCODE = 'P0002';
  END IF;

  -- Enforce separation of duties at the database boundary, not only in the UI.
  IF v_approval.requested_by_uid IS NOT DISTINCT FROM v_uid THEN
    RAISE EXCEPTION 'The requester cannot review their own AI agent run'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.codex_ai_agent_run_approvals
     SET decision = p_decision,
         reviewed_by_uid = v_uid,
         review_comment = NULLIF(pg_catalog.btrim(p_comment), ''),
         reviewed_at = pg_catalog.now()
   WHERE id = v_approval.id;

  UPDATE public.codex_ai_agent_runs
     SET status = CASE WHEN p_decision = 'approved' THEN 'queued' ELSE 'cancelled' END,
         approved_by_uid = CASE WHEN p_decision = 'approved' THEN v_uid ELSE NULL END,
         approved_at = CASE WHEN p_decision = 'approved' THEN pg_catalog.now() ELSE NULL END,
         cancelled_at = CASE WHEN p_decision = 'rejected' THEN pg_catalog.now() ELSE NULL END
   WHERE id = p_run_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.review_codex_ai_agent_run(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.review_codex_ai_agent_run(uuid, text, text) TO authenticated, service_role;