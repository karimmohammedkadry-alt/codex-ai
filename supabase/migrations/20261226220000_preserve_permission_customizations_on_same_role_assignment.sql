-- Treat assigning the current role as a no-op.
-- Do not erase valid per-user permission customizations when the role is unchanged.

CREATE OR REPLACE FUNCTION public.set_codex_user_role(p_target_uid text, p_role_key text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_old_role text;
  v_old_department text;
  v_new_department text;
  v_removed_overrides jsonb;
  v_removed_template uuid;
BEGIN
  IF private.current_codex_role_key() IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Only Owner can change user roles' USING errcode = '42501';
  END IF;
  IF p_target_uid IS NULL OR p_target_uid = private.current_firebase_uid() THEN
    RAISE EXCEPTION 'Owner cannot change their own role';
  END IF;
  IF p_role_key IS NULL OR p_role_key NOT IN ('admin', 'member') THEN
    RAISE EXCEPTION 'The role must be admin or member; Owner cannot be assigned';
  END IF;

  SELECT role, department INTO v_old_role, v_old_department
    FROM public.app_users
   WHERE firebase_uid = p_target_uid
   FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Target user does not exist'; END IF;
  IF v_old_role = 'owner' THEN RAISE EXCEPTION 'An existing Owner role cannot be changed'; END IF;

  -- Re-selecting the current role must not clear intentional custom permissions.
  IF v_old_role = p_role_key THEN
    RETURN;
  END IF;

  SELECT template_id INTO v_removed_template
    FROM public.user_permission_template_assignments
   WHERE firebase_uid = p_target_uid
   FOR UPDATE;

  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'permission_key', permission_key,
        'is_allowed', is_allowed
      ) ORDER BY permission_key
    ),
    '[]'::jsonb
  )
    INTO v_removed_overrides
    FROM public.user_permission_overrides
   WHERE firebase_uid = p_target_uid;

  DELETE FROM public.user_permission_overrides
   WHERE firebase_uid = p_target_uid;

  DELETE FROM public.user_permission_template_assignments
   WHERE firebase_uid = p_target_uid;

  v_new_department := CASE
    WHEN p_role_key = 'admin' THEN NULL
    WHEN v_old_department IN ('sales', 'marketing', 'social') THEN v_old_department
    ELSE NULL
  END;

  UPDATE public.app_users
     SET role = p_role_key,
         department = v_new_department,
         updated_at = pg_catalog.now()
   WHERE firebase_uid = p_target_uid;

  INSERT INTO public.audit_logs(
    actor_uid, action, entity_type, entity_id, before_data, after_data
  )
  VALUES (
    private.current_firebase_uid(),
    'user.role.changed',
    'app_user',
    p_target_uid,
    jsonb_build_object(
      'role', v_old_role,
      'department', v_old_department,
      'permission_overrides', v_removed_overrides,
      'permission_template_id', v_removed_template
    ),
    jsonb_build_object(
      'role', p_role_key,
      'department', v_new_department,
      'permission_overrides_cleared', true,
      'permission_template_cleared', true
    )
  );
END
$function$;
