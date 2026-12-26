-- A caller with clients.assign may reassign only clients visible in their
-- permitted scope. clients.view_all grants global assignment scope; otherwise
-- every requested client must already be assigned to the caller.

CREATE OR REPLACE FUNCTION public.assign_clients_bulk(
  p_client_ids uuid[],
  p_employee_uid text,
  p_note text DEFAULT NULL
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor_uid text;
  v_affected integer;
BEGIN
  v_actor_uid := private.current_firebase_uid();

  IF v_actor_uid IS NULL OR NOT private.is_active_codex_account() THEN
    RAISE EXCEPTION 'Authentication required'
      USING ERRCODE = '42501';
  END IF;

  IF NOT private.has_codex_permission('clients.assign') THEN
    RAISE EXCEPTION 'Not authorized to assign clients'
      USING ERRCODE = '42501';
  END IF;

  IF p_employee_uid IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.app_users AS u
    WHERE u.firebase_uid = p_employee_uid
      AND u.is_active = true
      AND u.role = 'member'
  ) THEN
    RAISE EXCEPTION 'Target Member is missing, inactive, or not a Member'
      USING ERRCODE = '22023';
  END IF;

  IF COALESCE(pg_catalog.array_length(p_client_ids, 1), 0) = 0 THEN
    RETURN 0;
  END IF;

  -- Lock eligible, non-archived clients in a stable order.
  PERFORM 1
    FROM public.clients AS c
   WHERE c.id = ANY(p_client_ids)
     AND c.is_archived = false
   ORDER BY c.id
   FOR UPDATE;

  IF NOT private.has_codex_permission('clients.view_all')
     AND EXISTS (
       SELECT 1
       FROM pg_catalog.unnest(p_client_ids) AS requested(client_id)
       WHERE requested.client_id IS NULL
          OR NOT private.is_assigned_client(requested.client_id)
     ) THEN
    RAISE EXCEPTION 'One or more clients are outside the caller assignment scope'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.client_assignments AS ca
     SET unassigned_at = pg_catalog.now()
    FROM public.clients AS c
   WHERE c.id = ca.client_id
     AND c.id = ANY(p_client_ids)
     AND c.is_archived = false
     AND ca.unassigned_at IS NULL;

  WITH updated_clients AS (
    UPDATE public.clients AS c
       SET assigned_to_user_id = p_employee_uid,
           updated_at = pg_catalog.now()
     WHERE c.id = ANY(p_client_ids)
       AND c.is_archived = false
    RETURNING c.id
  )
  INSERT INTO public.client_assignments (
    client_id, employee_uid, assigned_by_uid, assignment_note
  )
  SELECT id, p_employee_uid, v_actor_uid, p_note
    FROM updated_clients;

  GET DIAGNOSTICS v_affected = ROW_COUNT;
  RETURN v_affected;
END;
$function$;

REVOKE ALL ON FUNCTION public.assign_clients_bulk(uuid[], text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assign_clients_bulk(uuid[], text, text) TO authenticated;
