-- Catalog-level regression checks for the durable automation queue.
-- Run only after the migration is applied to an approved disposable database.

do $$
declare
  v_enqueue text;
  v_worker text;
  v_payment_trigger text;
begin
  if to_regclass('public.automation_runs') is null then
    raise exception 'automation_runs table is missing';
  end if;

  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'automation_runs'
      and column_name = 'event_key'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'automation_runs'
      and column_name = 'actions_snapshot'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'automation_runs'
      and column_name = 'attempt_count'
  ) then
    raise exception 'automation queue idempotency/snapshot/retry columns are missing';
  end if;

  if not exists (
    select 1 from pg_indexes
    where schemaname = 'public'
      and indexname = 'automation_runs_rule_event_key_uidx'
  ) then
    raise exception 'automation event idempotency index is missing';
  end if;

  v_enqueue := pg_get_functiondef(
    'codex_private.enqueue_automation_event()'::regprocedure
  );
  if position('insert into public.automation_runs' in lower(v_enqueue)) = 0
     or position('process_codex_automation_event' in lower(v_enqueue)) > 0
     or position('actions_snapshot' in lower(v_enqueue)) = 0
     or position('v_payload := to_jsonb(new)' in lower(v_enqueue)) > 0 then
    raise exception 'source trigger must enqueue immutable snapshots only';
  end if;

  if position('v_action_count > 5' in lower(
    pg_get_functiondef('public.validate_codex_automation_rule()'::regprocedure)
  )) = 0 then
    raise exception 'automation rule validator must enforce the five-action UI/runtime limit';
  end if;

  v_worker := pg_get_functiondef(
    'public.validate_codex_automation_rule()'::regprocedure
  );
  if position('v_allowed_keys' in lower(v_worker)) = 0
     or position('jsonb_each(new.conditions)' in lower(v_worker)) = 0
     or position('unsupported condition field' in lower(v_worker)) = 0
     or position('payments.received' in lower(v_worker)) = 0
     or position('contracts.activated' in lower(v_worker)) = 0
     or position('v_actual_type' in lower(v_worker)) = 0 then
    raise exception 'automation conditions must be restricted to typed fields emitted by each supported event';
  end if;

  if position('jsonb_each(r.conditions)' in lower(v_enqueue)) = 0 then
    raise exception 'enqueue trigger must evaluate configured exact-match conditions';
  end if;

  v_worker := pg_get_functiondef(
    'codex_private.process_automation_queue(integer)'::regprocedure
  );
  if position('for update skip locked' in lower(v_worker)) = 0
     or position('attempt_count' in lower(v_worker)) = 0
     or position('actions_snapshot' in lower(v_worker)) = 0
     or position('then ''failed''' in lower(v_worker)) = 0 then
    raise exception 'queue worker is missing locking, snapshots, or bounded retries';
  end if;

  v_enqueue := pg_get_functiondef(
    'codex_private.enqueue_automation_event()'::regprocedure
  );
  if position('tg_op = ' || quote_literal('insert') in lower(v_enqueue)) = 0
     or position('new.status = ' || quote_literal('paid') in lower(v_enqueue)) = 0 then
    raise exception 'payment INSERT paid event branch is missing';
  end if;

  select pg_get_triggerdef(t.oid)
    into v_payment_trigger
    from pg_trigger as t
   where t.tgrelid = 'public.client_payments'::regclass
     and t.tgname = 'codex_automation_payments_insert'
     and not t.tgisinternal;
  if v_payment_trigger is null
     or position('AFTER INSERT' in upper(v_payment_trigger)) = 0 then
    raise exception 'payment INSERT automation trigger is missing';
  end if;

  if not exists (
    select 1 from cron.job where jobname = 'codex-automation-queue'
  ) then
    raise exception 'scheduled automation queue worker is missing';
  end if;

  if has_function_privilege(
    'authenticated',
    'codex_private.process_automation_queue(integer)',
    'EXECUTE'
  ) then
    raise exception 'authenticated must not execute the private automation worker';
  end if;
end;
$$;
