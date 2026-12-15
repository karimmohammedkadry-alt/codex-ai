-- Keep single-client assignment consistent with the bulk assignment contract:
-- clients may be assigned only to active Member accounts, never Owner/Admin accounts.

CREATE OR REPLACE FUNCTION public.assign_client_to_user(
  p_client_id uuid,
  p_assignee_uid text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor_uid text;
  v_current_assignee text;
BEGIN
  v_actor_uid := private.current_firebase_uid();

  IF v_actor_uid IS NULL OR NOT private.is_active_codex_account() THEN
    RAISE EXCEPTION 'Authentication required'
      USING ERRCODE = '42501';
  END IF;

  IF NOT private.has_codex_permission('clients.assign') THEN
    RAISE EXCEPTION 'Permission denied: clients.assign'
      USING ERRCODE = '42501';
  END IF;

  IF p_client_id IS NULL THEN
    RAISE EXCEPTION 'Client ID is required'
      USING ERRCODE = '22023';
  END IF;

  IF p_assignee_uid IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.app_users AS u
    WHERE u.firebase_uid = p_assignee_uid
      AND u.is_active = true
      AND u.role = 'member'
  ) THEN
    RAISE EXCEPTION 'The selected assignee must be an active CODEX Member'
      USING ERRCODE = '22023';
  END IF;

  SELECT c.assigned_to_user_id
    INTO v_current_assignee
    FROM public.clients AS c
   WHERE c.id = p_client_id
     AND c.is_archived = false
     AND (
       private.has_codex_permission('clients.view_all')
       OR c.assigned_to_user_id = v_actor_uid
     )
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Client not found or archived';
  END IF;

  IF v_current_assignee IS NOT DISTINCT FROM p_assignee_uid THEN
    RETURN;
  END IF;

  UPDATE public.client_assignments
     SET unassigned_at = pg_catalog.now()
   WHERE client_id = p_client_id
     AND unassigned_at IS NULL;

  IF p_assignee_uid IS NOT NULL THEN
    INSERT INTO public.client_assignments (
      id, client_id, employee_uid, assigned_by_uid, assigned_at
    )
    VALUES (
      pg_catalog.gen_random_uuid(),
      p_client_id,
      p_assignee_uid,
      v_actor_uid,
      pg_catalog.now()
    );
  END IF;

  UPDATE public.clients
     SET assigned_to_user_id = p_assignee_uid,
         updated_at = pg_catalog.now()
   WHERE id = p_client_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.assign_client_to_user(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assign_client_to_user(uuid, text) TO authenticated;
