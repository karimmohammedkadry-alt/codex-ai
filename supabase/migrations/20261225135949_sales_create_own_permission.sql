begin;

insert into public.permissions(permission_key, description)
values ('sales.create_own', 'Create and manage own sales opportunities and quotations')
on conflict (permission_key) do update set description = excluded.description;

insert into public.department_permissions(department_key, permission_key, is_allowed)
values ('sales','sales.create_own',true),('marketing','sales.create_own',false),('social','sales.create_own',false)
on conflict (department_key,permission_key) do update set is_allowed=excluded.is_allowed;

insert into public.role_permissions(role_key, permission_key, is_allowed)
values ('member','sales.create_own',false),('admin','sales.create_own',true),('owner','sales.create_own',true)
on conflict (role_key,permission_key) do update set is_allowed=excluded.is_allowed;

drop policy if exists sales_opportunities_insert on public.sales_opportunities;
create policy sales_opportunities_insert on public.sales_opportunities for insert to authenticated
with check (
  private.is_active_codex_account()
  and created_by_uid=private.current_firebase_uid()
  and (
    private.has_codex_permission('sales.manage')
    or (private.has_codex_permission('sales.create_own')
      and owner_uid=private.current_firebase_uid() and stage='lead' and probability=10)
  )
);

drop policy if exists sales_opportunities_update on public.sales_opportunities;
create policy sales_opportunities_update on public.sales_opportunities for update to authenticated
using (private.is_active_codex_account() and (
  private.has_codex_permission('sales.manage')
  or (private.has_codex_permission('sales.create_own') and owner_uid=private.current_firebase_uid())
))
with check (private.is_active_codex_account() and (
  private.has_codex_permission('sales.manage')
  or (private.has_codex_permission('sales.create_own') and owner_uid=private.current_firebase_uid())
));

drop policy if exists sales_opportunities_read on public.sales_opportunities;
create policy sales_opportunities_read on public.sales_opportunities for select to authenticated
using (private.is_active_codex_account() and (
  private.has_codex_permission('sales.manage')
  or ((private.has_codex_permission('sales.view') or private.has_codex_permission('sales.create_own'))
    and (owner_uid=private.current_firebase_uid() or created_by_uid=private.current_firebase_uid()))
));

create or replace function private.guard_sales_opportunity_own_mutation()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare v_actor text := private.current_firebase_uid();
begin
  if not private.has_codex_permission('sales.manage')
     and private.has_codex_permission('sales.create_own')
     and (old.owner_uid is distinct from v_actor
       or new.owner_uid is distinct from old.owner_uid
       or new.created_by_uid is distinct from old.created_by_uid) then
    raise exception 'Sales members may only update their own opportunity without changing its owner or creator'
      using errcode='42501';
  end if;
  return new;
end;
$function$;

drop trigger if exists sales_opportunity_own_mutation_guard on public.sales_opportunities;
create trigger sales_opportunity_own_mutation_guard before update on public.sales_opportunities
for each row execute function private.guard_sales_opportunity_own_mutation();
revoke all on function private.guard_sales_opportunity_own_mutation() from public,anon,authenticated;

drop policy if exists sales_quotations_insert on public.sales_quotations;
create policy sales_quotations_insert on public.sales_quotations for insert to authenticated
with check (private.is_active_codex_account()
  and created_by_uid=private.current_firebase_uid()
  and (private.has_codex_permission('sales.manage')
    or (private.has_codex_permission('sales.create_own')
      and (opportunity_id is null or exists (
        select 1 from public.sales_opportunities o
        where o.id=sales_quotations.opportunity_id and o.owner_uid=private.current_firebase_uid()
      )))
  )
);

drop policy if exists sales_quotations_read on public.sales_quotations;
create policy sales_quotations_read on public.sales_quotations for select to authenticated
using (private.is_active_codex_account() and (
  private.has_codex_permission('sales.manage')
  or ((private.has_codex_permission('sales.view') or private.has_codex_permission('sales.create_own'))
    and (created_by_uid=private.current_firebase_uid() or exists (
      select 1 from public.sales_opportunities o where o.id=sales_quotations.opportunity_id
      and (o.owner_uid=private.current_firebase_uid() or o.created_by_uid=private.current_firebase_uid())
    )))
));

