-- Replace legacy role-name client CRUD checks with the explicit permission model.
-- The app uses clients.manage, clients.update_assigned, and clients.delete;
-- the previous policies still relied on legacy admin/manager/employee role names.

DROP POLICY IF EXISTS clients_update_scoped ON public.clients;
DROP POLICY IF EXISTS clients_update_permission_scoped ON public.clients;
CREATE POLICY clients_update_scoped
ON public.clients
FOR UPDATE TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('clients.view')
  AND (
    private.has_codex_permission('clients.manage')
    OR (
      private.has_codex_permission('clients.update_assigned')
      AND NOT is_archived
      AND assigned_to_user_id = private.current_firebase_uid()
    )
  )
)
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('clients.view')
  AND (
    private.has_codex_permission('clients.manage')
    OR (
      private.has_codex_permission('clients.update_assigned')
      AND NOT is_archived
      AND assigned_to_user_id = private.current_firebase_uid()
    )
  )
);

DROP POLICY IF EXISTS clients_delete_admin_only ON public.clients;
DROP POLICY IF EXISTS clients_delete_permission ON public.clients;
CREATE POLICY clients_delete_permission
ON public.clients
FOR DELETE TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('clients.delete')
);

DROP POLICY IF EXISTS clients_insert_authorized ON public.clients;
DROP POLICY IF EXISTS clients_insert_authorized ON public.clients;
CREATE POLICY clients_insert_authorized
ON public.clients
FOR INSERT TO authenticated
WITH CHECK (
  private.is_active_codex_account()
  AND (
    private.has_codex_permission('clients.import')
    OR private.has_codex_permission('clients.manage')
  )
  AND created_by_user_id = private.current_firebase_uid()
);

-- Keep assignment changes behind the trusted assignment RPC and enforce the
-- explicit permission model for creator/archive metadata instead of old role labels.
CREATE OR REPLACE FUNCTION public.guard_client_assignment_fields()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.assigned_to_user_id IS NOT NULL
       AND current_user NOT IN ('postgres', 'service_role', 'supabase_admin') THEN
      RAISE EXCEPTION 'Client assignment must use the approved assignment RPC'
        USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.assigned_to_user_id IS DISTINCT FROM OLD.assigned_to_user_id
     AND current_user NOT IN ('postgres', 'service_role', 'supabase_admin') THEN
    RAISE EXCEPTION 'Client assignment must use the approved assignment RPC'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.created_by_user_id IS DISTINCT FROM OLD.created_by_user_id
     AND NOT private.has_codex_permission('clients.manage') THEN
    RAISE EXCEPTION 'Only users with clients.manage may correct client creator metadata'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.is_archived IS DISTINCT FROM OLD.is_archived
     AND NOT private.has_codex_permission('clients.manage') THEN
    RAISE EXCEPTION 'Only users with clients.manage may archive or restore clients'
      USING ERRCODE = '42501';
  END IF;

  NEW.updated_at = pg_catalog.now();
  RETURN NEW;
END;
$function$;
