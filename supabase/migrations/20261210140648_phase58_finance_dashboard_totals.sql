create or replace function public.codex_finance_dashboard_totals()
returns table (
  metric_key text,
  currency text,
  total_amount numeric,
  record_count bigint
)
language sql
stable
security invoker
set search_path = pg_catalog, public, pg_temp
as $function$
  select
    'paid_payments'::text,
    upper(coalesce(nullif(currency, ''), 'EGP')),
    coalesce(sum(amount), 0)::numeric,
    count(*)::bigint
  from public.client_payments
  where status = 'paid'
  group by upper(coalesce(nullif(currency, ''), 'EGP'))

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

revoke all on function public.codex_finance_dashboard_totals() from public, anon;
grant execute on function public.codex_finance_dashboard_totals() to authenticated;

comment on function public.codex_finance_dashboard_totals() is
  'Returns all-time finance dashboard totals grouped by currency. SECURITY INVOKER preserves table RLS for the calling user.';
