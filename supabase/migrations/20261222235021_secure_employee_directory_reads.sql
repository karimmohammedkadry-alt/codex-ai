-- Restrict direct app_users reads to the current user or the Owner-only users.manage permission.
-- Attendance and reporting screens use a narrow, permission-checked directory RPC instead.
CREATE OR REPLACE FUNCTION public.get_codex_employee_directory()
RETURNS TABLE (
  firebase_uid text,
  full_name text,
  role text,
  job_title text,
  department text,
  is_active boolean,
  created_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_uid text := private.current_firebase_uid();
  v_can_view_all boolean;
BEGIN
  IF v_uid IS NULL OR NOT private.is_active_codex_account() THEN
    RAISE EXCEPTION 'Active CODEX account required'
      USING ERRCODE = '42501';
  END IF;

  v_can_view_all :=
    private.has_codex_permission('team.view')
    OR private.has_codex_permission('users.manage')
    OR private.has_codex_permission('attendance.manage')
    OR private.has_codex_permission('attendance.view_all')
    OR private.has_codex_permission('attendance.review')
    OR private.has_codex_permission('reports.view')
    OR private.has_codex_permission('reports.view_all');

  RETURN QUERY
  SELECT u.firebase_uid, u.full_name, u.role, u.job_title,
         u.department, u.is_active, u.created_at
  FROM public.app_users AS u
  WHERE v_can_view_all OR u.firebase_uid = v_uid
  ORDER BY u.full_name;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_codex_employee_directory() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_codex_employee_directory() TO authenticated;

DROP POLICY IF EXISTS users_select_self_or_authorized ON public.app_users;
CREATE POLICY users_select_self_or_authorized
ON public.app_users
FOR SELECT
TO authenticated
USING (
  firebase_uid = private.current_firebase_uid()
  OR private.has_codex_permission('users.manage'::text)
);
