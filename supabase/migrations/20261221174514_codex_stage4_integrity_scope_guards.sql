-- CODEX Stage 4: close confirmed database-side authorization and lifecycle gaps.

CREATE OR REPLACE FUNCTION public.set_codex_user_role(p_target_uid text, p_role_key text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_old_role text;
  v_old_department text;
  v_new_department text;
BEGIN
  IF private.current_codex_role_key() <> 'owner' THEN
    RAISE EXCEPTION 'Only Owner can change user roles' USING errcode = '42501';
  END IF;
  IF p_target_uid IS NULL OR p_target_uid = private.current_firebase_uid() THEN
    RAISE EXCEPTION 'Owner cannot change their own role';
  END IF;
  IF p_role_key IS NULL OR p_role_key NOT IN ('admin', 'member') THEN
    RAISE EXCEPTION 'The role must be admin or member; Owner cannot be assigned';
  END IF;

  SELECT role, department INTO v_old_role, v_old_department
    FROM public.app_users
   WHERE firebase_uid = p_target_uid
   FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Target user does not exist'; END IF;
  IF v_old_role = 'owner' THEN RAISE EXCEPTION 'An existing Owner role cannot be changed'; END IF;

  DELETE FROM public.user_permission_template_assignments
   WHERE firebase_uid = p_target_uid;

  v_new_department := CASE
    WHEN p_role_key = 'admin' THEN NULL
    WHEN v_old_department IN ('sales', 'marketing', 'social') THEN v_old_department
    ELSE NULL
  END;

  UPDATE public.app_users
     SET role = p_role_key,
         department = v_new_department,
         updated_at = pg_catalog.now()
   WHERE firebase_uid = p_target_uid;

  INSERT INTO public.audit_logs(
    actor_uid, action, entity_type, entity_id, before_data, after_data
  )
  VALUES (
    private.current_firebase_uid(),
    'user.role.changed',
    'app_user',
    p_target_uid,
    jsonb_build_object('role', v_old_role, 'department', v_old_department),
    jsonb_build_object('role', p_role_key, 'department', v_new_department)
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.request_codex_ai_agent_run(p_agent_id uuid, p_input_summary text)
RETURNS uuid
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  v_uid text := private.current_firebase_uid();
  v_actor_role text := private.current_codex_role_key();
  v_actor_department text;
  v_agent_department text;
  v_agent public.codex_ai_agents%rowtype;
  v_run_id uuid;
  v_requires_approval boolean;
BEGIN
  IF v_uid IS NULL
     OR NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('ai.view') THEN
    RAISE EXCEPTION 'Insufficient permissions to request an AI agent run'
      USING errcode = '42501';
  END IF;

  SELECT department INTO v_actor_department
    FROM public.app_users
   WHERE firebase_uid = v_uid AND is_active = true;

  SELECT * INTO v_agent
    FROM public.codex_ai_agents
   WHERE id = p_agent_id AND enabled = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Enabled AI agent not found' USING errcode = 'P0002';
  END IF;

  v_agent_department := lower(pg_catalog.btrim(coalesce(v_agent.department_key, '')));
  v_actor_department := lower(pg_catalog.btrim(coalesce(v_actor_department, '')));
  IF v_agent_department = 'media' THEN v_agent_department := 'social'; END IF;
  IF v_actor_department = 'media' THEN v_actor_department := 'social'; END IF;

  IF v_actor_role NOT IN ('owner', 'admin')
     AND v_agent_department <> ''
     AND (v_agent_department = 'management' OR v_agent_department IS DISTINCT FROM v_actor_department) THEN
    RAISE EXCEPTION 'This Agent is outside your department scope'
      USING errcode = '42501';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.codex_ai_agent_tools t
     WHERE t.agent_id = p_agent_id
       AND t.enabled = true
       AND NOT private.has_codex_permission(t.permission_key)
  ) THEN
    RAISE EXCEPTION 'The current user lacks one or more permissions required by this agent'
      USING errcode = '42501';
  END IF;

  SELECT
    v_agent.requires_approval_by_default
    OR EXISTS (
      SELECT 1 FROM public.codex_ai_agent_tools t
       WHERE t.agent_id = p_agent_id
         AND t.enabled = true
         AND (t.approval_required OR t.risk_level IN ('high','critical'))
    )
  INTO v_requires_approval;

  INSERT INTO public.codex_ai_agent_runs (
    agent_id, requested_by_uid, status, input_summary,
    approval_required, model_provider, model_name
  ) VALUES (
    p_agent_id, v_uid,
    CASE WHEN v_requires_approval THEN 'awaiting_approval' ELSE 'queued' END,
    nullif(pg_catalog.btrim(p_input_summary), ''),
    v_requires_approval,
    v_agent.model_provider,
    v_agent.model_name
  )
  RETURNING id INTO v_run_id;

  IF v_requires_approval THEN
    INSERT INTO public.codex_ai_agent_run_approvals(run_id, requested_by_uid)
    VALUES (v_run_id, v_uid);
  END IF;
  RETURN v_run_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.validate_codex_automation_rule()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
DECLARE
  action jsonb;
  action_type text;
BEGIN
  IF NEW.actions IS NULL OR pg_catalog.jsonb_typeof(NEW.actions) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'Automation actions must be a JSON array';
  END IF;
  IF pg_catalog.jsonb_array_length(NEW.actions) < 1
     OR pg_catalog.jsonb_array_length(NEW.actions) > 5 THEN
    RAISE EXCEPTION 'Automation rule must contain between 1 and 5 actions';
  END IF;
  FOR action IN
    SELECT value FROM pg_catalog.jsonb_array_elements(NEW.actions) AS items(value)
  LOOP
    IF pg_catalog.jsonb_typeof(action) <> 'object' THEN
      RAISE EXCEPTION 'Automation actions must be objects';
    END IF;
    action_type := action->>'type';
    IF action_type IS NULL OR action_type NOT IN ('notify_owner','notify_user','create_task') THEN
      RAISE EXCEPTION 'Unsupported automation action type: %', coalesce(action_type,'null');
    END IF;
    IF action_type = 'create_task'
       AND pg_catalog.length(pg_catalog.btrim(coalesce(action->>'title',''))) < 2 THEN
      RAISE EXCEPTION 'create_task action requires a title of at least 2 characters';
    END IF;
  END LOOP;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.guard_task_dependency_transition()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_dependency record;
  v_predecessor public.tasks%rowtype;
  v_reference timestamptz;
BEGIN
  IF OLD.status IS NOT DISTINCT FROM NEW.status
     OR NEW.status NOT IN ('in_progress', 'done') THEN
    RETURN NEW;
  END IF;

  IF NEW.start_at IS NULL THEN NEW.start_at := v_now; END IF;
  IF NEW.status = 'done' AND NEW.completed_at IS NULL THEN NEW.completed_at := v_now; END IF;

  FOR v_dependency IN
    SELECT dependency_type, lag_minutes, depends_on_task_id
      FROM public.task_dependencies
     WHERE task_id = NEW.id
     ORDER BY depends_on_task_id
  LOOP
    IF v_dependency.dependency_type IN ('finish_to_finish', 'start_to_finish')
       AND NEW.status <> 'done' THEN
      CONTINUE;
    END IF;

    SELECT * INTO v_predecessor
      FROM public.tasks
     WHERE id = v_dependency.depends_on_task_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'A required predecessor task no longer exists'
        USING errcode = '23503';
    END IF;

    IF v_dependency.dependency_type IN ('finish_to_start', 'finish_to_finish') THEN
      IF v_predecessor.status <> 'done' THEN
        RAISE EXCEPTION 'A predecessor task must be completed before this task can advance'
          USING errcode = '23514';
      END IF;
      v_reference := coalesce(v_predecessor.completed_at, v_predecessor.updated_at);
    ELSE
      IF v_predecessor.status NOT IN ('in_progress', 'done') THEN
        RAISE EXCEPTION 'A predecessor task must have started before this task can advance'
          USING errcode = '23514';
      END IF;
      v_reference := coalesce(v_predecessor.start_at, v_predecessor.updated_at, v_predecessor.created_at);
    END IF;

    IF v_reference IS NULL
       OR v_now < v_reference + pg_catalog.make_interval(mins => v_dependency.lag_minutes) THEN
      RAISE EXCEPTION 'A task dependency or its lag period has not been satisfied'
        USING errcode = '23514';
    END IF;
  END LOOP;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_tasks_dependency_transition_guard ON public.tasks;
CREATE TRIGGER trg_tasks_dependency_transition_guard
BEFORE UPDATE OF status, start_at, completed_at
ON public.tasks
FOR EACH ROW
EXECUTE FUNCTION public.guard_task_dependency_transition();
REVOKE ALL ON FUNCTION public.guard_task_dependency_transition() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.guard_client_invoice_commercial_fields()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF OLD.status <> 'draft' AND (
    NEW.client_id IS DISTINCT FROM OLD.client_id
    OR NEW.project_id IS DISTINCT FROM OLD.project_id
    OR NEW.contract_id IS DISTINCT FROM OLD.contract_id
    OR NEW.quotation_id IS DISTINCT FROM OLD.quotation_id
    OR NEW.invoice_number IS DISTINCT FROM OLD.invoice_number
    OR NEW.currency IS DISTINCT FROM OLD.currency
    OR NEW.issue_date IS DISTINCT FROM OLD.issue_date
    OR NEW.due_date IS DISTINCT FROM OLD.due_date
    OR NEW.subtotal IS DISTINCT FROM OLD.subtotal
    OR NEW.discount_amount IS DISTINCT FROM OLD.discount_amount
    OR NEW.tax_amount IS DISTINCT FROM OLD.tax_amount
    OR NEW.total_amount IS DISTINCT FROM OLD.total_amount
    OR NEW.notes IS DISTINCT FROM OLD.notes
  ) THEN
    RAISE EXCEPTION 'Issued invoice commercial fields are immutable; cancel and reissue with an audit trail'
      USING errcode = '42501';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_client_invoice_commercial_fields_guard ON public.client_invoices;
CREATE TRIGGER trg_client_invoice_commercial_fields_guard
BEFORE UPDATE OF client_id, project_id, contract_id, quotation_id, invoice_number,
  currency, issue_date, due_date, subtotal, discount_amount, tax_amount, total_amount, notes
ON public.client_invoices
FOR EACH ROW
EXECUTE FUNCTION public.guard_client_invoice_commercial_fields();
REVOKE ALL ON FUNCTION public.guard_client_invoice_commercial_fields() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.guard_sales_opportunity_active_owner()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.owner_uid IS NOT NULL
     AND NOT EXISTS (
       SELECT 1 FROM public.app_users u
        WHERE u.firebase_uid = NEW.owner_uid
          AND u.is_active = true
     ) THEN
    RAISE EXCEPTION 'Sales opportunity owner must be an active CODEX user'
      USING errcode = '22023';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_sales_opportunity_active_owner_guard ON public.sales_opportunities;
CREATE TRIGGER trg_sales_opportunity_active_owner_guard
BEFORE INSERT OR UPDATE OF owner_uid
ON public.sales_opportunities
FOR EACH ROW
EXECUTE FUNCTION public.guard_sales_opportunity_active_owner();
REVOKE ALL ON FUNCTION public.guard_sales_opportunity_active_owner() FROM PUBLIC, anon, authenticated;
