begin;

create or replace function private.guard_codex_project_payment_insert()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_project_client_id uuid;
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('finance.manage')
     or not private.has_codex_permission('finance.view') then
    raise exception 'Insufficient permissions to create project payments'
      using errcode = '42501';
  end if;

  if new.invoice_id is not null
     or new.created_by_uid is distinct from v_actor_uid then
    raise exception 'Project payment creator and invoice linkage are invalid'
      using errcode = '23514';
  end if;

  if new.idempotency_key is null
     or pg_catalog.length(pg_catalog.btrim(new.idempotency_key)) < 8
     or pg_catalog.length(pg_catalog.btrim(new.idempotency_key)) > 128 then
    raise exception 'A valid idempotency key is required for every project payment'
      using errcode = '22023';
  end if;

  if new.amount is null or new.amount <= 0
     or new.amount <> pg_catalog.round(new.amount, 2) then
    raise exception 'Payment amount must be positive and have at most two decimal places'
      using errcode = '22023';
  end if;

  if upper(coalesce(nullif(new.currency, ''), 'EGP')) not in ('EGP','USD','SAR')
     or new.payment_type not in ('deposit','milestone','final','subscription','other')
     or new.status not in ('pending','paid')
     or coalesce(new.payment_method, 'other') not in ('cash','bank_transfer','instapay','card','other') then
    raise exception 'Invalid project payment currency, type, status, or method'
      using errcode = '22023';
  end if;

  if new.payment_type = 'milestone'
     and nullif(pg_catalog.btrim(new.milestone_name), '') is null then
    raise exception 'A milestone name is required for milestone payments'
      using errcode = '22023';
  end if;

  if new.status = 'paid' and new.paid_at is null then
    raise exception 'A paid project payment must include its collection timestamp'
      using errcode = '23514';
  end if;

  if new.status = 'pending' and new.paid_at is not null then
    raise exception 'A pending project payment cannot include a collection timestamp'
      using errcode = '23514';
  end if;

  if new.project_id is null and new.client_id is null then
    raise exception 'A client or project is required'
      using errcode = '22023';
  end if;

  if new.project_id is not null then
    select p.client_id
      into v_project_client_id
      from public.projects p
     where p.id = new.project_id
     for key share;

    if not found then
      raise exception 'Project not found'
        using errcode = '23503';
    end if;

    if v_project_client_id is not null
       and new.client_id is distinct from v_project_client_id then
      raise exception 'The payment client must match the selected project client'
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$function$;

drop trigger if exists codex_project_payment_insert_guard on public.client_payments;
create trigger codex_project_payment_insert_guard
before insert on public.client_payments
for each row
when (new.invoice_id is null)
execute function private.guard_codex_project_payment_insert();

revoke all on function private.guard_codex_project_payment_insert() from public, anon, authenticated;

