-- Harden finance record ownership and project-financial relationships.
-- Preserve existing finance.view / finance.manage permission semantics.

drop policy if exists client_payments_insert on public.client_payments;
create policy client_payments_insert
on public.client_payments
for insert
to authenticated
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
);

drop policy if exists client_payments_update on public.client_payments;
create policy client_payments_update
on public.client_payments
for update
to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
)
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
);

drop policy if exists client_payments_delete on public.client_payments;
create policy client_payments_delete
on public.client_payments
for delete
to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
);

drop policy if exists client_payments_view on public.client_payments;
create policy client_payments_view
on public.client_payments
for select
to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.view')
);

drop policy if exists operational_expenses_insert on public.operational_expenses;
create policy operational_expenses_insert
on public.operational_expenses
for insert
to authenticated
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
  and created_by_uid = public.current_firebase_uid()
);

drop policy if exists operational_expenses_update on public.operational_expenses;
create policy operational_expenses_update
on public.operational_expenses
for update
to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
)
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
  and created_by_uid = public.current_firebase_uid()
);

drop policy if exists operational_expenses_delete on public.operational_expenses;
create policy operational_expenses_delete
on public.operational_expenses
for delete
to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
);

drop policy if exists operational_expenses_view on public.operational_expenses;
create policy operational_expenses_view
on public.operational_expenses
for select
to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.view')
);

drop policy if exists project_financials_insert on public.project_financials;
create policy project_financials_insert
on public.project_financials
for insert
to authenticated
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
  and exists (select 1 from public.projects p where p.id = project_financials.project_id)
);

drop policy if exists project_financials_update on public.project_financials;
create policy project_financials_update
on public.project_financials
for update
to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
  and exists (select 1 from public.projects p where p.id = project_financials.project_id)
)
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
  and exists (select 1 from public.projects p where p.id = project_financials.project_id)
);

drop policy if exists project_financials_delete on public.project_financials;
create policy project_financials_delete
on public.project_financials
for delete
to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
  and exists (select 1 from public.projects p where p.id = project_financials.project_id)
);

drop policy if exists project_financials_view on public.project_financials;
create policy project_financials_view
on public.project_financials
for select
to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.view')
  and exists (select 1 from public.projects p where p.id = project_financials.project_id)
);

-- Keep creator audit fields immutable for authenticated users while allowing
-- finance managers to edit records created by other team members.
create or replace function public.prevent_finance_creator_reassignment()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if auth.role() is distinct from 'service_role'
     and new.created_by_uid is distinct from old.created_by_uid then
    raise exception 'created_by_uid is immutable';
  end if;
  return new;
end;
$function$;

drop trigger if exists client_payments_creator_immutable on public.client_payments;
create trigger client_payments_creator_immutable
before update of created_by_uid on public.client_payments
for each row execute function public.prevent_finance_creator_reassignment();

drop trigger if exists operational_expenses_creator_immutable on public.operational_expenses;
create trigger operational_expenses_creator_immutable
before update of created_by_uid on public.operational_expenses
for each row execute function public.prevent_finance_creator_reassignment();

revoke all on function public.prevent_finance_creator_reassignment() from public, anon, authenticated;
grant execute on function public.prevent_finance_creator_reassignment() to service_role;
