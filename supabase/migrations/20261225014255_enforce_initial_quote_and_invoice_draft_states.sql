-- Prevent authenticated managers from bypassing workflow review by inserting
-- accepted quotations or already-paid invoices directly through the Data API.
-- The normal quotation and invoice RPCs already create draft records. The
-- subscription billing worker also creates unpaid draft invoices.
create or replace function private.guard_codex_sales_quotation_initial_state()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if new.status <> 'draft' then
    raise exception 'New sales quotations must start in draft status'
      using errcode = '23514';
  end if;

  if new.created_by_uid is distinct from private.current_firebase_uid()
     or not private.is_active_codex_account()
     or not private.has_codex_permission('sales.manage') then
    raise exception 'Quotation creator must be the active authorized user'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

drop trigger if exists codex_sales_quotation_initial_state_guard on public.sales_quotations;
create trigger codex_sales_quotation_initial_state_guard
before insert on public.sales_quotations
for each row execute function private.guard_codex_sales_quotation_initial_state();

create or replace function private.guard_codex_invoice_initial_state()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if new.status <> 'draft' or coalesce(new.paid_amount, 0) <> 0 then
    raise exception 'New invoices must start as unpaid drafts'
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

drop trigger if exists codex_invoice_initial_state_guard on public.client_invoices;
create trigger codex_invoice_initial_state_guard
before insert on public.client_invoices
for each row execute function private.guard_codex_invoice_initial_state();
