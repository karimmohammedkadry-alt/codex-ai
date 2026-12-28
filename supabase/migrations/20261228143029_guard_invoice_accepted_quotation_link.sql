-- Prevent direct invoice writes from linking to draft/rejected quotations.
-- The normal quote-to-invoice RPC already requires accepted status; this guard
-- makes that lifecycle rule apply to Data API inserts and relationship changes too.

begin;

create or replace function private.guard_codex_invoice_accepted_quotation()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_quote_client_id uuid;
  v_quote_currency text;
  v_quote_status text;
begin
  if new.quotation_id is null then
    return new;
  end if;

  select q.client_id, q.currency, q.status
    into v_quote_client_id, v_quote_currency, v_quote_status
    from public.sales_quotations q
   where q.id = new.quotation_id
   for share;

  if not found then
    raise exception 'The invoice quotation does not exist'
      using errcode = '23503';
  end if;

  if v_quote_status <> 'accepted' then
    raise exception 'An invoice can only be linked to an accepted quotation'
      using errcode = '23514';
  end if;

  if v_quote_client_id is distinct from new.client_id
     or v_quote_currency is distinct from new.currency then
    raise exception 'Invoice client and currency must match its accepted quotation'
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

revoke all on function private.guard_codex_invoice_accepted_quotation()
  from public, anon, authenticated;

drop trigger if exists codex_invoice_accepted_quotation_guard
  on public.client_invoices;

create trigger codex_invoice_accepted_quotation_guard
before insert or update of quotation_id, client_id, currency
on public.client_invoices
for each row
execute function private.guard_codex_invoice_accepted_quotation();

do $verification$
declare v_definition text;
begin
  if not exists (
    select 1
      from pg_catalog.pg_trigger t
     where t.tgname = 'codex_invoice_accepted_quotation_guard'
       and t.tgrelid = 'public.client_invoices'::regclass
       and t.tgfoid = 'private.guard_codex_invoice_accepted_quotation()'::regprocedure
       and not t.tgisinternal
       and t.tgenabled = 'O'
  ) then
    raise exception 'Accepted quotation invoice-link guard is missing or disabled';
  end if;

  select pg_catalog.pg_get_functiondef(
    'private.guard_codex_invoice_accepted_quotation()'::regprocedure
  ) into v_definition;

  if position('accepted' in v_definition) = 0
     or position('new.client_id' in v_definition) = 0
     or position('new.currency' in v_definition) = 0 then
    raise exception 'Invoice quotation guard is missing status/client/currency validation';
  end if;

  if has_function_privilege('authenticated',
       'private.guard_codex_invoice_accepted_quotation()', 'EXECUTE') then
    raise exception 'Internal invoice quotation guard must not be directly executable';
  end if;
end;
$verification$;

commit;
