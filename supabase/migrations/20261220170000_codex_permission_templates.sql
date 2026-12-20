-- Reusable permission templates with a separate assignment layer.
-- Effective order: role -> department -> assigned template -> individual override.
-- Owner remains unconditional; users.manage is never template-delegable.
-- Development branch only: do not apply this migration to Production.

begin;

create table if not exists public.permission_templates (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 2 and 80),
  description text,
  department_key text check (
    department_key is null or department_key in ('sales','marketing','social')
  ),
  is_active boolean not null default true,
  archived_at timestamptz,
  created_by text not null references public.app_users(firebase_uid),
  updated_by text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((is_active and archived_at is null) or (not is_active and archived_at is not null))
);

create unique index if not exists permission_templates_active_name_uq
  on public.permission_templates (lower(name))
  where archived_at is null;

create table if not exists public.permission_template_items (
  template_id uuid not null references public.permission_templates(id) on delete cascade,
  permission_key text not null references public.permissions(permission_key) on update cascade on delete restrict,
  is_allowed boolean not null,
  primary key (template_id, permission_key),
  check (permission_key <> 'users.manage')
);

create table if not exists public.user_permission_template_assignments (
  firebase_uid text primary key references public.app_users(firebase_uid) on delete cascade,
  template_id uuid not null references public.permission_templates(id) on delete restrict,
  assigned_by text not null references public.app_users(firebase_uid),
  assigned_at timestamptz not null default now()
);

create index if not exists user_permission_template_assignments_template_idx
  on public.user_permission_template_assignments(template_id);

alter table public.permission_templates enable row level security;
alter table public.permission_template_items enable row level security;
alter table public.user_permission_template_assignments enable row level security;

drop policy if exists permission_templates_owner_read on public.permission_templates;
create policy permission_templates_owner_read on public.permission_templates
  for select to authenticated
  using (
    (private.current_codex_role_key() = 'owner' and private.is_active_codex_user())
    or exists (
      select 1
      from public.user_permission_template_assignments a
      join public.app_users u on u.firebase_uid = a.firebase_uid
      where a.template_id = permission_templates.id
        and a.firebase_uid = private.current_firebase_uid()
        and u.is_active = true
        and permission_templates.is_active = true
        and (permission_templates.department_key is null
          or permission_templates.department_key is not distinct from u.department)
    )
  );

drop policy if exists permission_template_items_scoped_read on public.permission_template_items;
create policy permission_template_items_scoped_read on public.permission_template_items
  for select to authenticated
  using (
    (private.current_codex_role_key() = 'owner' and private.is_active_codex_user())
    or exists (
      select 1
      from public.user_permission_template_assignments a
      join public.permission_templates t on t.id = a.template_id
      join public.app_users u on u.firebase_uid = a.firebase_uid
      where a.template_id = permission_template_items.template_id
        and a.firebase_uid = private.current_firebase_uid()
        and t.is_active = true and u.is_active = true
        and (t.department_key is null or t.department_key is not distinct from u.department)
    )
  );

drop policy if exists user_permission_template_assignments_scoped_read on public.user_permission_template_assignments;
create policy user_permission_template_assignments_scoped_read on public.user_permission_template_assignments
  for select to authenticated
  using (
    firebase_uid = private.current_firebase_uid()
    or (private.current_codex_role_key() = 'owner' and private.is_active_codex_user())
  );

revoke all on public.permission_templates,
  public.permission_template_items,
  public.user_permission_template_assignments from anon, authenticated;
grant select on public.permission_templates,
  public.permission_template_items,
  public.user_permission_template_assignments to authenticated;

create or replace function public.create_codex_permission_template(
  p_name text,
  p_description text,
  p_department_key text,
  p_permissions jsonb
) returns uuid
language plpgsql security definer set search_path = '' as $function$
declare
  v_actor text := private.current_firebase_uid();
  v_template_id uuid;
  v_item record;