create or replace function public.create_codex_project_payment(
  p_payment jsonb,
  p_idempotency_key text
)
returns uuid
language plpgsql
security invoker
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_key text := pg_catalog.btrim(p_idempotency_key);
  v_client_id uuid;
  v_project_id uuid;
  v_project_client_id uuid;
  v_amount numeric(14,2);
  v_currency text;
  v_payment_type text;
  v_milestone_name text;
  v_status text;
  v_due_date date;
  v_payment_method text;
  v_notes text;
  v_existing public.client_payments%rowtype;
  v_payment_id uuid;
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('finance.manage')
     or not private.has_codex_permission('finance.view') then
    raise exception 'Insufficient permissions to create project payments'
      using errcode = '42501';
  end if;

  if p_payment is null or pg_catalog.jsonb_typeof(p_payment) <> 'object' then
    raise exception 'A payment object is required'
      using errcode = '22023';
  end if;

  if v_key is null or pg_catalog.length(v_key) < 8 or pg_catalog.length(v_key) > 128 then
    raise exception 'A valid payment request key is required'
      using errcode = '22023';
  end if;

  v_client_id := nullif(p_payment->>'client_id', '')::uuid;
  v_project_id := nullif(p_payment->>'project_id', '')::uuid;
  v_amount := nullif(p_payment->>'amount', '')::numeric;
  v_currency := upper(coalesce(nullif(pg_catalog.btrim(p_payment->>'currency'), ''), 'EGP'));
  v_payment_type := coalesce(nullif(p_payment->>'payment_type', ''), 'other');
  v_milestone_name := nullif(pg_catalog.btrim(p_payment->>'milestone_name'), '');
  v_status := coalesce(nullif(p_payment->>'status', ''), 'pending');
  v_due_date := nullif(p_payment->>'due_date', '')::date;
  v_payment_method := coalesce(nullif(p_payment->>'payment_method', ''), 'other');
  v_notes := nullif(pg_catalog.btrim(p_payment->>'notes'), '');

  if v_client_id is null and v_project_id is null then
    raise exception 'A client or project is required'
      using errcode = '22023';
  end if;

  if v_amount is null or v_amount <= 0 or v_amount <> pg_catalog.round(v_amount, 2) then
    raise exception 'Payment amount must be positive and have at most two decimal places'
      using errcode = '22023';
  end if;

  if v_currency not in ('EGP', 'USD', 'SAR')
     or v_payment_type not in ('deposit', 'milestone', 'final', 'subscription', 'other')
     or v_status not in ('pending', 'paid')
     or v_payment_method not in ('cash', 'bank_transfer', 'instapay', 'card', 'other') then
    raise exception 'Invalid payment currency, type, status, or method'
      using errcode = '22023';
  end if;

  if v_payment_type = 'milestone' and v_milestone_name is null then
    raise exception 'A milestone name is required for milestone payments'
      using errcode = '22023';
  end if;

  if v_project_id is not null then
    select p.client_id
      into v_project_client_id
      from public.projects p
     where p.id = v_project_id
     for key share;

    if not found then
      raise exception 'Project not found'
        using errcode = '23503';
    end if;

    if v_project_client_id is not null then
      if v_client_id is not null and v_client_id is distinct from v_project_client_id then
        raise exception 'The payment client must match the selected project client'
          using errcode = '23514';
      end if;
      v_client_id := v_project_client_id;
    end if;
  end if;

  if v_client_id is not null and not exists (
    select 1 from public.clients c where c.id = v_client_id
  ) then
    raise exception 'Client not found'
      using errcode = '23503';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_key, 0));

  select *
    into v_existing
    from public.client_payments
   where idempotency_key = v_key;

  if found then
    if v_existing.invoice_id is not null
       or v_existing.client_id is distinct from v_client_id
       or v_existing.project_id is distinct from v_project_id
       or v_existing.amount is distinct from v_amount
       or v_existing.currency is distinct from v_currency
       or v_existing.payment_type is distinct from v_payment_type
       or v_existing.milestone_name is distinct from v_milestone_name
       or v_existing.due_date is distinct from v_due_date
       or v_existing.payment_method is distinct from v_payment_method
       or v_existing.notes is distinct from v_notes
       or v_existing.created_by_uid is distinct from v_actor_uid then
      raise exception 'Payment request key was already used with different details'
        using errcode = '22023';
    end if;

    return v_existing.id;
  end if;

  insert into public.client_payments (
    client_id, project_id, invoice_id, amount, currency, payment_type,
    milestone_name, status, due_date, paid_at, payment_method, notes,
    created_by_uid, idempotency_key
  )
  values (
    v_client_id, v_project_id, null, v_amount, v_currency, v_payment_type,
    v_milestone_name, v_status, v_due_date,
    case when v_status = 'paid' then pg_catalog.now() else null end,
    v_payment_method, v_notes, v_actor_uid, v_key
  )
  returning id into v_payment_id;

  return v_payment_id;
end;
$function$;

revoke all on function public.create_codex_project_payment(jsonb, text) from public, anon;
grant execute on function public.create_codex_project_payment(jsonb, text) to authenticated;

do $verification$
begin
  if has_function_privilege('anon', 'public.create_codex_project_payment(jsonb,text)', 'EXECUTE') then
    raise exception 'Anonymous project payment creation must remain revoked';
  end if;
  if not has_function_privilege('authenticated', 'public.create_codex_project_payment(jsonb,text)', 'EXECUTE') then
    raise exception 'Authenticated project payment creation execution is missing';
  end if;
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.client_payments'::regclass
       and tgname = 'codex_project_payment_insert_guard'
       and not tgisinternal
  ) then
    raise exception 'Project payment insert guard is missing';
  end if;
end;
$verification$;

commit;
