begin;

-- Department is a profile on Member accounts, separate from Owner/Admin/Member system roles.
update public.app_users
set department = case lower(trim(department))
  when 'sales' then 'sales'
  when 'marketing' then 'marketing'
  when 'social' then 'social'
  when 'social media' then 'social'
  when 'page_management' then 'social'
  when 'page manager' then 'social'
  else department
end
where department is not null;

create table if not exists public.department_permissions (
  department_key text not null check (department_key in ('sales','marketing','social')),
  permission_key text not null references public.permissions(permission_key) on delete cascade,
  is_allowed boolean not null default false,
  primary key (department_key, permission_key)
);

alter table public.department_permissions enable row level security;
drop policy if exists department_permissions_read_active on public.department_permissions;
create policy department_permissions_read_active
on public.department_permissions
for select to authenticated
using (private.is_active_codex_user());

revoke all on public.department_permissions from public, anon, authenticated;
grant select on public.department_permissions to authenticated;

-- Every permission starts denied for each department; only explicitly listed
-- day-to-day capabilities are enabled. Owner remains unrestricted; Admin follows its role matrix.
insert into public.department_permissions(department_key, permission_key, is_allowed)
select d.department_key, p.permission_key,
  case
    when d.department_key = 'sales' then p.permission_key in (
      'home.view','clients.view','clients.update_assigned','crm.view','crm.manage',
      'tasks.view','tasks.manage','projects.view','reports.view','settings.view',
      'notifications.view','chat.view','attendance.view','targets.view','sales.view',
      'tickets.view','tickets.create'
    )
    when d.department_key = 'marketing' then p.permission_key in (
      'home.view','clients.view','crm.view','tasks.view','tasks.manage','projects.view',
      'reports.view','settings.view','notifications.view','chat.view','attendance.view',
      'targets.view','social.view','sales.view','knowledge.view'
    )
    when d.department_key = 'social' then p.permission_key in (
      'home.view','tasks.view','tasks.manage','projects.view','reports.view',
      'settings.view','notifications.view','chat.view','attendance.view','targets.view',
      'social.view','social.manage','knowledge.view'
    )
    else false
  end
from (values ('sales'),('marketing'),('social')) as d(department_key)
cross join public.permissions p
on conflict (department_key, permission_key)
do update set is_allowed = excluded.is_allowed;

-- Replace the existing private authorization helper used by RLS and the app.
-- Keep users.manage Owner-only and preserve individual overrides before department defaults.
create or replace function private.has_codex_permission(p_permission_key text)
returns boolean
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_role text := private.current_codex_role_key();
  v_department text;
  v_override boolean;
  v_default boolean;
begin
  if v_uid is null or v_role = 'disabled' then
    return false;
  end if;

  if p_permission_key = 'users.manage' then
    return v_role = 'owner';
  end if;

  if v_role = 'owner' then
    return true;
  end if;

  select o.is_allowed
    into v_override
    from public.user_permission_overrides o
   where o.firebase_uid = v_uid
     and o.permission_key = p_permission_key;

  if found then
    return v_override;
  end if;

  if v_role = 'member' then
    select u.department
      into v_department
      from public.app_users u
     where u.firebase_uid = v_uid
       and u.is_active = true;

    if v_department in ('sales','marketing','social') then
      select dp.is_allowed
        into v_default
        from public.department_permissions dp
       where dp.department_key = v_department
         and dp.permission_key = p_permission_key;

      if found then
        return v_default;
      end if;
    end if;
  end if;

  select rp.is_allowed
    into v_default
    from public.role_permissions rp
   where rp.role_key = v_role
     and rp.permission_key = p_permission_key;

  return coalesce(v_default, false);
end
$function$;

revoke all on function private.has_codex_permission(text) from public, anon;
grant execute on function private.has_codex_permission(text) to authenticated;

-- Optional contribution percentages for project team members.
create table if not exists public.project_member_contributions (
  project_id uuid not null,
  employee_uid text not null,
  contribution_percent numeric(5,2),
  assigned_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (project_id, employee_uid),
  constraint project_contribution_percent_range
    check (contribution_percent is null or contribution_percent between 0 and 100),
  constraint project_contribution_member_fk
    foreign key (project_id, employee_uid)
    references public.project_members(project_id, employee_uid) on delete cascade
);

-- Serialize all contribution changes for one project. The function is trigger-only
-- and runs as its owner so RLS on the parent project cannot block the row lock.
create or replace function public.guard_project_contribution_total()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_total numeric(7,2);
begin
  perform 1
    from public.projects
   where id = new.project_id
   for update;

  if not found then
    raise exception 'Project not found' using errcode = '23503';
  end if;

  select coalesce(sum(contribution_percent), 0)
    into v_total
    from public.project_member_contributions
   where project_id = new.project_id
     and employee_uid <> new.employee_uid;

  v_total := v_total + coalesce(new.contribution_percent, 0);

  if v_total > 100 then
    raise exception 'Project contribution percentages cannot exceed 100 (current total: %)', v_total
      using errcode = '23514';
  end if;

  new.updated_at := pg_catalog.now();
  return new;
end
$function$;

revoke all on function public.guard_project_contribution_total() from public, anon, authenticated;
drop trigger if exists trg_guard_project_contribution_total on public.project_member_contributions;
create trigger trg_guard_project_contribution_total
before insert or update of contribution_percent, project_id, employee_uid
on public.project_member_contributions
for each row
execute function public.guard_project_contribution_total();

alter table public.project_member_contributions enable row level security;

