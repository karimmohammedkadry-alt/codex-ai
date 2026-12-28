-- Restore caller-privilege execution after the invoice batching update.
-- The RPC retains its explicit active-account and finance permission checks,
-- while RLS and table grants remain enforced for the invoking user.

begin;

alter function public.create_codex_invoice_from_quotation(uuid, jsonb)
  security invoker;

alter function public.update_codex_sales_quotation_status(uuid, text)
  security invoker;

alter function public.update_codex_sales_opportunity(uuid, text, text)
  security invoker;

do $verification$
declare
  v_is_definer boolean;
  v_quote_status_definer boolean;
  v_opportunity_definer boolean;
  v_definition text;
  v_quote_status_definition text;
  v_opportunity_definition text;
begin
  select p.prosecdef
    into v_is_definer
    from pg_catalog.pg_proc p
   where p.oid = 'public.create_codex_invoice_from_quotation(uuid,jsonb)'::regprocedure;

  if v_is_definer is distinct from false then
    raise exception 'Invoice-from-quotation RPC must remain SECURITY INVOKER';
  end if;

  select p.prosecdef
    into v_opportunity_definer
    from pg_catalog.pg_proc p
   where p.oid = 'public.update_codex_sales_opportunity(uuid,text,text)'::regprocedure;

  if v_opportunity_definer is distinct from false then
    raise exception 'Sales opportunity update RPC must remain SECURITY INVOKER';
  end if;

  select p.prosecdef
    into v_quote_status_definer
    from pg_catalog.pg_proc p
   where p.oid = 'public.update_codex_sales_quotation_status(uuid,text)'::regprocedure;

  if v_quote_status_definer is distinct from false then
    raise exception 'Quotation status RPC must remain SECURITY INVOKER';
  end if;

  select pg_catalog.pg_get_functiondef(
    'public.create_codex_invoice_from_quotation(uuid,jsonb)'::regprocedure
  ) into v_definition;

  select pg_catalog.pg_get_functiondef(
    'public.update_codex_sales_quotation_status(uuid,text)'::regprocedure
  ) into v_quote_status_definition;

  select pg_catalog.pg_get_functiondef(
    'public.update_codex_sales_opportunity(uuid,text,text)'::regprocedure
  ) into v_opportunity_definition;

  if position('private.is_active_codex_account()' in v_definition) = 0
     or position('finance.view' in v_definition) = 0
     or position('finance.manage' in v_definition) = 0
     or position('codex.invoice_items_batch_rpc' in v_definition) = 0 then
    raise exception 'Invoice-from-quotation RPC is missing its actor, permission, or batch safeguards';
  end if;

  if position('private.is_active_codex_account()' in v_quote_status_definition) = 0
     or position('sales.create_own' in v_quote_status_definition) = 0
     or position('Africa/Cairo' in v_quote_status_definition) = 0 then
    raise exception 'Quotation status RPC is missing its actor, own-sales, or Cairo-date safeguards';
  end if;

  if position('private.is_active_codex_account()' in v_opportunity_definition) = 0
     or position('sales.create_own' in v_opportunity_definition) = 0
     or position('Only sales managers may reassign opportunity ownership' in v_opportunity_definition) = 0 then
    raise exception 'Opportunity update RPC is missing its actor, own-sales, or manager-only ownership safeguards';
  end if;

  if has_function_privilege('anon',
       'public.create_codex_invoice_from_quotation(uuid,jsonb)', 'EXECUTE')
     or not has_function_privilege('authenticated',
       'public.create_codex_invoice_from_quotation(uuid,jsonb)', 'EXECUTE')
     or has_function_privilege('anon',
       'public.update_codex_sales_quotation_status(uuid,text)', 'EXECUTE')
     or not has_function_privilege('authenticated',
       'public.update_codex_sales_quotation_status(uuid,text)', 'EXECUTE')
     or has_function_privilege('anon',
       'public.update_codex_sales_opportunity(uuid,text,text)', 'EXECUTE')
     or not has_function_privilege('authenticated',
       'public.update_codex_sales_opportunity(uuid,text,text)', 'EXECUTE') then
    raise exception 'Sales quotation RPC grants are invalid';
  end if;
end;
$verification$;

commit;
