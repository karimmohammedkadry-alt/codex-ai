
CREATE OR REPLACE FUNCTION private.is_active_codex_user()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT private.is_active_codex_account();
$function$;

CREATE OR REPLACE FUNCTION public.create_project_from_contract(p_contract_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO ''
AS $function$
DECLARE
  c public.client_contracts%ROWTYPE;
  v_uid text;
  v_project_id uuid;
BEGIN
  v_uid := private.current_firebase_uid();

  IF v_uid IS NULL
     OR NOT private.is_active_codex_account()
     OR NOT private.has_codex_permission('contracts.manage')
     OR NOT private.has_codex_permission('projects.manage') THEN
    RAISE EXCEPTION 'Insufficient permissions to convert contract to project'
      USING ERRCODE = '42501';
  END IF;

  IF p_contract_id IS NULL THEN
    RAISE EXCEPTION 'Contract ID is required'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
    INTO c
    FROM public.client_contracts
   WHERE id = p_contract_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Contract not found'
      USING ERRCODE = 'P0002';
  END IF;

  IF c.status <> 'active' THEN
    RAISE EXCEPTION 'Only active contracts can be converted to projects'
      USING ERRCODE = '23514';
  END IF;

  IF c.project_id IS NOT NULL THEN
    RAISE EXCEPTION 'This contract is already linked to a project'
      USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.projects (
    name, description, status, priority, start_date,
    client_id, owner_uid, created_by_uid
  )
  VALUES (
    c.title,
    COALESCE(c.description, 'Project created from contract ' || COALESCE(c.contract_number, c.id::text)),
    'planned',
    'medium',
    CURRENT_DATE,
    c.client_id,
    v_uid,
    v_uid
  )
  RETURNING id INTO v_project_id;

  UPDATE public.client_contracts
     SET project_id = v_project_id,
         updated_at = pg_catalog.now()
   WHERE id = p_contract_id;

  RETURN v_project_id;
END;
$function$;
