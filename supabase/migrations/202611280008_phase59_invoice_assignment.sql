-- Phase 59.8: Owner-controlled invoice assignment.
-- Branch-only migration. Do not apply to Production without explicit approval.
begin;

insert into public.permissions(permission_key, description)
values ('finance.invoices.assign', 'تعيين الفواتير إلى المالك أو مسؤول نشط')
on conflict (permission_key) do update
set description = excluded.description;

insert into public.role_permissions(role_key, permission_key, is_allowed)
select r.role_key, 'finance.invoices.assign', (r.role_key = 'owner')
from public.roles r
on conflict (role_key, permission_key) do update
set is_allowed = excluded.is_allowed;

create or replace function public.finance_assign_invoice(
  p_invoice_id uuid,
  p_assigned_to_uid text
) returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_target_role text;
  v_target_active boolean;
begin
  perform public.finance_assert_actor('finance.invoices.assign');

  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can reassign Finance invoices' using errcode = '42501';
  end if;

  select role, is_active
    into v_target_role, v_target_active
  from public.app_users
  where firebase_uid = p_assigned_to_uid;

  if not found or not v_target_active or v_target_role not in ('owner', 'admin') then
    raise exception 'Invoice assignee must be an active Owner or Admin' using errcode = '22023';
  end if;

  perform 1
  from public.finance_invoices
  where id = p_invoice_id
  for update;

  if not found then
    raise exception 'Finance invoice not found' using errcode = 'P0002';
  end if;

  update public.finance_invoices
  set assigned_to_uid = p_assigned_to_uid,
      updated_at = now()
  where id = p_invoice_id;
end
$$;

revoke all on function public.finance_assign_invoice(uuid, text) from public, anon;
grant execute on function public.finance_assign_invoice(uuid, text) to authenticated;

commit;