drop policy if exists sales_quotations_update on public.sales_quotations;
create policy sales_quotations_update on public.sales_quotations for update to authenticated
using (private.is_active_codex_account() and (
  private.has_codex_permission('sales.manage')
  or (private.has_codex_permission('sales.create_own') and created_by_uid=private.current_firebase_uid())
))
with check (private.is_active_codex_account() and (
  private.has_codex_permission('sales.manage')
  or (private.has_codex_permission('sales.create_own')
    and created_by_uid=private.current_firebase_uid()
    and (opportunity_id is null or exists (
      select 1 from public.sales_opportunities o where o.id=sales_quotations.opportunity_id
      and o.owner_uid=private.current_firebase_uid()
    )))
));

drop policy if exists sales_quotation_items_read on public.sales_quotation_items;
create policy sales_quotation_items_read on public.sales_quotation_items for select to authenticated
using (private.is_active_codex_account() and exists (
  select 1 from public.sales_quotations q where q.id=sales_quotation_items.quotation_id
  and (private.has_codex_permission('sales.manage') or (
    (private.has_codex_permission('sales.view') or private.has_codex_permission('sales.create_own'))
    and (q.created_by_uid=private.current_firebase_uid() or exists (
      select 1 from public.sales_opportunities o where o.id=q.opportunity_id
      and (o.owner_uid=private.current_firebase_uid() or o.created_by_uid=private.current_firebase_uid())
    ))
  ))
));

drop policy if exists sales_quotation_items_insert on public.sales_quotation_items;
create policy sales_quotation_items_insert on public.sales_quotation_items for insert to authenticated
with check (private.is_active_codex_account() and exists (
  select 1 from public.sales_quotations q where q.id=sales_quotation_items.quotation_id
  and (private.has_codex_permission('sales.manage')
    or (private.has_codex_permission('sales.create_own') and q.created_by_uid=private.current_firebase_uid()))
));

drop policy if exists sales_quotation_items_update on public.sales_quotation_items;
create policy sales_quotation_items_update on public.sales_quotation_items for update to authenticated
using (private.is_active_codex_account() and exists (
  select 1 from public.sales_quotations q where q.id=sales_quotation_items.quotation_id
  and (private.has_codex_permission('sales.manage')
    or (private.has_codex_permission('sales.create_own') and q.created_by_uid=private.current_firebase_uid()))
))
with check (private.is_active_codex_account() and exists (
  select 1 from public.sales_quotations q where q.id=sales_quotation_items.quotation_id
  and (private.has_codex_permission('sales.manage')
    or (private.has_codex_permission('sales.create_own') and q.created_by_uid=private.current_firebase_uid()))
));

drop policy if exists sales_quotation_items_delete on public.sales_quotation_items;
create policy sales_quotation_items_delete on public.sales_quotation_items for delete to authenticated
using (private.is_active_codex_account() and exists (
  select 1 from public.sales_quotations q where q.id=sales_quotation_items.quotation_id
  and (private.has_codex_permission('sales.manage')
    or (private.has_codex_permission('sales.create_own') and q.created_by_uid=private.current_firebase_uid()))
));

