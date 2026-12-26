-- Restrict AI action review to a server-verified decision RPC.
-- Execution also runs through a permission-checked SECURITY DEFINER function so
-- table UPDATE can be removed from the authenticated client role.

REVOKE UPDATE ON TABLE public.ai_action_logs FROM PUBLIC, anon, authenticated;
DROP POLICY IF EXISTS ai_action_logs_update ON public.ai_action_logs;

-- Inserts from the AI Edge Function may create pending proposals, or an already
-- approved record only when it contains no executable actions. Reviewer and
-- execution metadata must always be assigned by the trusted review/execute RPCs.
ALTER POLICY ai_action_logs_insert
ON public.ai_action_logs
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('ai.view')
  AND requested_by_uid = private.current_firebase_uid()
  AND pg_catalog.jsonb_typeof(proposed_actions) = 'array'
  AND pg_catalog.jsonb_array_length(proposed_actions) <= 5
  AND (
    (
      approval_status = 'pending'
      AND pg_catalog.jsonb_array_length(proposed_actions) BETWEEN 1 AND 5
    )
    OR (
      approval_status = 'approved'
      AND pg_catalog.jsonb_array_length(proposed_actions) = 0
    )
  )
  AND reviewed_by_uid IS NULL
  AND reviewed_at IS NULL
  AND executed_at IS NULL
  AND execution_result IS NULL
);

CREATE OR REPLACE FUNCTION public.review_codex_ai_action(
  p_log_id uuid,
  p_decision text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor_uid text;
  v_status text;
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

  SELECT approval_status
    INTO v_status
    FROM public.ai_action_logs
   WHERE id = p_log_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'AI action log not found';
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

REVOKE ALL ON FUNCTION public.review_codex_ai_action(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.review_codex_ai_action(uuid, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.execute_codex_ai_actions(p_log_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  log_row public.ai_action_logs%ROWTYPE;
  action jsonb;
  action_type text;
  actor_uid text;
  target_uid text;
  task_id uuid;
  result jsonb := pg_catalog.jsonb_build_object('actions', '[]'::jsonb);
BEGIN
  actor_uid := private.current_firebase_uid();

  IF actor_uid IS NULL
     OR NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('ai.view')
     OR NOT private.has_codex_permission('ai.manage') THEN
    RAISE EXCEPTION 'Insufficient permissions to execute AI actions'
      USING ERRCODE = '42501';
  END IF;

  IF p_log_id IS NULL THEN
    RAISE EXCEPTION 'AI action log ID is required'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
    INTO log_row
    FROM public.ai_action_logs
   WHERE id = p_log_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'AI action log not found';
  END IF;

  IF log_row.approval_status <> 'approved'
     OR log_row.reviewed_by_uid IS NULL
     OR log_row.reviewed_at IS NULL THEN
    RAISE EXCEPTION 'AI actions must be reviewed and approved before execution';
  END IF;

  IF pg_catalog.jsonb_typeof(log_row.proposed_actions) <> 'array'
     OR pg_catalog.jsonb_array_length(log_row.proposed_actions) > 5 THEN
    RAISE EXCEPTION 'Invalid AI action list';
  END IF;

  FOR action IN
    SELECT value
      FROM pg_catalog.jsonb_array_elements(log_row.proposed_actions)
  LOOP
    IF pg_catalog.jsonb_typeof(action) <> 'object' THEN
      RAISE EXCEPTION 'AI action entries must be objects';
    END IF;

    action_type := action ->> 'type';

    IF action_type = 'create_task' THEN
      IF pg_catalog.length(pg_catalog.btrim(COALESCE(action ->> 'title', ''))) < 2 THEN
        RAISE EXCEPTION 'AI task title is invalid';
      END IF;

      target_uid := COALESCE(
        NULLIF(action ->> 'assigned_to_uid', ''),
        actor_uid
      );

      IF NOT EXISTS (
        SELECT 1
          FROM public.app_users AS u
         WHERE u.firebase_uid = target_uid
           AND u.is_active = true
      ) THEN
        target_uid := actor_uid;
      END IF;

      INSERT INTO public.tasks (
        title, description, status, priority,
        assigned_to_uid, created_by_uid, due_at
      )
      VALUES (
        pg_catalog.left(pg_catalog.btrim(action ->> 'title'), 180),
        pg_catalog.left(COALESCE(action ->> 'description', ''), 1000),
        'todo',
        CASE
          WHEN action ->> 'priority' IN ('low', 'medium', 'high', 'urgent')
            THEN action ->> 'priority'
          ELSE 'medium'
        END,
        target_uid,
        actor_uid,
        NULLIF(action ->> 'due_at', '')::timestamptz
      )
      RETURNING id INTO task_id;

      result := pg_catalog.jsonb_set(
        result,
        '{actions}',
        (result -> 'actions') || pg_catalog.jsonb_build_array(
          pg_catalog.jsonb_build_object(
            'type', 'create_task',
            'task_id', task_id,
            'status', 'succeeded'
          )
        )
      );

    ELSIF action_type = 'notify_owner' THEN
      INSERT INTO public.notifications (recipient_uid, title, body, category)
      SELECT
        u.firebase_uid,
        pg_catalog.left(
          COALESCE(
            NULLIF(action ->> 'title', ''),
            'اقتراح من مساعد CODEX'
          ),
          160
        ),
        pg_catalog.left(
          COALESCE(
            NULLIF(action ->> 'body', ''),
            'يوجد إجراء مقترح من مساعد CODEX.'
          ),
          1000
        ),
        'ai'
      FROM public.app_users AS u
      WHERE u.is_active = true
        AND u.role = 'owner';

      result := pg_catalog.jsonb_set(
        result,
        '{actions}',
        (result -> 'actions') || pg_catalog.jsonb_build_array(
          pg_catalog.jsonb_build_object(
            'type', 'notify_owner',
            'status', 'succeeded'
          )
        )
      );

    ELSE
      RAISE EXCEPTION 'Unsupported AI action type: %',
        COALESCE(action_type, 'null');
    END IF;
  END LOOP;

  UPDATE public.ai_action_logs
     SET approval_status = 'executed',
         executed_at = pg_catalog.now(),
         execution_result = result
   WHERE id = p_log_id;

  -- Preserve reviewed_by_uid and reviewed_at: execution is not a new review.
  RETURN result;
END;
$function$;

REVOKE ALL ON FUNCTION public.execute_codex_ai_actions(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.execute_codex_ai_actions(uuid) TO authenticated;
