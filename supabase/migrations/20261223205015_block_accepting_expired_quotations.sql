-- Prevent accepting a quotation after its validity date.
create or replace function public.update_codex_sales_quotation_status(
  p_quotation_id uuid,
  p_status text
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_quote public.sales_quotations%rowtype;
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('sales.manage') then
    raise exception 'Insufficient permissions to update quotations'
      using errcode = '42501';
  end if;

  if p_status not in ('draft', 'sent', 'accepted', 'rejected', 'expired') then
    raise exception 'Invalid quotation status'
      using errcode = '22023';
  end if;

  select *
    into v_quote
    from public.sales_quotations q
   where q.id = p_quotation_id
   for update;

  if not found then
    raise exception 'Quotation not found'
      using errcode = 'P0002';
  end if;

  if p_status = 'accepted'
     and v_quote.valid_until is not null
     and v_quote.valid_until < current_date then
    raise exception 'Expired quotations cannot be accepted; extend the validity date first'
      using errcode = '22023';
  end if;

  if v_quote.status in ('accepted', 'rejected', 'expired')
     and p_status <> v_quote.status then
    raise exception 'A final quotation status cannot be changed'
      using errcode = '22023';
  end if;

  if v_quote.status = 'draft' and p_status not in ('draft', 'sent', 'rejected', 'expired') then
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

revoke all on function public.update_codex_sales_quotation_status(uuid, text)
  from public, anon;
grant execute on function public.update_codex_sales_quotation_status(uuid, text)
  to authenticated;
