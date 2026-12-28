-- Keep sales mutation RPCs under caller privileges where matching RLS policies exist.
-- Quote-to-invoice conversion intentionally remains SECURITY DEFINER: Finance users
-- may create an invoice from an accepted quotation without gaining broad sales-table
-- read access. Its active-account and finance.view + finance.manage checks are mandatory.

begin;

alter function public.update_codex_sales_quotation_status(uuid, text)
  security invoker;

alter function public.update_codex_sales_opportunity(uuid, text, text)
  security invoker;

create or replace function public.update_codex_sales_quotation_status(
  p_quotation_id uuid,
  p_status text
)
returns void
language plpgsql
security invoker
set search_path to ''
as $function$
declare
  v_actor text := private.current_firebase_uid();
  v_quote public.sales_quotations%rowtype;
  v_cairo_business_date date :=
    pg_catalog.timezone('Africa/Cairo', pg_catalog.now())::date;
begin
  if v_actor is null
     or not private.is_active_codex_account()
     or not (
       private.has_codex_permission('sales.manage')
       or private.has_codex_permission('sales.create_own')
     ) then
    raise exception 'Insufficient permissions to update quotations'
      using errcode = '42501';
  end if;

  if p_status not in ('draft', 'sent', 'accepted', 'rejected', 'expired') then
    raise exception 'Invalid quotation status'
      using errcode = '22023';
  end if;

  select * into v_quote
    from public.sales_quotations q
   where q.id = p_quotation_id
   for update;

  if not found then
    raise exception 'Quotation not found'
      using errcode = 'P0002';
  end if;

  if not private.has_codex_permission('sales.manage') then
    if v_quote.created_by_uid <> v_actor then
      raise exception 'Sales members may only update quotations they created'
        using errcode = '42501';
    end if;

    if v_quote.opportunity_id is not null
       and not exists (
         select 1 from public.sales_opportunities o
          where o.id = v_quote.opportunity_id
            and o.owner_uid = v_actor
       ) then
      raise exception 'Sales members may only transition quotations linked to opportunities assigned to themselves'
        using errcode = '42501';
    end if;
  end if;

  if p_status = 'accepted'
     and v_quote.valid_until is not null
     and v_quote.valid_until < v_cairo_business_date then
    raise exception 'Expired quotations cannot be accepted; extend the validity date first'
      using errcode = '22023';
  end if;

  if v_quote.status in ('accepted', 'rejected', 'expired')
     and p_status <> v_quote.status then
    raise exception 'A final quotation status cannot be changed'
      using errcode = '22023';
  end if;

  if v_quote.status = 'draft'
     and p_status not in ('draft', 'sent', 'rejected', 'expired') then
    raise exception 'Invalid quotation status transition'
      using errcode = '22023';
  end if;

  update public.sales_quotations
     set status = p_status,
         updated_at = pg_catalog.now()
   where id = p_quotation_id;

  if p_status = 'accepted' and v_quote.opportunity_id is not null then
    update public.sales_opportunities
       set stage = 'won',
           probability = 100,
           updated_at = pg_catalog.now()
     where id = v_quote.opportunity_id;
  end if;
end;
$function$;

do $verification$
declare
  v_invoice_definer boolean;
  v_quote_status_definer boolean;
  v_opportunity_definer boolean;
  v_invoice_definition text;
  v_quote_status_definition text;
  v_opportunity_definition text;
begin
  select p.prosecdef
    into v_invoice_definer
    from pg_catalog.pg_proc p
   where p.oid = 'public.create_codex_invoice_from_quotation(uuid,jsonb)'::regprocedure;

  if v_invoice_definer is distinct from true then
    raise exception 'Invoice-from-quotation RPC must retain its intentional SECURITY DEFINER boundary';
  end if;

  select p.prosecdef
    into v_quote_status_definer
    from pg_catalog.pg_proc p
   where p.oid = 'public.update_codex_sales_quotation_status(uuid,text)'::regprocedure;

  if v_quote_status_definer is distinct from false then
    raise exception 'Quotation status RPC must remain SECURITY INVOKER';
  end if;

  select p.prosecdef
    into v_opportunity_definer
    from pg_catalog.pg_proc p
   where p.oid = 'public.update_codex_sales_opportunity(uuid,text,text)'::regprocedure;

  if v_opportunity_definer is distinct from false then
    raise exception 'Sales opportunity update RPC must remain SECURITY INVOKER';
  end if;

  select pg_catalog.pg_get_functiondef(
    'public.create_codex_invoice_from_quotation(uuid,jsonb)'::regprocedure
  ) into v_invoice_definition;

  select pg_catalog.pg_get_functiondef(
    'public.update_codex_sales_quotation_status(uuid,text)'::regprocedure
  ) into v_quote_status_definition;

  select pg_catalog.pg_get_functiondef(
    'public.update_codex_sales_opportunity(uuid,text,text)'::regprocedure
  ) into v_opportunity_definition;

  if position('private.is_active_codex_account()' in v_invoice_definition) = 0
     or position('finance.view' in v_invoice_definition) = 0
     or position('finance.manage' in v_invoice_definition) = 0
     or position('client_invoice_items' in v_invoice_definition) = 0 then
    raise exception 'Invoice-from-quotation RPC is missing its actor, finance, or line-item safeguards';
  end if;

  if position('private.is_active_codex_account()' in v_quote_status_definition) = 0
     or position('sales.create_own' in v_quote_status_definition) = 0
     or position('Africa/Cairo' in v_quote_status_definition) = 0
     or position('Sales members may only transition quotations linked to opportunities assigned to themselves' in v_quote_status_definition) = 0 then
    raise exception 'Quotation status RPC is missing its actor, own-sales, or Cairo-date safeguards';
  end if;

  if position('private.is_active_codex_account()' in v_opportunity_definition) = 0
     or position('sales.create_own' in v_opportunity_definition) = 0
     or position('Only sales managers may reassign opportunity ownership' in v_opportunity_definition) = 0
     or position('Sales members may only update opportunities assigned to themselves' in v_opportunity_definition) = 0 then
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
    raise exception 'Sales RPC grants are invalid';
  end if;
end;
$verification$;

commit;
