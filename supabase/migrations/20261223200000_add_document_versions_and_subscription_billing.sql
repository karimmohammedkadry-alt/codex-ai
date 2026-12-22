-- Contract document version history and idempotent subscription invoice generation.
-- This migration is source-only until explicitly applied to a database.

begin;

alter table public.contract_documents
  add column if not exists version_group_id uuid not null default gen_random_uuid(),
  add column if not exists version_number integer not null default 1,
  add column if not exists previous_version_id uuid null
    references public.contract_documents(id) on delete set null,
  add column if not exists is_current boolean not null default true;

alter table public.contract_documents
  drop constraint if exists contract_documents_version_number_check;
alter table public.contract_documents
  add constraint contract_documents_version_number_check
  check (version_number >= 1);

create unique index if not exists contract_documents_version_group_number_uidx
  on public.contract_documents(version_group_id, version_number);

create unique index if not exists contract_documents_one_current_version_uidx
  on public.contract_documents(version_group_id)
  where is_current;

create index if not exists contract_documents_previous_version_idx
  on public.contract_documents(previous_version_id)
  where previous_version_id is not null;

create or replace function private.guard_contract_document_version()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_previous public.contract_documents%rowtype;
begin
  if tg_op = 'UPDATE' then
    if new.contract_id is distinct from old.contract_id
       or new.storage_path is distinct from old.storage_path
       or new.version_group_id is distinct from old.version_group_id
       or new.version_number is distinct from old.version_number
       or new.previous_version_id is distinct from old.previous_version_id
       or new.uploaded_by_uid is distinct from old.uploaded_by_uid
       or new.created_at is distinct from old.created_at then
      raise exception 'Contract document version identity is immutable';
    end if;
    return new;
  end if;

  if new.previous_version_id is not null then
    select *
      into v_previous
      from public.contract_documents
     where id = new.previous_version_id
     for update;

    if not found then
      raise exception 'Previous contract document version was not found';
    end if;
    if v_previous.contract_id is distinct from new.contract_id then
      raise exception 'Document versions must belong to the same contract';
    end if;
    if not v_previous.is_current then
      raise exception 'A new version must be based on the current document version';
    end if;

    new.version_group_id := v_previous.version_group_id;
    new.version_number := v_previous.version_number + 1;
    new.is_current := true;

    update public.contract_documents
       set is_current = false
     where id = v_previous.id;
  else
    if new.version_group_id is null then
      raise exception 'A document version group is required';
    end if;
    new.version_number := 1;
    new.is_current := true;
  end if;

  return new;
end;
$function$;

drop trigger if exists contract_document_version_guard on public.contract_documents;
create trigger contract_document_version_guard
before insert or update on public.contract_documents
for each row execute function private.guard_contract_document_version();

create or replace function private.prevent_contract_document_history_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if exists (
    select 1
      from public.contract_documents successor
     where successor.previous_version_id = old.id
  ) then
    raise exception 'A document version with a successor cannot be deleted';
  end if;
  return old;
end;
$function$;

drop trigger if exists contract_document_history_delete_guard on public.contract_documents;
create trigger contract_document_history_delete_guard
before delete on public.contract_documents
for each row execute function private.prevent_contract_document_history_delete();

revoke all on function private.guard_contract_document_version() from public, anon, authenticated;
revoke all on function private.prevent_contract_document_history_delete() from public, anon, authenticated;
grant execute on function private.guard_contract_document_version() to service_role;
grant execute on function private.prevent_contract_document_history_delete() to service_role;

alter table public.client_invoices
  add column if not exists subscription_id uuid null
    references public.client_subscriptions(id) on delete set null,
  add column if not exists billing_period_start date null,
  add column if not exists billing_period_end date null;

alter table public.client_invoices
  drop constraint if exists client_invoices_subscription_period_check;
alter table public.client_invoices
  add constraint client_invoices_subscription_period_check
  check (
    (subscription_id is null and billing_period_start is null and billing_period_end is null)
    or
    (subscription_id is not null
      and billing_period_start is not null
      and billing_period_end is not null
      and billing_period_end >= billing_period_start)
  );

create unique index if not exists client_invoices_subscription_period_uidx
  on public.client_invoices(subscription_id, billing_period_start)
  where subscription_id is not null;

