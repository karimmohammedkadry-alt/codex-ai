begin;

drop policy if exists sales_opportunities_insert on public.sales_opportunities;
create policy sales_opportunities_insert on public.sales_opportunities
for insert to authenticated
with check (
  private.is_active_codex_account()
  and created_by_uid = private.current_firebase_uid()
  and (
    private.has_codex_permission('sales.manage')
    or (
      private.has_codex_permission('sales.create_own')
      and owner_uid = private.current_firebase_uid()
      and stage = 'lead'
      and probability = 10
      and exists (select 1 from public.clients c where c.id = sales_opportunities.client_id)
    )
  )
);

drop policy if exists sales_opportunities_update on public.sales_opportunities;
create policy sales_opportunities_update on public.sales_opportunities
for update to authenticated
using (
  private.is_active_codex_account()
  and (
    private.has_codex_permission('sales.manage')
    or (private.has_codex_permission('sales.create_own') and owner_uid = private.current_firebase_uid())
  )
)
with check (
  private.is_active_codex_account()
  and (
    private.has_codex_permission('sales.manage')
    or (
      private.has_codex_permission('sales.create_own')
      and owner_uid = private.current_firebase_uid()
      and exists (select 1 from public.clients c where c.id = sales_opportunities.client_id)
    )
  )
);

drop policy if exists sales_quotations_insert on public.sales_quotations;
create policy sales_quotations_insert on public.sales_quotations
for insert to authenticated
with check (
  private.is_active_codex_account()
  and created_by_uid = private.current_firebase_uid()
  and (
    private.has_codex_permission('sales.manage')
    or (
      private.has_codex_permission('sales.create_own')
      and exists (select 1 from public.clients c where c.id = sales_quotations.client_id)
      and (
        opportunity_id is null
        or exists (
          select 1 from public.sales_opportunities o
          where o.id = sales_quotations.opportunity_id
            and o.owner_uid = private.current_firebase_uid()
        )
      )
    )
  )
);

drop policy if exists sales_quotations_update on public.sales_quotations;
create policy sales_quotations_update on public.sales_quotations
for update to authenticated
using (
  private.is_active_codex_account()
  and (
    private.has_codex_permission('sales.manage')
    or (private.has_codex_permission('sales.create_own') and created_by_uid = private.current_firebase_uid())
  )
)
with check (
  private.is_active_codex_account()
  and (
    private.has_codex_permission('sales.manage')
    or (
      private.has_codex_permission('sales.create_own')
      and created_by_uid = private.current_firebase_uid()
      and exists (select 1 from public.clients c where c.id = sales_quotations.client_id)
      and (
        opportunity_id is null
        or exists (
          select 1 from public.sales_opportunities o
          where o.id = sales_quotations.opportunity_id
            and o.owner_uid = private.current_firebase_uid()
        )
      )
    )
  )
);

do $verification$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='sales_opportunities'
      and policyname='sales_opportunities_insert' and cmd='INSERT'
      and position('clients' in coalesce(with_check,'')) > 0
  ) then
    raise exception 'Own-sales opportunity insert must validate client visibility';
  end if;
  if not exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='sales_quotations'
      and policyname='sales_quotations_insert' and cmd='INSERT'
      and position('clients' in coalesce(with_check,'')) > 0
  ) then
    raise exception 'Own-sales quotation insert must validate client visibility';
  end if;
end;
$verification$;

commit;