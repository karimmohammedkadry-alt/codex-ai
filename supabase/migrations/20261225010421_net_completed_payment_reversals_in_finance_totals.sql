create or replace function public.codex_finance_dashboard_totals()
returns table(metric_key text, currency text, total_amount numeric, record_count bigint)
language sql
stable
set search_path to 'pg_catalog', 'public', 'pg_temp'
as $function$
  with paid_net as (
    select
      p.id,
      upper(coalesce(nullif(p.currency, ''), 'EGP')) as currency,
      greatest(
        p.amount - coalesce(sum(r.amount) filter (where r.status = 'completed'), 0),
        0
      )::numeric as net_amount
    from public.client_payments p
    left join public.client_payment_reversals r
      on r.payment_id = p.id
    where p.status = 'paid'
    group by p.id, p.amount, p.currency
  )
  select
    'paid_payments'::text,
    n.currency,
    coalesce(sum(n.net_amount), 0)::numeric,
    count(*) filter (where n.net_amount > 0)::bigint
  from paid_net n
  group by n.currency

  union all

  select
    'pending_payments'::text,
    upper(coalesce(nullif(currency, ''), 'EGP')),
    coalesce(sum(amount), 0)::numeric,
    count(*)::bigint
  from public.client_payments
  where status = 'pending'
  group by upper(coalesce(nullif(currency, ''), 'EGP'))

  union all

  select
    'operational_expenses'::text,
    upper(coalesce(nullif(currency, ''), 'EGP')),
    coalesce(sum(amount), 0)::numeric,
    count(*)::bigint
  from public.operational_expenses
  group by upper(coalesce(nullif(currency, ''), 'EGP'));
$function$;

do $verification$
begin
  if not has_function_privilege('authenticated', 'public.codex_finance_dashboard_totals()', 'EXECUTE') then
    raise exception 'Authenticated finance dashboard access is missing';
  end if;
  if has_function_privilege('anon', 'public.codex_finance_dashboard_totals()', 'EXECUTE') then
    raise exception 'Anonymous finance dashboard access must remain revoked';
  end if;
  if (select prosecdef from pg_proc where oid='public.codex_finance_dashboard_totals()'::regprocedure) then
    raise exception 'Finance dashboard totals must remain SECURITY INVOKER';
  end if;
end;
$verification$;
