-- Guard project-financial audit identity and subscription lifecycle invariants.

create or replace function private.guard_project_financial_audit_fields()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if auth.role() <> 'service_role' then
    if new.updated_by_uid is distinct from private.current_firebase_uid() then
      raise exception 'updated_by_uid must match the authenticated CODEX user';
    end if;
    if tg_op = 'UPDATE' and (
      new.project_id is distinct from old.project_id
      or new.created_at is distinct from old.created_at
    ) then
      raise exception 'Project financial identity and creation timestamp are immutable';
    end if;
  end if;

  new.updated_at := pg_catalog.clock_timestamp();
  return new;
end;
$function$;

drop trigger if exists project_financials_audit_guard on public.project_financials;
create trigger project_financials_audit_guard
before insert or update on public.project_financials
for each row execute function private.guard_project_financial_audit_fields();

revoke all on function private.guard_project_financial_audit_fields() from public, anon, authenticated;
grant execute on function private.guard_project_financial_audit_fields() to service_role;

create or replace function private.guard_client_subscription_lifecycle()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if new.next_billing_date < new.start_date then
    raise exception 'next_billing_date cannot be earlier than start_date';
  end if;

  if tg_op = 'INSERT' then
    if auth.role() <> 'service_role'
       and new.created_by_uid is distinct from private.current_firebase_uid() then
      raise exception 'created_by_uid must match the authenticated CODEX user';
    end if;
  else
    if auth.role() <> 'service_role' and (
      new.created_by_uid is distinct from old.created_by_uid
      or new.created_at is distinct from old.created_at
    ) then
      raise exception 'Subscription creator and creation timestamp are immutable';
    end if;

    if new.status is distinct from old.status then
      if old.status in ('cancelled', 'expired')
         or not (
           (old.status = 'active' and new.status in ('paused', 'cancelled', 'expired'))
           or (old.status = 'paused' and new.status in ('active', 'cancelled', 'expired'))
         ) then
        raise exception 'Invalid client subscription status transition: % -> %', old.status, new.status;
      end if;
    end if;
  end if;

  new.updated_at := pg_catalog.clock_timestamp();
  return new;
end;
$function$;

drop trigger if exists client_subscriptions_lifecycle_guard on public.client_subscriptions;
create trigger client_subscriptions_lifecycle_guard
before insert or update on public.client_subscriptions
for each row execute function private.guard_client_subscription_lifecycle();

revoke all on function private.guard_client_subscription_lifecycle() from public, anon, authenticated;
grant execute on function private.guard_client_subscription_lifecycle() to service_role;
