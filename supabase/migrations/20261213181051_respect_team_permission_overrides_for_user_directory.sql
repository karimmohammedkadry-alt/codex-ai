-- Respect per-user permission overrides when exposing the employee directory.
-- Owners still retain access through private.has_codex_permission; admins no longer
-- bypass an explicit team.view=false override.
DROP POLICY IF EXISTS users_select_self_or_authorized ON public.app_users;

CREATE POLICY users_select_self_or_authorized
ON public.app_users
FOR SELECT
TO authenticated
USING (
  firebase_uid = private.current_firebase_uid()
  OR private.has_codex_permission('team.view'::text)
  OR private.has_codex_permission('users.manage'::text)
);
