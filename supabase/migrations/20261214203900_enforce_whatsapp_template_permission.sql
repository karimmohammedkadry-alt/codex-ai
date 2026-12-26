-- Template administration has its own permission key. Do not use crm.manage:
-- Member accounts may manage assigned-client CRM activity, but are not granted
-- whatsapp.manage by the default Owner/Admin/Member permission matrix.

DROP POLICY IF EXISTS whatsapp_templates_manage ON public.whatsapp_templates;
DROP POLICY IF EXISTS whatsapp_templates_insert ON public.whatsapp_templates;
DROP POLICY IF EXISTS whatsapp_templates_update ON public.whatsapp_templates;
DROP POLICY IF EXISTS whatsapp_templates_delete ON public.whatsapp_templates;

CREATE POLICY whatsapp_templates_insert_permission
ON public.whatsapp_templates
FOR INSERT TO authenticated
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('whatsapp.manage')
  AND created_by_uid = private.current_firebase_uid()
);

CREATE POLICY whatsapp_templates_update_permission
ON public.whatsapp_templates
FOR UPDATE TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('whatsapp.manage')
)
WITH CHECK (
  private.is_active_codex_account()
  AND private.has_codex_permission('whatsapp.manage')
);

CREATE POLICY whatsapp_templates_delete_permission
ON public.whatsapp_templates
FOR DELETE TO authenticated
USING (
  private.is_active_codex_account()
  AND private.has_codex_permission('whatsapp.manage')
);

-- Keep creator identity immutable when editing a template.
REVOKE UPDATE ON TABLE public.whatsapp_templates FROM PUBLIC, anon, authenticated;
GRANT UPDATE (
  name,
  purpose,
  body,
  is_active,
  updated_at
) ON TABLE public.whatsapp_templates TO authenticated;