begin
  if v_actor is null or private.current_codex_role_key() is distinct from 'owner' then
    raise exception 'Only an active Owner can manage permission templates' using errcode = '42501';
  end if;
  if p_name is null or length(btrim(p_name)) not between 2 and 80 then
    raise exception 'Template name must contain 2 to 80 characters' using errcode = '22023';
  end if;
  if p_department_key is not null and p_department_key not in ('sales','marketing','social') then
    raise exception 'Invalid template department' using errcode = '22023';
  end if;
  if p_permissions is null or pg_catalog.jsonb_typeof(p_permissions) <> 'object' then
    raise exception 'Template permissions must be a JSON object' using errcode = '22023';
  end if;
  if exists (
    select 1 from pg_catalog.jsonb_each(p_permissions) e
    where pg_catalog.jsonb_typeof(e.value) <> 'boolean'
       or e.key = 'users.manage'
       or not exists (select 1 from public.permissions p where p.permission_key = e.key)
  ) then
    raise exception 'Template contains an invalid or non-delegable permission' using errcode = '22023';
  end if;

  insert into public.permission_templates(name, description, department_key, created_by, updated_by)
  values (btrim(p_name), nullif(btrim(coalesce(p_description,'')),''), p_department_key, v_actor, v_actor)
  returning id into v_template_id;

  for v_item in select key, value from pg_catalog.jsonb_each(p_permissions)
  loop
    insert into public.permission_template_items(template_id, permission_key, is_allowed)
    values (v_template_id, v_item.key, (v_item.value #>> '{}')::boolean);
  end loop;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'permission.template.created', 'permission_template', v_template_id::text, null,
    pg_catalog.jsonb_build_object('name', btrim(p_name), 'department_key', p_department_key,
      'permission_count', (select count(*) from public.permission_template_items i where i.template_id = v_template_id)));
  return v_template_id;
end;
$function$;

create or replace function public.update_codex_permission_template(
  p_template_id uuid,
  p_name text,
  p_description text,
  p_department_key text,
  p_permissions jsonb
) returns void
language plpgsql security definer set search_path = '' as $function$
declare
  v_actor text := private.current_firebase_uid();
  v_before jsonb;
  v_item record;
begin
  if v_actor is null or private.current_codex_role_key() is distinct from 'owner' then
    raise exception 'Only an active Owner can manage permission templates' using errcode = '42501';
  end if;
  if p_template_id is null or p_name is null or length(btrim(p_name)) not between 2 and 80 then
    raise exception 'Invalid template id or name' using errcode = '22023';
  end if;
  if p_department_key is not null and p_department_key not in ('sales','marketing','social') then
    raise exception 'Invalid template department' using errcode = '22023';
  end if;
  if p_permissions is null or pg_catalog.jsonb_typeof(p_permissions) <> 'object' then
    raise exception 'Template permissions must be a JSON object' using errcode = '22023';
  end if;
  if exists (
    select 1 from pg_catalog.jsonb_each(p_permissions) e
    where pg_catalog.jsonb_typeof(e.value) <> 'boolean'
       or e.key = 'users.manage'
       or not exists (select 1 from public.permissions p where p.permission_key = e.key)
  ) then
    raise exception 'Template contains an invalid or non-delegable permission' using errcode = '22023';
  end if;

  select pg_catalog.jsonb_build_object('name', t.name, 'description', t.description,
      'department_key', t.department_key,
      'permissions', coalesce((select pg_catalog.jsonb_object_agg(i.permission_key, i.is_allowed)
        from public.permission_template_items i where i.template_id = t.id), '{}'::jsonb))
    into v_before
    from public.permission_templates t
   where t.id = p_template_id and t.is_active
   for update;
  if not found then raise exception 'Active permission template not found'; end if;

  if exists (
    select 1
      from public.user_permission_template_assignments a
      join public.app_users u on u.firebase_uid = a.firebase_uid
     where a.template_id = p_template_id
       and p_department_key is not null
       and u.department is distinct from p_department_key
  ) then
    raise exception 'Unassign users outside the new department before changing template scope'
      using errcode = '22023';
  end if;

  update public.permission_templates
     set name = btrim(p_name),
         description = nullif(btrim(coalesce(p_description,'')),''),
         department_key = p_department_key,
         updated_by = v_actor,
         updated_at = pg_catalog.now()
   where id = p_template_id;

  delete from public.permission_template_items where template_id = p_template_id;
  for v_item in select key, value from pg_catalog.jsonb_each(p_permissions)
  loop
    insert into public.permission_template_items(template_id, permission_key, is_allowed)
    values (p_template_id, v_item.key, (v_item.value #>> '{}')::boolean);
  end loop;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'permission.template.updated', 'permission_template', p_template_id::text, v_before,
    pg_catalog.jsonb_build_object('name', btrim(p_name), 'department_key', p_department_key,
      'permissions', p_permissions));
end;
$function$;

create or replace function public.archive_codex_permission_template(p_template_id uuid)
returns void
language plpgsql security definer set search_path = '' as $function$
declare
  v_actor text := private.current_firebase_uid();
  v_name text;
begin
  if v_actor is null or private.current_codex_role_key() is distinct from 'owner' then
    raise exception 'Only an active Owner can manage permission templates' using errcode = '42501';
  end if;
  update public.permission_templates
     set is_active = false, archived_at = pg_catalog.now(),
         updated_by = v_actor, updated_at = pg_catalog.now()
   where id = p_template_id and is_active
   returning name into v_name;
  if not found then raise exception 'Active permission template not found'; end if;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'permission.template.archived', 'permission_template', p_template_id::text,
    pg_catalog.jsonb_build_object('name', v_name, 'is_active', true),
    pg_catalog.jsonb_build_object('is_active', false));
end;
$function$;

create or replace function public.apply_codex_permission_template(
  p_target_uid text,
  p_template_id uuid
) returns void
language plpgsql security definer set search_path = '' as $function$
declare
  v_actor text := private.current_firebase_uid();
  v_role text;
  v_department text;
  v_active boolean;
  v_template_department text;
  v_previous uuid;
begin
  if v_actor is null or private.current_codex_role_key() is distinct from 'owner' then
    raise exception 'Only an active Owner can assign permission templates' using errcode = '42501';
  end if;
  if p_target_uid is null or p_target_uid = v_actor then
    raise exception 'Invalid permission template target' using errcode = '22023';
  end if;

  select role, department, is_active
    into v_role, v_department, v_active
    from public.app_users
   where firebase_uid = p_target_uid
   for update;
  if not found or not v_active or v_role = 'owner' then
    raise exception 'Target must be an active non-Owner account' using errcode = '22023';
  end if;

  select department_key into v_template_department
    from public.permission_templates
   where id = p_template_id and is_active
   for update;
  if not found then raise exception 'Active permission template not found'; end if;
  if v_template_department is not null and v_template_department is distinct from v_department then
    raise exception 'Template department does not match target user department' using errcode = '22023';
  end if;

  select template_id into v_previous
    from public.user_permission_template_assignments
   where firebase_uid = p_target_uid
   for update;

  insert into public.user_permission_template_assignments(firebase_uid, template_id, assigned_by, assigned_at)
  values (p_target_uid, p_template_id, v_actor, pg_catalog.now())
  on conflict(firebase_uid) do update
    set template_id = excluded.template_id,
        assigned_by = excluded.assigned_by,
        assigned_at = excluded.assigned_at;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'permission.template.assigned', 'app_user', p_target_uid,
    case when v_previous is null then null else pg_catalog.jsonb_build_object('template_id', v_previous) end,
    pg_catalog.jsonb_build_object('template_id', p_template_id));
