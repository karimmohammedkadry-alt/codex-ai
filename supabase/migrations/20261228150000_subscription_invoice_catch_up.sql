-- Catch up missed subscription billing periods in bounded, idempotent batches.
-- This migration is source-only until explicitly applied to a database.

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
  v_periods_processed integer;
begin
  if p_as_of is null then
    raise exception 'p_as_of is required';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext('codex_subscription_invoice_generation')
  );

  for v_subscription in
    select *
      from public.client_subscriptions
     where status = 'active'
       and next_billing_date <= p_as_of
     order by next_billing_date, id
     for update skip locked
  loop
    v_period_start := v_subscription.next_billing_date;
    v_periods_processed := 0;

    -- Bound one subscription to 120 periods per invocation. Any older backlog
    -- remains due and is safely continued by the next scheduled invocation.
    loop
      exit when v_period_start > p_as_of;
      exit when v_periods_processed >= 120;

      if v_subscription.end_date is not null
         and v_period_start > v_subscription.end_date then
        update public.client_subscriptions
           set status = 'expired',
               updated_at = pg_catalog.clock_timestamp()
         where id = v_subscription.id;
        exit;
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

      -- Preserve the original day-of-month anchor (e.g. Jan 31 -> Feb 28 -> Mar 31).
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
        || '-' || pg_catalog.upper(
          pg_catalog.left(pg_catalog.replace(v_subscription.id::text, '-', ''), 8)
        );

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

      v_periods_processed := v_periods_processed + 1;

      update public.client_subscriptions
         set next_billing_date = v_next_start,
             status = case
               when end_date is not null and v_next_start > end_date then 'expired'
               else status
             end,
             updated_at = pg_catalog.clock_timestamp()
       where id = v_subscription.id;

      if v_subscription.end_date is not null
         and v_next_start > v_subscription.end_date then
        exit;
      end if;

      v_period_start := v_next_start;
    end loop;
  end loop;

  return v_created_count;
end;
$function$;

revoke all on function private.generate_due_subscription_invoices(date)
  from public, anon, authenticated;
grant execute on function private.generate_due_subscription_invoices(date)
  to service_role;
