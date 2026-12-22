-- Harden project writes at the database boundary.
-- Project creator identity is immutable after insert.

begin;

create or replace function private.guard_codex_project_creator_identity()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if new.created_by_uid is distinct from old.created_by_uid then
    raise exception 'Project creator identity cannot be changed'
      using errcode = '42501';
  end if;
  return new;
end;
$function$;

revoke all on function private.guard_codex_project_creator_identity()
  from public, anon, authenticated;

drop trigger if exists codex_project_creator_identity_guard on public.projects;
create trigger codex_project_creator_identity_guard
before update of created_by_uid on public.projects
for each row
execute function private.guard_codex_project_creator_identity();

alter policy projects_insert
on public.projects
with check (
  private.is_active_codex_account()
  and private.has_codex_permission('projects.manage')
  and created_by_uid = private.current_firebase_uid()
);

alter policy projects_update
on public.projects
using (
  private.is_active_codex_account()
  and private.has_codex_permission('projects.manage')
)
with check (
  private.is_active_codex_account()
  and private.has_codex_permission('projects.manage')
);

alter policy projects_delete
on public.projects
using (
  private.is_active_codex_account()
  and private.has_codex_permission('projects.manage')
);

do $verification$
begin
  if not exists (
    select 1 from pg_catalog.pg_trigger t
    join pg_catalog.pg_class c on c.oid = t.tgrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relname = 'projects'
      and t.tgname = 'codex_project_creator_identity_guard'
      and not t.tgisinternal
  ) then
    raise exception 'Project creator identity trigger was not installed';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_policies
    where schemaname = 'public'
      and tablename = 'projects'
      and policyname = 'projects_insert'
      and with_check like '%created_by_uid = private.current_firebase_uid%'
  ) then
    raise exception 'Project insert creator check was not installed';
  end if;
end;
$verification$;

commit;