create or replace function private.generate_due_subscription_invoices(
  p_as_of date default ((pg_catalog.now() at time zone 'Africa/Cairo')::date)
)
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_subscription public.client_subscriptions%rowtype;
  v_period_start date;
  v_period_end date;
  v_next_start date;
  v_months integer;
  v_target_month date;
  v_target_month_end date;
  v_invoice_id uuid;
  v_created_count integer := 0;
  v_invoice_number text;
begin
  if p_as_of is null then
    raise exception 'p_as_of is required';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('codex_subscription_invoice_generation'));

  for v_subscription in
    select *
      from public.client_subscriptions
     where status = 'active'
       and next_billing_date <= p_as_of
     order by next_billing_date, id
     for update skip locked
  loop
    v_period_start := v_subscription.next_billing_date;

    if v_subscription.end_date is not null
       and v_period_start > v_subscription.end_date then
      update public.client_subscriptions
         set status = 'expired',
             updated_at = pg_catalog.clock_timestamp()
       where id = v_subscription.id;
      continue;
    end if;

    v_months := case v_subscription.billing_interval
      when 'monthly' then 1
      when 'quarterly' then 3
      when 'yearly' then 12
      else null
    end;

    if v_months is null then
      raise exception 'Unsupported billing interval for subscription %', v_subscription.id;
    end if;

    -- Preserve the original day-of-month anchor (e.g. Jan 31 -> Feb 28 -> Mar 31)
    -- instead of allowing short months to permanently shift future renewals.
    v_target_month := pg_catalog.date_trunc(
      'month',
      v_period_start + pg_catalog.make_interval(months => v_months)
    )::date;
    v_target_month_end := (v_target_month + interval '1 month - 1 day')::date;
    v_next_start := v_target_month
      + least(
          extract(day from v_subscription.start_date)::integer,
          extract(day from v_target_month_end)::integer
        ) - 1;

    v_period_end := v_next_start - 1;
    if v_subscription.end_date is not null then
      v_period_end := least(v_period_end, v_subscription.end_date);
    end if;

    v_invoice_number := 'SUB-' || pg_catalog.to_char(v_period_start, 'YYYYMMDD')
      || '-' || pg_catalog.upper(pg_catalog.left(pg_catalog.replace(v_subscription.id::text, '-', ''), 8));

    v_invoice_id := null;
    insert into public.client_invoices (
      client_id, invoice_number, status, currency, issue_date, due_date,
      subtotal, discount_amount, tax_amount, total_amount, paid_amount,
      notes, created_by_uid, subscription_id, billing_period_start, billing_period_end
    ) values (
      v_subscription.client_id, v_invoice_number, 'draft', v_subscription.currency,
      p_as_of, p_as_of + 7, v_subscription.amount, 0, 0, v_subscription.amount, 0,
      'Subscription renewal: ' || v_subscription.service_name,
      v_subscription.created_by_uid, v_subscription.id, v_period_start, v_period_end
    )
    on conflict (subscription_id, billing_period_start)
      where subscription_id is not null
      do nothing
    returning id into v_invoice_id;

    if v_invoice_id is not null then
      insert into public.client_invoice_items (
        invoice_id, description, quantity, unit_price, line_total
      ) values (
        v_invoice_id,
        v_subscription.service_name || ' (' ||
          pg_catalog.to_char(v_period_start, 'YYYY-MM-DD') || ' – ' ||
          pg_catalog.to_char(v_period_end, 'YYYY-MM-DD') || ')',
        1, v_subscription.amount, v_subscription.amount
      );
      v_created_count := v_created_count + 1;
    end if;

    update public.client_subscriptions
       set next_billing_date = v_next_start,
           status = case
             when end_date is not null and v_next_start > end_date then 'expired'
             else status
           end,
           updated_at = pg_catalog.clock_timestamp()
     where id = v_subscription.id;
  end loop;

  return v_created_count;
end;
$function$;

revoke all on function private.generate_due_subscription_invoices(date) from public, anon, authenticated;
grant execute on function private.generate_due_subscription_invoices(date) to service_role;

do $schedule$
declare
  v_job_id bigint;
begin
  if to_regclass('cron.job') is not null then
    for v_job_id in
      select jobid from cron.job where jobname = 'codex-subscription-invoice-generation'
    loop
      perform cron.unschedule(v_job_id);
    end loop;

    perform cron.schedule(
      'codex-subscription-invoice-generation',
      '15 0 * * *',
      $$select private.generate_due_subscription_invoices((pg_catalog.now() at time zone 'Africa/Cairo')::date);$$
    );
  end if;
end;
$schedule$;

commit;
