-- Phase 59.3: Owner-managed Finance reference data.
-- Review on phase59/finance-backend; not applied to any database.
begin;

create or replace function public.finance_save_account(
  p_account_id uuid,
  p_name text,
  p_account_kind text,
  p_currency_code text,
  p_assigned_to_uid text,
  p_is_active boolean default true
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare v_uid text; v_row public.finance_accounts%rowtype;
begin
  v_uid := public.finance_assert_actor('finance.accounts.manage');
  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can manage Finance accounts' using errcode='42501';
  end if;
  if nullif(trim(p_name),'') is null
     or p_account_kind not in ('cash','bank','wallet')
     or p_currency_code !~ '^[A-Z]{3}$'
     or p_assigned_to_uid is null
     or not exists(select 1 from public.app_users u where u.firebase_uid=p_assigned_to_uid and u.is_active and u.role in ('owner','admin')) then
    raise exception 'Invalid Finance account details or assignee' using errcode='22023';
  end if;
  if p_account_id is null then
    insert into public.finance_accounts(name,account_kind,currency_code,assigned_to_uid,is_active,created_by_uid)
    values(trim(p_name),p_account_kind,p_currency_code,p_assigned_to_uid,p_is_active,v_uid)
    returning * into v_row;
  else
    update public.finance_accounts set name=trim(p_name),account_kind=p_account_kind,
      currency_code=p_currency_code,assigned_to_uid=p_assigned_to_uid,
      is_active=p_is_active,updated_at=now()
    where id=p_account_id and archived_at is null
    returning * into v_row;
    if not found then raise exception 'Finance account not found or archived' using errcode='P0002'; end if;
  end if;
  return to_jsonb(v_row);
end
$$;

create or replace function public.finance_archive_account(p_account_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  perform public.finance_assert_actor('finance.accounts.manage');
  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can archive Finance accounts' using errcode='42501';
  end if;
  if exists(select 1 from public.finance_transactions t where t.account_id=p_account_id or t.transfer_to_account_id=p_account_id) then
    update public.finance_accounts set is_active=false,archived_at=coalesce(archived_at,now()),updated_at=now()
     where id=p_account_id;
  else
    update public.finance_accounts set is_active=false,archived_at=coalesce(archived_at,now()),updated_at=now()
     where id=p_account_id;
  end if;
  if not found then raise exception 'Finance account not found' using errcode='P0002'; end if;
end
$$;

create or replace function public.finance_save_category(
  p_category_id uuid,
  p_name text,
  p_transaction_kind text,
  p_is_active boolean default true
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare v_uid text; v_row public.finance_categories%rowtype;
begin
  v_uid := public.finance_assert_actor('finance.categories.manage');
  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can manage Finance categories' using errcode='42501';
  end if;
  if nullif(trim(p_name),'') is null or p_transaction_kind not in ('income','expense','transfer') then
    raise exception 'Invalid Finance category details' using errcode='22023';
  end if;
  if p_category_id is null then
    insert into public.finance_categories(name,transaction_kind,is_active,created_by_uid)
    values(trim(p_name),p_transaction_kind,p_is_active,v_uid)
    returning * into v_row;
  else
    update public.finance_categories set name=trim(p_name),transaction_kind=p_transaction_kind,is_active=p_is_active
     where id=p_category_id returning * into v_row;
    if not found then raise exception 'Finance category not found' using errcode='P0002'; end if;
  end if;
  return to_jsonb(v_row);
end
$$;

create or replace function public.finance_archive_category(p_category_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  perform public.finance_assert_actor('finance.categories.manage');
  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can archive Finance categories' using errcode='42501';
  end if;
  update public.finance_categories set is_active=false where id=p_category_id;
  if not found then raise exception 'Finance category not found' using errcode='P0002'; end if;
end
$$;

revoke all on function public.finance_save_account(uuid,text,text,text,text,boolean) from public,anon;
revoke all on function public.finance_archive_account(uuid) from public,anon;
revoke all on function public.finance_save_category(uuid,text,text,boolean) from public,anon;
revoke all on function public.finance_archive_category(uuid) from public,anon;
grant execute on function public.finance_save_account(uuid,text,text,text,text,boolean) to authenticated;
grant execute on function public.finance_archive_account(uuid) to authenticated;
grant execute on function public.finance_save_category(uuid,text,text,boolean) to authenticated;
grant execute on function public.finance_archive_category(uuid) to authenticated;

commit;