end;
$function$;

create or replace function public.clear_codex_permission_template(p_target_uid text)
returns void
language plpgsql security definer set search_path = '' as $function$
declare
  v_actor text := private.current_firebase_uid();
  v_target_role text;
  v_previous uuid;
begin
  if v_actor is null or private.current_codex_role_key() is distinct from 'owner' then
    raise exception 'Only an active Owner can remove permission template assignments' using errcode = '42501';
  end if;
  if p_target_uid is null or p_target_uid = v_actor then
    raise exception 'Invalid permission template target' using errcode = '22023';
  end if;

  select role into v_target_role
    from public.app_users
   where firebase_uid = p_target_uid and role <> 'owner'
   for update;
  if not found then raise exception 'Target must be a non-Owner account'; end if;

  delete from public.user_permission_template_assignments
   where firebase_uid = p_target_uid
   returning template_id into v_previous;
  if found then
    insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
    values (v_actor, 'permission.template.cleared', 'app_user', p_target_uid,
      pg_catalog.jsonb_build_object('template_id', v_previous), null);
  end if;
end;
$function$;

revoke all on function public.create_codex_permission_template(text,text,text,jsonb) from public, anon;
revoke all on function public.update_codex_permission_template(uuid,text,text,text,jsonb) from public, anon;
revoke all on function public.archive_codex_permission_template(uuid) from public, anon;
revoke all on function public.apply_codex_permission_template(text,uuid) from public, anon;
revoke all on function public.clear_codex_permission_template(text) from public, anon;
grant execute on function public.create_codex_permission_template(text,text,text,jsonb) to authenticated;
grant execute on function public.update_codex_permission_template(uuid,text,text,text,jsonb) to authenticated;
grant execute on function public.archive_codex_permission_template(uuid) to authenticated;
grant execute on function public.apply_codex_permission_template(text,uuid) to authenticated;
grant execute on function public.clear_codex_permission_template(text) to authenticated;

-- The server-side permission resolver mirrors the client precedence. Individual
-- overrides remain highest priority and templates never replace their rows.
create or replace function private.has_codex_permission(p_permission_key text)
returns boolean
language plpgsql stable security definer set search_path = '' as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_role text := private.current_codex_role_key();
  v_department text;
  v_override boolean;
  v_template_allowed boolean;
  v_default boolean;
begin
  if v_uid is null or v_role = 'disabled' then return false; end if;
  if p_permission_key = 'users.manage' then return v_role = 'owner'; end if;
  if v_role = 'owner' then return true; end if;

  select o.is_allowed into v_override
    from public.user_permission_overrides o
   where o.firebase_uid = v_uid and o.permission_key = p_permission_key;
  if found then return v_override; end if;

  select u.department into v_department
    from public.app_users u
   where u.firebase_uid = v_uid and u.is_active = true;

  select i.is_allowed into v_template_allowed
    from public.user_permission_template_assignments a
    join public.permission_templates t on t.id = a.template_id and t.is_active = true
    join public.permission_template_items i on i.template_id = t.id
   where a.firebase_uid = v_uid
     and i.permission_key = p_permission_key
     and (t.department_key is null or t.department_key is not distinct from v_department);
  if found then return v_template_allowed; end if;

  if v_role = 'member' and v_department in ('sales','marketing','social') then
    select dp.is_allowed into v_default
      from public.department_permissions dp
     where dp.department_key = v_department and dp.permission_key = p_permission_key;
    if found then return v_default; end if;
  end if;

  select rp.is_allowed into v_default
    from public.role_permissions rp
   where rp.role_key = v_role and rp.permission_key = p_permission_key;
  return coalesce(v_default, false);
end;
$function$;

revoke all on function private.has_codex_permission(text) from public, anon;
grant execute on function private.has_codex_permission(text) to authenticated;

commit;