create or replace function public.update_codex_sales_opportunity(
  p_opportunity_id uuid,p_owner_uid text default null,p_stage text default null
) returns void language plpgsql security invoker set search_path=''
as $function$
declare v_actor text := private.current_firebase_uid();
begin
  if v_actor is null or not private.is_active_codex_account() or not (
    private.has_codex_permission('sales.manage')
    or (private.has_codex_permission('sales.create_own') and p_owner_uid is null)
  ) then raise exception 'Insufficient permissions to update this sales opportunity' using errcode='42501'; end if;
  if p_opportunity_id is null or (p_owner_uid is null and p_stage is null) then
    raise exception 'An opportunity and at least one change are required' using errcode='22023';
  end if;
  if p_stage is not null and p_stage not in ('lead','qualified','proposal','negotiation','won','lost') then
    raise exception 'Invalid sales opportunity stage' using errcode='22023';
  end if;
  update public.sales_opportunities
  set owner_uid=coalesce(p_owner_uid,owner_uid),stage=coalesce(p_stage,stage),
      probability=case p_stage when 'lead' then 10 when 'qualified' then 30 when 'proposal' then 55
        when 'negotiation' then 75 when 'won' then 100 when 'lost' then 0 else probability end,
      updated_at=pg_catalog.now()
  where id=p_opportunity_id;
  if not found then raise exception 'Sales opportunity not found or not accessible' using errcode='P0002'; end if;
end;
$function$;

create or replace function public.update_codex_sales_quotation_status(p_quotation_id uuid,p_status text)
returns void language plpgsql security definer set search_path=''
as $function$
declare v_actor text:=private.current_firebase_uid(); v_quote public.sales_quotations%rowtype;
begin
  if v_actor is null or not private.is_active_codex_account() or not (
    private.has_codex_permission('sales.manage') or private.has_codex_permission('sales.create_own')
  ) then raise exception 'Insufficient permissions to update quotations' using errcode='42501'; end if;
  if p_status not in ('draft','sent','accepted','rejected','expired') then
    raise exception 'Invalid quotation status' using errcode='22023';
  end if;
  select * into v_quote from public.sales_quotations q where q.id=p_quotation_id for update;
  if not found then raise exception 'Quotation not found' using errcode='P0002'; end if;
  if not private.has_codex_permission('sales.manage') and v_quote.created_by_uid<>v_actor then
    raise exception 'Sales members may only update quotations they created' using errcode='42501';
  end if;
  if p_status='accepted' and v_quote.valid_until is not null and v_quote.valid_until<current_date then
    raise exception 'Expired quotations cannot be accepted; extend the validity date first' using errcode='22023';
  end if;
  if v_quote.status in ('accepted','rejected','expired') and p_status<>v_quote.status then
    raise exception 'A final quotation status cannot be changed' using errcode='22023';
  end if;
  if v_quote.status='draft' and p_status not in ('draft','sent','rejected','expired') then
    raise exception 'Invalid quotation status transition' using errcode='22023';
  end if;
  update public.sales_quotations set status=p_status,updated_at=pg_catalog.now() where id=p_quotation_id;
  if p_status='accepted' and v_quote.opportunity_id is not null then
    update public.sales_opportunities set stage='won',probability=100,updated_at=pg_catalog.now()
    where id=v_quote.opportunity_id;
  end if;
end;
$function$;

create or replace function public.create_codex_sales_quotation(p_quote jsonb,p_items jsonb)
returns uuid language plpgsql security invoker set search_path=''
as $function$
declare
  v_actor_uid text:=private.current_firebase_uid(); v_quote_id uuid; v_client_id uuid;
  v_subtotal numeric(14,2); v_discount numeric(14,2); v_tax numeric(14,2);
