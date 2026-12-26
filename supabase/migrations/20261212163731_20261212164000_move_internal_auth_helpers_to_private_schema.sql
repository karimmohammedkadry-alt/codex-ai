CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA private TO authenticated, service_role;

ALTER FUNCTION public.current_codex_role() SET SCHEMA private;
ALTER FUNCTION public.current_codex_role_key() SET SCHEMA private;
ALTER FUNCTION public.current_firebase_uid() SET SCHEMA private;
ALTER FUNCTION public.has_codex_permission(text) SET SCHEMA private;
ALTER FUNCTION public.is_active_codex_user() SET SCHEMA private;
ALTER FUNCTION public.is_assigned_client(uuid) SET SCHEMA private;

DO $$
DECLARE r record; d text;
BEGIN
  FOR r IN
    SELECT p.oid, pg_get_functiondef(p.oid) AS definition
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname IN ('public','private') AND p.prokind = 'f'
  LOOP
    d := r.definition;
    d := replace(d, 'public.current_codex_role()', 'private.current_codex_role()');
    d := replace(d, 'public.current_codex_role_key()', 'private.current_codex_role_key()');
    d := replace(d, 'public.current_firebase_uid()', 'private.current_firebase_uid()');
    d := replace(d, 'public.has_codex_permission(', 'private.has_codex_permission(');
    d := replace(d, 'public.is_active_codex_user()', 'private.is_active_codex_user()');
    d := replace(d, 'public.is_assigned_client(', 'private.is_assigned_client(');
    IF d <> r.definition THEN EXECUTE d; END IF;
  END LOOP;
END $$;

REVOKE ALL ON FUNCTION private.current_codex_role() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.current_codex_role_key() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.current_firebase_uid() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.has_codex_permission(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.is_active_codex_user() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.is_assigned_client(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.current_codex_role() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.current_codex_role_key() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.current_firebase_uid() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.has_codex_permission(text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.is_active_codex_user() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.is_assigned_client(uuid) TO authenticated, service_role;