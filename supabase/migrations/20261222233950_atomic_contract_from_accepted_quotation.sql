-- Create a contract from an accepted quotation atomically and idempotently.
-- One quotation can be the source of at most one contract.
begin;

alter table public.client_contracts
  add column if not exists source_quotation_id uuid null
    references public.sales_quotations(id) on delete restrict;

create unique index if not exists client_contracts_source_quotation_uidx
  on public.client_contracts(source_quotation_id)
  where source_quotation_id is not null;

create or replace function public.create_codex_contract_from_quotation(
  p_quotation_id uuid
)
returns uuid
language plpgsql
security invoker
set search_path to ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_quote public.sales_quotations%rowtype;
  v_contract_id uuid;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('contracts.manage') then
    raise exception 'Insufficient permissions to create contracts'
      using errcode = '42501';
  end if;

  if p_quotation_id is null then
    raise exception 'A quotation is required'
      using errcode = '22023';
  end if;

  select *
    into v_quote
    from public.sales_quotations
   where id = p_quotation_id
   for update;

  if not found then
    raise exception 'Quotation not found'
      using errcode = 'P0002';
  end if;

  if v_quote.status <> 'accepted' then
    raise exception 'Only accepted quotations can be converted to contracts'
      using errcode = '23514';
  end if;

  select id
    into v_contract_id
    from public.client_contracts
   where source_quotation_id = p_quotation_id;

  if v_contract_id is not null then
    return v_contract_id;
  end if;

  insert into public.client_contracts (
    client_id, contract_number, title, description, contract_value,
    currency, status, created_by_uid, source_quotation_id
  ) values (
    v_quote.client_id,
    v_quote.quote_number,
    'اتفاقية ' || v_quote.quote_number,
    'تم إنشاء مسودة العقد من عرض السعر ' || v_quote.quote_number || '. راجع النطاق والتفاصيل قبل التفعيل.',
    v_quote.total_amount,
    coalesce(v_quote.currency, 'EGP'),
    'draft',
    v_uid,
    p_quotation_id
  )
  on conflict (source_quotation_id) where source_quotation_id is not null
  do nothing
  returning id into v_contract_id;

  if v_contract_id is null then
    select id into v_contract_id
      from public.client_contracts
     where source_quotation_id = p_quotation_id;
  end if;

  if v_contract_id is null then
    raise exception 'Contract creation did not return a contract'
      using errcode = 'P0001';
  end if;

  return v_contract_id;
end;
$function$;

revoke all on function public.create_codex_contract_from_quotation(uuid) from public, anon;
grant execute on function public.create_codex_contract_from_quotation(uuid) to authenticated;

do $verification$
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'client_contracts'
       and column_name = 'source_quotation_id'
  ) then
    raise exception 'Contract source quotation column is missing';
  end if;
  if not exists (
    select 1 from pg_indexes
     where schemaname = 'public' and indexname = 'client_contracts_source_quotation_uidx'
  ) then
    raise exception 'Unique source quotation index is missing';
  end if;
  if has_function_privilege('anon',
       'public.create_codex_contract_from_quotation(uuid)', 'EXECUTE') then
    raise exception 'Anonymous contract conversion execution must remain revoked';
  end if;
  if not has_function_privilege('authenticated',
       'public.create_codex_contract_from_quotation(uuid)', 'EXECUTE') then
    raise exception 'Authenticated contract conversion execution is missing';
  end if;
end;
$verification$;

commit;
