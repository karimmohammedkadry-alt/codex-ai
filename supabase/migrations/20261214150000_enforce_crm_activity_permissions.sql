-- Align CRM activity RLS with the permissions enforced by the application.
-- The prior policies relied mainly on role names / client assignment and allowed
-- direct API calls to bypass crm.view, crm.manage, and crm.delete UI checks.

DROP POLICY IF EXISTS client_activities_select_scoped ON public.client_activities;
DROP POLICY IF EXISTS client_activities_select_permission ON public.client_activities;
CREATE POLICY client_activities_select_scoped
ON public.client_activities
FOR SELECT TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('crm.view')
  AND (
    private.has_codex_permission('clients.view_all')
    OR private.is_assigned_client(client_id)
  )
);

DROP POLICY IF EXISTS client_activities_insert_scoped ON public.client_activities;
DROP POLICY IF EXISTS client_activities_insert_permission ON public.client_activities;
CREATE POLICY client_activities_insert_scoped
ON public.client_activities
FOR INSERT TO authenticated
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('crm.view')
  AND private.has_codex_permission('crm.manage')
  AND private.has_codex_permission('clients.view')
  AND performed_by_uid = private.current_firebase_uid()
  AND (
    private.has_codex_permission('clients.view_all')
    OR private.is_assigned_client(client_id)
  )
);

DROP POLICY IF EXISTS client_activities_update_scoped ON public.client_activities;
DROP POLICY IF EXISTS client_activities_update_permission ON public.client_activities;
CREATE POLICY client_activities_update_scoped
ON public.client_activities
FOR UPDATE TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('crm.view')
  AND private.has_codex_permission('crm.manage')
  AND (
    private.has_codex_permission('clients.view_all')
    OR private.is_assigned_client(client_id)
  )
)
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('crm.view')
  AND private.has_codex_permission('crm.manage')
  AND (
    private.has_codex_permission('clients.view_all')
    OR private.is_assigned_client(client_id)
  )
);

DROP POLICY IF EXISTS client_activities_delete_admin_manager ON public.client_activities;
DROP POLICY IF EXISTS client_activities_delete_permission ON public.client_activities;
CREATE POLICY client_activities_delete_permission
ON public.client_activities
FOR DELETE TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('crm.view')
  AND private.has_codex_permission('crm.delete')
  AND (
    private.has_codex_permission('clients.view_all')
    OR private.is_assigned_client(client_id)
  )
);

-- Do not allow a caller to move an activity to another client or rewrite its
-- performer identity through a direct UPDATE. These are immutable ownership fields.
REVOKE UPDATE ON TABLE public.client_activities FROM PUBLIC, anon, authenticated;
GRANT UPDATE (
  activity_type,
  title,
  description,
  outcome,
  follow_up_status,
  priority,
  occurred_at,
  follow_up_at
) ON TABLE public.client_activities TO authenticated;