begin
  if v_actor_uid is null or not private.is_active_codex_account() or not (
    private.has_codex_permission('sales.manage') or private.has_codex_permission('sales.create_own')
  ) then raise exception 'Insufficient permissions to create sales quotations' using errcode='42501'; end if;
  if p_quote is null or pg_catalog.jsonb_typeof(p_quote)<>'object' or p_items is null
    or pg_catalog.jsonb_typeof(p_items)<>'array' or pg_catalog.jsonb_array_length(p_items)=0 then
    raise exception 'A quotation and at least one line item are required' using errcode='22023';
  end if;
  v_client_id:=nullif(p_quote->>'client_id','')::uuid;
  if v_client_id is null or not exists(select 1 from public.clients c where c.id=v_client_id) then
    raise exception 'A valid client is required' using errcode='23503';
  end if;
  if nullif(pg_catalog.btrim(p_quote->>'quote_number'),'') is null then
    raise exception 'Quotation number is required' using errcode='22023';
  end if;
  if nullif(p_quote->>'opportunity_id','') is not null and not exists(
    select 1 from public.sales_opportunities o where o.id=(p_quote->>'opportunity_id')::uuid
      and o.client_id=v_client_id and (private.has_codex_permission('sales.manage')
        or (private.has_codex_permission('sales.create_own') and o.owner_uid=v_actor_uid))
  ) then raise exception 'The selected opportunity is not accessible or does not belong to the selected client' using errcode='23503'; end if;
  if exists(select 1 from pg_catalog.jsonb_to_recordset(p_items) as i(description text,quantity numeric,unit_price numeric)
    where nullif(pg_catalog.btrim(i.description),'') is null or i.quantity is null or i.quantity<=0
      or i.unit_price is null or i.unit_price<0) then
    raise exception 'Quotation items must have a description, positive quantity, and non-negative price' using errcode='22023';
  end if;
  select pg_catalog.round(pg_catalog.sum(i.quantity*i.unit_price),2) into v_subtotal
  from pg_catalog.jsonb_to_recordset(p_items) as i(description text,quantity numeric,unit_price numeric);
  v_discount:=coalesce(nullif(p_quote->>'discount_amount','')::numeric,0);
  v_tax:=coalesce(nullif(p_quote->>'tax_amount','')::numeric,0);
  if v_discount<0 or v_discount>v_subtotal or v_tax<0 then
    raise exception 'Quotation discount or tax is outside the allowed range' using errcode='22023';
  end if;
  insert into public.sales_quotations(opportunity_id,client_id,quote_number,status,currency,subtotal,discount_amount,tax_amount,total_amount,valid_until,notes,created_by_uid)
  values(nullif(p_quote->>'opportunity_id','')::uuid,v_client_id,pg_catalog.btrim(p_quote->>'quote_number'),'draft',
    coalesce(nullif(p_quote->>'currency',''),'EGP'),v_subtotal,v_discount,v_tax,v_subtotal-v_discount+v_tax,
    nullif(p_quote->>'valid_until','')::date,nullif(p_quote->>'notes',''),v_actor_uid)
  returning id into v_quote_id;
  insert into public.sales_quotation_items(quotation_id,description,quantity,unit_price)
  select v_quote_id,pg_catalog.btrim(i.description),i.quantity,i.unit_price
  from pg_catalog.jsonb_to_recordset(p_items) as i(description text,quantity numeric,unit_price numeric);
  return v_quote_id;
end;
$function$;

revoke all on function public.update_codex_sales_opportunity(uuid,text,text) from public,anon;
grant execute on function public.update_codex_sales_opportunity(uuid,text,text) to authenticated;
revoke all on function public.update_codex_sales_quotation_status(uuid,text) from public,anon;
grant execute on function public.update_codex_sales_quotation_status(uuid,text) to authenticated;
revoke all on function public.create_codex_sales_quotation(jsonb,jsonb) from public,anon;
grant execute on function public.create_codex_sales_quotation(jsonb,jsonb) to authenticated;

do $verification$
begin
  if not exists(select 1 from public.permissions where permission_key='sales.create_own') then
    raise exception 'sales.create_own permission was not registered';
  end if;
  if not exists(select 1 from public.department_permissions where department_key='sales'
    and permission_key='sales.create_own' and is_allowed) then
    raise exception 'Sales department default was not enabled';
  end if;
  if has_function_privilege('anon','public.update_codex_sales_opportunity(uuid,text,text)','EXECUTE')
    or has_function_privilege('anon','public.create_codex_sales_quotation(jsonb,jsonb)','EXECUTE')
    or has_function_privilege('anon','public.update_codex_sales_quotation_status(uuid,text)','EXECUTE') then
    raise exception 'Sales mutation RPCs must not be executable by anon';
  end if;
  if has_function_privilege('authenticated','private.guard_sales_opportunity_own_mutation()','EXECUTE') then
    raise exception 'Internal opportunity guard must not be directly executable';
  end if;
end;
$verification$;

commit;