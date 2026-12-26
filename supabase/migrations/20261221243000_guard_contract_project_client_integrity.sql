-- Preserve the client relationship when converting an active contract into a project.
-- Also guard direct contract/project linking against cross-client associations.

alter table public.projects
  add column if not exists client_id uuid
  references public.clients(id) on delete set null;

create index if not exists projects_client_id_idx
  on public.projects(client_id)
  where client_id is not null;

create or replace function private.guard_codex_contract_project_client()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_project_client_id uuid;
begin
  if new.project_id is null then
    return new;
  end if;

  select p.client_id
    into v_project_client_id
    from public.projects p
   where p.id = new.project_id
   for update;

  if not found then
    raise exception 'Linked project does not exist'
      using errcode = '23503';
  end if;

  if v_project_client_id is not null
     and v_project_client_id <> new.client_id then
    raise exception 'Contract and project must belong to the same client'
      using errcode = '23514';
  end if;

  if v_project_client_id is null then
    if exists (
      select 1
        from public.client_contracts c
       where c.project_id = new.project_id
         and c.client_id <> new.client_id
         and (tg_op = 'INSERT' or c.id <> new.id)
    ) then
      raise exception 'Project is already linked to a contract for another client'
        using errcode = '23514';
    end if;

    update public.projects
       set client_id = new.client_id,
           updated_at = pg_catalog.now()
     where id = new.project_id
       and client_id is null;
  end if;

  return new;
end;
$function$;

revoke all on function private.guard_codex_contract_project_client()
  from public, anon, authenticated;

drop trigger if exists codex_contract_project_client_guard
  on public.client_contracts;
create trigger codex_contract_project_client_guard
before insert or update of client_id, project_id
on public.client_contracts
for each row
execute function private.guard_codex_contract_project_client();

create or replace function private.guard_codex_project_client_change()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if new.client_id is distinct from old.client_id
     and exists (
       select 1
         from public.client_contracts c
        where c.project_id = new.id
          and c.client_id is distinct from new.client_id
     ) then
    raise exception 'Project client cannot be changed while linked contracts belong to another client'
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

revoke all on function private.guard_codex_project_client_change()
  from public, anon, authenticated;

drop trigger if exists codex_project_client_change_guard
  on public.projects;
create trigger codex_project_client_change_guard
before update of client_id on public.projects
for each row
execute function private.guard_codex_project_client_change();

create or replace function public.create_project_from_contract(p_contract_id uuid)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  c public.client_contracts%rowtype;
  v_uid text;
  v_project_id uuid;
begin
  v_uid := public.current_firebase_uid();

  if v_uid is null
     or not public.is_active_codex_user()
     or not public.has_codex_permission('contracts.manage')
     or not public.has_codex_permission('projects.manage') then
    raise exception 'Insufficient permissions to convert contract to project'
      using errcode = '42501';
  end if;

  select *
    into c
    from public.client_contracts
   where id = p_contract_id
   for update;

  if not found then
    raise exception 'Contract not found'
      using errcode = 'P0002';
  end if;

  if c.status <> 'active' then
    raise exception 'Only active contracts can be converted to projects'
      using errcode = '23514';
  end if;

  if c.project_id is not null then
    raise exception 'This contract is already linked to a project'
      using errcode = '23505';
  end if;

  insert into public.projects(
    name, description, status, priority, start_date,
    client_id, owner_uid, created_by_uid
  )
  values (
    c.title,
    coalesce(c.description, 'Project created from contract ' || coalesce(c.contract_number, c.id::text)),
    'planned',
    'medium',
    current_date,
    c.client_id,
    v_uid,
    v_uid
  )
  returning id into v_project_id;

  update public.client_contracts
     set project_id = v_project_id,
         updated_at = pg_catalog.now()
   where id = p_contract_id;

  return v_project_id;
end;
$function$;

revoke all on function public.create_project_from_contract(uuid)
  from public, anon;
grant execute on function public.create_project_from_contract(uuid)
  to authenticated;

do $verification$
begin
  if not exists (
    select 1 from pg_catalog.pg_attribute
     where attrelid = 'public.projects'::pg_catalog.regclass
       and attname = 'client_id'
       and not attisdropped
  ) then
    raise exception 'projects.client_id was not created';
  end if;

  if not exists (
    select 1
      from pg_catalog.pg_trigger t
      join pg_catalog.pg_class c on c.oid = t.tgrelid
      join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where t.tgname = 'codex_contract_project_client_guard'
       and n.nspname = 'public'
       and c.relname = 'client_contracts'
       and not t.tgisinternal
       and t.tgenabled = 'O'
  ) then
    raise exception 'Contract/project client guard is missing or disabled';
  end if;

  if pg_catalog.strpos(
       pg_catalog.lower(pg_catalog.pg_get_functiondef(
         'public.create_project_from_contract(uuid)'::pg_catalog.regprocedure
       )),
       'c.client_id'
     ) = 0 then
    raise exception 'Contract conversion does not propagate client ownership';
  end if;
end;
$verification$;
