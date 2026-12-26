-- Static regression coverage for project-financial audit fields and subscription lifecycle.
begin;

do $$
declare
  v_project_guard text;
  v_subscription_guard text;
begin
  if not exists (
    select 1 from pg_catalog.pg_trigger t
    join pg_catalog.pg_class c on c.oid=t.tgrelid
    join pg_catalog.pg_namespace n on n.oid=c.relnamespace
    where t.tgname='project_financials_audit_guard'
      and n.nspname='public' and c.relname='project_financials'
      and not t.tgisinternal and t.tgenabled='O'
  ) then
    raise exception 'Project financial audit guard trigger is missing or disabled';
  end if;

  v_project_guard := pg_catalog.lower(pg_catalog.pg_get_functiondef(
    'private.guard_project_financial_audit_fields()'::pg_catalog.regprocedure
  ));
  if pg_catalog.strpos(v_project_guard, 'updated_by_uid') = 0
     or pg_catalog.strpos(v_project_guard, 'new.project_id is distinct from old.project_id') = 0
     or pg_catalog.strpos(v_project_guard, 'new.created_at is distinct from old.created_at') = 0
     or pg_catalog.strpos(v_project_guard, 'new.updated_at := pg_catalog.clock_timestamp()') = 0 then
    raise exception 'Project financial audit identity guard is incomplete';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_trigger t
    join pg_catalog.pg_class c on c.oid=t.tgrelid
    join pg_catalog.pg_namespace n on n.oid=c.relnamespace
    where t.tgname='client_subscriptions_lifecycle_guard'
      and n.nspname='public' and c.relname='client_subscriptions'
      and not t.tgisinternal and t.tgenabled='O'
  ) then
    raise exception 'Client subscription lifecycle guard trigger is missing or disabled';
  end if;

  v_subscription_guard := pg_catalog.lower(pg_catalog.pg_get_functiondef(
    'private.guard_client_subscription_lifecycle()'::pg_catalog.regprocedure
  ));
  if pg_catalog.strpos(v_subscription_guard, 'new.next_billing_date < new.start_date') = 0
     or pg_catalog.strpos(v_subscription_guard, 'old.status in (''cancelled'', ''expired'')') = 0
     or pg_catalog.strpos(v_subscription_guard, 'old.status = ''active'' and new.status in (''paused'', ''cancelled'', ''expired'')') = 0
     or pg_catalog.strpos(v_subscription_guard, 'old.status = ''paused'' and new.status in (''active'', ''cancelled'', ''expired'')') = 0
     or pg_catalog.strpos(v_subscription_guard, 'new.created_by_uid is distinct from old.created_by_uid') = 0 then
    raise exception 'Client subscription lifecycle or audit guard is incomplete';
  end if;
end;
$$;

rollback;
