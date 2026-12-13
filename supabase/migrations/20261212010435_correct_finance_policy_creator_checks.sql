-- Correct finance creator checks: enforce creator identity on INSERT only.
-- UPDATE keeps finance-manager workflows available; immutable-creator triggers
-- prevent changing the original audit identity.
drop policy if exists client_payments_insert on public.client_payments;
create policy client_payments_insert
on public.client_payments
for insert
to authenticated
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('finance.manage')
  and created_by_uid = public.current_firebase_uid()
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
);
