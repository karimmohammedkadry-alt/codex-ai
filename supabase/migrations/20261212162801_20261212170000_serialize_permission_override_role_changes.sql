-- Serialize permission overrides against role changes and validate inputs.
CREATE OR REPLACE FUNCTION public.set_codex_user_permission(
  p_target_uid text,
  p_permission_key text,
  p_is_allowed boolean
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_before boolean;
  v_target_role text;
  v_target_active boolean;
BEGIN
  IF public.current_codex_role_key() <> 'owner' THEN
    RAISE EXCEPTION 'Only Owner can manage user permissions' USING errcode = '42501';
  END IF;
  IF p_permission_key IS NULL OR length(btrim(p_permission_key)) = 0 THEN
    RAISE EXCEPTION 'Permission key is required' USING errcode = '22023';
  END IF;
  IF p_is_allowed IS NULL THEN
    RAISE EXCEPTION 'Permission value must be true or false' USING errcode = '22023';
  END IF;
  IF p_permission_key = 'users.manage' THEN
    RAISE EXCEPTION 'users.manage is reserved for the Owner role and cannot be delegated'
      USING errcode = '42501';
  END IF;
  IF p_target_uid IS NULL OR p_target_uid = public.current_firebase_uid() THEN
    RAISE EXCEPTION 'Owner cannot edit their own permission overrides';
  END IF;

  -- Serialize against set_codex_user_role for this same account.
  SELECT role, is_active
    INTO v_target_role, v_target_active
    FROM public.app_users
   WHERE firebase_uid = p_target_uid
   FOR UPDATE;

  IF NOT FOUND OR NOT v_target_active OR v_target_role = 'owner' THEN
    RAISE EXCEPTION 'Target user must exist, be active, and not be an Owner';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.permissions WHERE permission_key = p_permission_key
  ) THEN
    RAISE EXCEPTION 'Unknown permission key';
  END IF;

  SELECT is_allowed INTO v_before
    FROM public.user_permission_overrides
   WHERE firebase_uid = p_target_uid AND permission_key = p_permission_key;

  INSERT INTO public.user_permission_overrides(firebase_uid, permission_key, is_allowed, granted_by)
  VALUES (p_target_uid, p_permission_key, p_is_allowed, public.current_firebase_uid())
  ON CONFLICT(firebase_uid, permission_key) DO UPDATE
    SET is_allowed = excluded.is_allowed, granted_by = excluded.granted_by, created_at = now();

  INSERT INTO public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  VALUES (
    public.current_firebase_uid(), 'permission.override.set', 'user_permission', p_target_uid,
    CASE WHEN v_before IS NULL THEN NULL
      ELSE jsonb_build_object('permission_key', p_permission_key, 'is_allowed', v_before) END,
    jsonb_build_object('permission_key', p_permission_key, 'is_allowed', p_is_allowed)
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.clear_codex_user_permission(
  p_target_uid text,
  p_permission_key text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_before boolean;
  v_target_role text;
BEGIN
  IF public.current_codex_role_key() <> 'owner' THEN
    RAISE EXCEPTION 'Only Owner can manage user permissions' USING errcode = '42501';
  END IF;
  IF p_permission_key IS NULL OR length(btrim(p_permission_key)) = 0 THEN
    RAISE EXCEPTION 'Permission key is required' USING errcode = '22023';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.permissions WHERE permission_key = p_permission_key) THEN
    RAISE EXCEPTION 'Unknown permission key';
  END IF;
  IF p_target_uid IS NULL OR p_target_uid = public.current_firebase_uid() THEN
    RAISE EXCEPTION 'Owner cannot edit their own permission overrides';
  END IF;

  -- Lock the target so a concurrent role promotion cannot race this check.
  SELECT role INTO v_target_role
    FROM public.app_users WHERE firebase_uid = p_target_uid FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Target user does not exist'; END IF;
  IF v_target_role = 'owner' THEN
    RAISE EXCEPTION 'Owner permission overrides are not applicable';
  END IF;

  DELETE FROM public.user_permission_overrides
   WHERE firebase_uid = p_target_uid AND permission_key = p_permission_key
   RETURNING is_allowed INTO v_before;

  IF FOUND THEN
    INSERT INTO public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
    VALUES (
      public.current_firebase_uid(), 'permission.override.cleared', 'user_permission', p_target_uid,
      jsonb_build_object('permission_key', p_permission_key, 'is_allowed', v_before), NULL
    );
  END IF;
END
$function$;

CREATE OR REPLACE FUNCTION public.set_codex_user_role(p_target_uid text, p_role_key text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_old_role text;
BEGIN
  IF public.current_codex_role_key() <> 'owner' THEN
    RAISE EXCEPTION 'Only Owner can change user roles' USING errcode = '42501';
  END IF;
  IF p_target_uid IS NULL OR p_target_uid = public.current_firebase_uid() THEN
    RAISE EXCEPTION 'Owner cannot change their own role';
  END IF;
  IF p_role_key IS NULL OR p_role_key NOT IN ('admin', 'member') THEN
    RAISE EXCEPTION 'The role must be admin or member; Owner cannot be assigned';
  END IF;

  SELECT role INTO v_old_role
    FROM public.app_users WHERE firebase_uid = p_target_uid FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Target user does not exist'; END IF;
  IF v_old_role = 'owner' THEN
    RAISE EXCEPTION 'An existing Owner role cannot be changed';
  END IF;

  UPDATE public.app_users SET role = p_role_key, updated_at = now()
   WHERE firebase_uid = p_target_uid;

  INSERT INTO public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  VALUES (
    public.current_firebase_uid(), 'user.role.changed', 'app_user', p_target_uid,
    jsonb_build_object('role', v_old_role), jsonb_build_object('role', p_role_key)
  );
END
$function$;