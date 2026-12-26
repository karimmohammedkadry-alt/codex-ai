-- Static catalog regression for the scoped task deletion policy.
-- Run only after the migration is applied to an approved disposable database.

do $$
begin
  if exists (
    select 1
    from pg_catalog.pg_policies
    where schemaname = 'public'
      and tablename = 'tasks'
      and policyname = 'tasks_delete_permission'
  ) then
    raise exception 'Legacy permissive task deletion policy must be absent';
  end if;

  if not exists (
    select 1
    from pg_catalog.pg_policies
    where schemaname = 'public'
      and tablename = 'tasks'
      and policyname = 'tasks_delete_team_manager'
      and cmd = 'DELETE'
      and qual like '%tasks.manage%'
      and qual like '%tasks.manage_team%'
  ) then
    raise exception 'Scoped team-manager task deletion policy is missing';
  end if;
end;
$$;
