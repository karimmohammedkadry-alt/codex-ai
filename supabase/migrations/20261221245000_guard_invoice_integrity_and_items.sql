-- Protect issued invoice terms and preserve client/project lineage.
create or replace function private.guard_codex_invoice_integrity()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_project_client_id uuid;
  v_contract_client_id uuid;
  v_contract_project_id uuid;
  v_quote_client_id uuid;
  v_quote_currency text;
  v_has_payments boolean := false;
begin
  if new.project_id is not null then
    select p.client_id
      into v_project_client_id
      from public.projects p
     where p.id = new.project_id;

    if not found then
      raise exception 'Invoice project does not exist'
        using errcode = '23503';
    end if;

    if v_project_client_id is not null
       and v_project_client_id <> new.client_id then
      raise exception 'Invoice and project must belong to the same client'
        using errcode = '23514';
    end if;
  end if;

  if new.contract_id is not null then
    select c.client_id, c.project_id
      into v_contract_client_id, v_contract_project_id
      from public.client_contracts c
     where c.id = new.contract_id;

    if not found or v_contract_client_id <> new.client_id then
      raise exception 'Invoice and contract must belong to the same client'
        using errcode = '23514';
    end if;

    if v_contract_project_id is not null
       and new.project_id is distinct from v_contract_project_id then
      raise exception 'Invoice project must match the linked contract project'
        using errcode = '23514';
    end if;
  end if;

  if new.quotation_id is not null then
    select q.client_id, q.currency
      into v_quote_client_id, v_quote_currency
      from public.sales_quotations q
     where q.id = new.quotation_id;

    if not found
       or v_quote_client_id <> new.client_id
       or v_quote_currency <> new.currency then
      raise exception 'Invoice client and currency must match its quotation'
        using errcode = '23514';
    end if;
  end if;

  if tg_op = 'UPDATE' then
    select exists (
      select 1
        from public.client_payments p
       where p.invoice_id = old.id
    ) into v_has_payments;

    if v_has_payments and (
      new.client_id is distinct from old.client_id
      or new.project_id is distinct from old.project_id
      or new.contract_id is distinct from old.contract_id
      or new.quotation_id is distinct from old.quotation_id
      or new.currency is distinct from old.currency
      or new.invoice_number is distinct from old.invoice_number
      or new.subtotal is distinct from old.subtotal
      or new.discount_amount is distinct from old.discount_amount
      or new.tax_amount is distinct from old.tax_amount
      or new.total_amount is distinct from old.total_amount
    ) then
      raise exception 'Invoice financial identity cannot change after payments are recorded'
        using errcode = '23514';
    end if;

    if old.status <> 'draft' and (
      new.client_id is distinct from old.client_id
      or new.project_id is distinct from old.project_id
      or new.contract_id is distinct from old.contract_id
      or new.quotation_id is distinct from old.quotation_id
      or new.currency is distinct from old.currency
      or new.invoice_number is distinct from old.invoice_number
      or new.subtotal is distinct from old.subtotal
      or new.discount_amount is distinct from old.discount_amount
      or new.tax_amount is distinct from old.tax_amount
      or new.total_amount is distinct from old.total_amount
    ) then
      raise exception 'Issued invoice financial terms are immutable'
        using errcode = '23514';
    end if;
  end if;

  if new.paid_amount > new.total_amount then
    raise exception 'Invoice paid amount cannot exceed its total'
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

revoke all on function private.guard_codex_invoice_integrity()
  from public, anon, authenticated;

drop trigger if exists codex_invoice_integrity_guard
  on public.client_invoices;
create trigger codex_invoice_integrity_guard
before insert or update on public.client_invoices
for each row
execute function private.guard_codex_invoice_integrity();

create or replace function private.guard_codex_invoice_item_mutation()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_invoice_id uuid;
  v_invoice_status text;
begin
  if tg_op = 'UPDATE' and new.invoice_id is distinct from old.invoice_id then
    raise exception 'Invoice line items cannot be moved between invoices'
      using errcode = '23514';
  end if;

  v_invoice_id := case when tg_op = 'DELETE' then old.invoice_id else new.invoice_id end;

  select i.status
    into v_invoice_status
    from public.client_invoices i
   where i.id = v_invoice_id
   for update;

  if not found then
    raise exception 'Invoice for line item does not exist'
      using errcode = '23503';
  end if;

  if v_invoice_status <> 'draft'
     or exists (
       select 1
         from public.client_payments p
        where p.invoice_id = v_invoice_id
     ) then
    raise exception 'Invoice line items can only change while the invoice is a draft without payments'
      using errcode = '23514';
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$;

revoke all on function private.guard_codex_invoice_item_mutation()
  from public, anon, authenticated;

drop trigger if exists codex_invoice_item_mutation_guard
  on public.client_invoice_items;
create trigger codex_invoice_item_mutation_guard
before insert or update or delete on public.client_invoice_items
for each row
execute function private.guard_codex_invoice_item_mutation();

do $verification$
begin
  if not exists (
    select 1 from pg_catalog.pg_trigger t
    join pg_catalog.pg_class c on c.oid = t.tgrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where t.tgname = 'codex_invoice_integrity_guard'
      and n.nspname = 'public' and c.relname = 'client_invoices'
      and not t.tgisinternal and t.tgenabled = 'O'
  ) then
    raise exception 'Invoice integrity guard is missing or disabled';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_trigger t
    join pg_catalog.pg_class c on c.oid = t.tgrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where t.tgname = 'codex_invoice_item_mutation_guard'
      and n.nspname = 'public' and c.relname = 'client_invoice_items'
      and not t.tgisinternal and t.tgenabled = 'O'
  ) then
    raise exception 'Invoice item mutation guard is missing or disabled';
  end if;
end;
$verification$;
