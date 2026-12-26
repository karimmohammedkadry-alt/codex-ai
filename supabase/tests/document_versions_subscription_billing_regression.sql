-- Regression checks for contract document versioning and subscription billing.
-- Read-only: this script asserts catalog state and does not mutate business data.

do $$
declare
  v_definition text;
  v_count integer;
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'contract_documents'
       and column_name = 'version_group_id'
  ) then
    raise exception 'contract_documents.version_group_id is missing';
  end if;

  if not exists (
    select 1 from pg_indexes
     where schemaname = 'public'
       and indexname = 'contract_documents_version_group_number_uidx'
  ) then
    raise exception 'Contract document version uniqueness index is missing';
  end if;

  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.contract_documents'::regclass
       and tgname = 'contract_document_version_guard'
       and not tgisinternal
  ) then
    raise exception 'Contract document version guard trigger is missing';
  end if;

  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.contract_documents'::regclass
       and tgname = 'contract_document_history_delete_guard'
       and not tgisinternal
  ) then
    raise exception 'Contract document history delete guard trigger is missing';
  end if;

  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'client_invoices'
       and column_name = 'subscription_id'
  ) or not exists (
    select 1 from pg_indexes
     where schemaname = 'public'
       and indexname = 'client_invoices_subscription_period_uidx'
  ) then
    raise exception 'Subscription invoice idempotency columns/index are missing';
  end if;

  if to_regprocedure('private.generate_due_subscription_invoices(date)') is null then
    raise exception 'Subscription invoice generator function is missing';
  end if;

  select pg_get_functiondef('private.generate_due_subscription_invoices(date)'::regprocedure)
    into v_definition;
  if position('on conflict' in lower(v_definition)) = 0
     or position('for update skip locked' in lower(v_definition)) = 0
     or position('make_interval' in lower(v_definition)) = 0 then
    raise exception 'Subscription invoice generator is missing idempotency or row locking';
  end if;

  if has_function_privilege('authenticated',
       'private.generate_due_subscription_invoices(date)', 'EXECUTE') then
    raise exception 'Authenticated role must not execute subscription invoice generator';
  end if;

  if to_regclass('cron.job') is not null then
    select count(*) into v_count
      from cron.job
     where jobname = 'codex-subscription-invoice-generation'
       and active;
    if v_count <> 1 then
      raise exception 'Expected exactly one active subscription invoice cron job, found %', v_count;
    end if;
  end if;
end;
$$;
