begin;

-- Prevent post-issue quotation content changes from rewriting commercial history.
create or replace function private.guard_sales_quotation_item_mutation()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_quote_id uuid;
  v_status text;
begin
  if tg_op = 'UPDATE' and new.quotation_id is distinct from old.quotation_id then
    raise exception 'A quotation item cannot be moved to another quotation'
      using errcode = '23514';
  end if;

  v_quote_id := case when tg_op = 'DELETE' then old.quotation_id else new.quotation_id end;

  select q.status
    into v_status
    from public.sales_quotations q
   where q.id = v_quote_id
   for update;

  if not found then
    raise exception 'The parent quotation does not exist'
      using errcode = '23503';
  end if;

  if v_status <> 'draft' then
    raise exception 'Quotation items are immutable after the quotation leaves draft'
      using errcode = '23514';
  end if;

  if tg_op <> 'DELETE' and (
       nullif(pg_catalog.btrim(new.description), '') is null
       or new.quantity is null or new.quantity <= 0
       or new.unit_price is null or new.unit_price < 0
  ) then
    raise exception 'Quotation items require a description, positive quantity, and non-negative unit price'
      using errcode = '22023';
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$;

create or replace function private.recalculate_sales_quotation_totals_from_items()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_quote_id uuid;
  v_subtotal numeric(14,2);
  v_discount numeric(14,2);
  v_tax numeric(14,2);
begin
  v_quote_id := case when tg_op = 'DELETE' then old.quotation_id else new.quotation_id end;

  select coalesce(sum(i.line_total), 0)::numeric(14,2)
    into v_subtotal
    from public.sales_quotation_items i
   where i.quotation_id = v_quote_id;

  select q.discount_amount, q.tax_amount
    into v_discount, v_tax
    from public.sales_quotations q
   where q.id = v_quote_id
   for update;

  if not found then
    raise exception 'The parent quotation does not exist'
      using errcode = '23503';
  end if;

  if v_discount > v_subtotal then
    raise exception 'The quotation discount cannot exceed its updated subtotal'
      using errcode = '23514';
  end if;

  perform pg_catalog.set_config('codex.quote_items_recalc', 'on', true);

  update public.sales_quotations
     set subtotal = v_subtotal,
         total_amount = v_subtotal - v_discount + v_tax,
         updated_at = pg_catalog.now()
   where id = v_quote_id;

  perform pg_catalog.set_config('codex.quote_items_recalc', 'off', true);

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$;

create or replace function private.guard_sales_quotation_commercial_fields()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_items_subtotal numeric(14,2);
  v_recalculation boolean :=
    coalesce(pg_catalog.current_setting('codex.quote_items_recalc', true), 'off') = 'on';
  v_commercial_changed boolean;
begin
  v_commercial_changed :=
       new.client_id is distinct from old.client_id
    or new.opportunity_id is distinct from old.opportunity_id
    or new.quote_number is distinct from old.quote_number
    or new.currency is distinct from old.currency
    or new.subtotal is distinct from old.subtotal
    or new.discount_amount is distinct from old.discount_amount
    or new.tax_amount is distinct from old.tax_amount
    or new.total_amount is distinct from old.total_amount
    or new.valid_until is distinct from old.valid_until
    or new.notes is distinct from old.notes;

  if not v_commercial_changed then
    return new;
  end if;

  if old.status <> 'draft' then
    raise exception 'Issued or finalized quotation details are immutable'
      using errcode = '23514';
  end if;

  if new.discount_amount < 0 or new.tax_amount < 0
     or new.discount_amount > new.subtotal then
    raise exception 'Quotation discount or tax is outside the allowed range'
      using errcode = '23514';
  end if;

  if v_recalculation then
    return new;
  end if;

  select coalesce(sum(i.line_total), 0)::numeric(14,2)
    into v_items_subtotal
    from public.sales_quotation_items i
   where i.quotation_id = old.id;

  if new.subtotal is distinct from v_items_subtotal
     or new.total_amount is distinct from (new.subtotal - new.discount_amount + new.tax_amount) then
    raise exception 'Quotation totals must match its line items and adjustments'
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

drop trigger if exists sales_quotation_items_mutation_guard on public.sales_quotation_items;
create trigger sales_quotation_items_mutation_guard
before insert or update or delete on public.sales_quotation_items
for each row execute function private.guard_sales_quotation_item_mutation();

drop trigger if exists sales_quotation_items_recalculate_totals on public.sales_quotation_items;
create trigger sales_quotation_items_recalculate_totals
after insert or update or delete on public.sales_quotation_items
for each row execute function private.recalculate_sales_quotation_totals_from_items();

drop trigger if exists sales_quotation_commercial_fields_guard on public.sales_quotations;
create trigger sales_quotation_commercial_fields_guard
before update on public.sales_quotations
for each row execute function private.guard_sales_quotation_commercial_fields();

-- Quotations are commercial records; the UI has no hard-delete workflow.
drop policy if exists sales_quotations_delete on public.sales_quotations;
revoke delete on table public.sales_quotations from public, anon, authenticated;

revoke all on function private.guard_sales_quotation_item_mutation() from public, anon, authenticated;
revoke all on function private.recalculate_sales_quotation_totals_from_items() from public, anon, authenticated;
revoke all on function private.guard_sales_quotation_commercial_fields() from public, anon, authenticated;

do $verification$
begin
  if has_table_privilege('authenticated', 'public.sales_quotations', 'DELETE') then
    raise exception 'Authenticated users must not hard-delete sales quotations';
  end if;

  if exists (
    select 1 from pg_policies
     where schemaname = 'public'
       and tablename = 'sales_quotations'
       and cmd = 'DELETE'
  ) then
    raise exception 'Sales quotation DELETE policy must not remain';
  end if;

  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.sales_quotation_items'::regclass
       and tgname = 'sales_quotation_items_mutation_guard'
       and not tgisinternal
  ) then
    raise exception 'Sales quotation item mutation guard is missing';
  end if;

  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.sales_quotation_items'::regclass
       and tgname = 'sales_quotation_items_recalculate_totals'
       and not tgisinternal
  ) then
    raise exception 'Sales quotation item totals trigger is missing';
  end if;

  if has_function_privilege('authenticated', 'private.guard_sales_quotation_item_mutation()', 'EXECUTE')
     or has_function_privilege('authenticated', 'private.recalculate_sales_quotation_totals_from_items()', 'EXECUTE')
     or has_function_privilege('authenticated', 'private.guard_sales_quotation_commercial_fields()', 'EXECUTE') then
    raise exception 'Internal quotation trigger functions must not be directly executable';
  end if;
end;
$verification$;

commit;