drop policy if exists project_member_contributions_read on public.project_member_contributions;
create policy project_member_contributions_read
on public.project_member_contributions
for select to authenticated
using (
  private.has_codex_permission('projects.view')
  and (
    private.has_codex_permission('projects.manage')
    or employee_uid = private.current_firebase_uid()
    or exists (
      select 1
        from public.projects p
       where p.id = project_member_contributions.project_id
         and p.owner_uid = private.current_firebase_uid()
    )
  )
);

-- Writes go through the guarded RPC below so the contribution set is replaced atomically.
revoke all on public.project_member_contributions from public, anon, authenticated;
grant select on public.project_member_contributions to authenticated;

create or replace function public.set_codex_user_department(
  p_target_uid text,
  p_department text
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_old_department text;
  v_actor_uid text := private.current_firebase_uid();
begin
  if v_actor_uid is null or private.current_codex_role_key() is distinct from 'owner' then
    raise exception 'Only an active Owner can change employee departments'
      using errcode = '42501';
  end if;

  if p_target_uid is null or p_target_uid = v_actor_uid then
    raise exception 'Invalid department target' using errcode = '22023';
  end if;

  if p_department is null or p_department not in ('sales','marketing','social') then
    raise exception 'Department must be sales, marketing, or social'
      using errcode = '22023';
  end if;

  if not exists (
    select 1
      from public.app_users
     where firebase_uid = p_target_uid
       and role = 'member'
       and is_active = true
  ) then
    raise exception 'Target must be an active Member account'
      using errcode = '22023';
  end if;

  select department
    into v_old_department
    from public.app_users
   where firebase_uid = p_target_uid;

  update public.app_users
     set department = p_department,
         updated_at = pg_catalog.now()
   where firebase_uid = p_target_uid;

  insert into public.audit_logs(
    actor_uid, action, entity_type, entity_id, before_data, after_data
  )
  values (
    v_actor_uid,
    'user.department.changed',
    'app_user',
    p_target_uid,
    jsonb_build_object('department', v_old_department),
    jsonb_build_object('department', p_department)
  );
end
$function$;

revoke all on function public.set_codex_user_department(text,text) from public, anon;
grant execute on function public.set_codex_user_department(text,text) to authenticated;

create or replace function public.set_project_member_contributions(
  p_project_id uuid,
  p_contributions jsonb
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_total numeric(7,2);
  v_row record;
  v_uid text;
  v_percent numeric(5,2);
  v_actor_uid text := private.current_firebase_uid();
begin
  if v_actor_uid is null or not private.has_codex_permission('projects.manage') then
    raise exception 'Project management permission required'
      using errcode = '42501';
  end if;

  if p_project_id is null
     or p_contributions is null
     or jsonb_typeof(p_contributions) is distinct from 'array' then
    raise exception 'Invalid project contribution payload'
      using errcode = '22023';
  end if;

  if exists (
    select 1
      from jsonb_array_elements(p_contributions) as entries(item)
     where jsonb_typeof(item) is distinct from 'object'
  ) then
    raise exception 'Every contribution entry must be an object'
      using errcode = '22023';
  end if;

  if exists (
    select 1
      from jsonb_array_elements(p_contributions) as entries(item)
     where nullif(trim(item->>'employee_uid'), '') is null
  ) then
    raise exception 'Every contribution requires an employee UID'
      using errcode = '22023';
  end if;

  if exists (
    select item->>'employee_uid'
      from jsonb_array_elements(p_contributions) as entries(item)
     group by item->>'employee_uid'
    having count(*) > 1
  ) then
    raise exception 'Duplicate project member in contribution payload'
      using errcode = '22023';
  end if;

  perform 1
    from public.projects
   where id = p_project_id
   for update;

  if not found then
    raise exception 'Project not found' using errcode = '23503';
  end if;

  select coalesce(sum(nullif(item->>'contribution_percent','')::numeric), 0)
    into v_total
    from jsonb_array_elements(p_contributions) as entries(item);

  if v_total < 0 or v_total > 100 then
    raise exception 'Project contribution percentages must total between 0 and 100'
      using errcode = '23514';
  end if;

  -- Replace the complete set inside this transaction so valid rebalances do not
  -- fail because an old share temporarily overlaps a new share.
  delete from public.project_member_contributions
   where project_id = p_project_id;

  for v_row in
    select *
      from jsonb_to_recordset(p_contributions)
           as x(employee_uid text, contribution_percent numeric)
  loop
    v_uid := v_row.employee_uid;
    v_percent := v_row.contribution_percent;

    if v_uid is null or not exists (
      select 1
        from public.project_members pm
       where pm.project_id = p_project_id
         and pm.employee_uid = v_uid
    ) then
      raise exception 'Every contribution must belong to a current project member'
        using errcode = '23503';
    end if;

    if v_percent is not null and (v_percent < 0 or v_percent > 100) then
      raise exception 'Each contribution percentage must be between 0 and 100'
        using errcode = '23514';
    end if;

    insert into public.project_member_contributions(
      project_id, employee_uid, contribution_percent, assigned_by_uid
    )
    values (
      p_project_id, v_uid, v_percent, v_actor_uid
    )
    on conflict (project_id, employee_uid)
    do update set
      contribution_percent = excluded.contribution_percent,
      assigned_by_uid = excluded.assigned_by_uid,
      updated_at = pg_catalog.now();
  end loop;
end
$function$;

revoke all on function public.set_project_member_contributions(uuid,jsonb) from public, anon;
grant execute on function public.set_project_member_contributions(uuid,jsonb) to authenticated;

commit;
