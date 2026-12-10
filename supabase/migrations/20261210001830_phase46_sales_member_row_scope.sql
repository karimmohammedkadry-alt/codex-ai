drop policy if exists sales_opportunities_read on public.sales_opportunities;
create policy sales_opportunities_read on public.sales_opportunities
for select to authenticated
using (
  public.is_active_codex_user()
  and (
    public.has_codex_permission('sales.manage')
    or (
      public.has_codex_permission('sales.view')
      and (
        owner_uid=public.current_firebase_uid()
        or created_by_uid=public.current_firebase_uid()
      )
    )
  )
);

drop policy if exists sales_quotations_read on public.sales_quotations;
create policy sales_quotations_read on public.sales_quotations
for select to authenticated
using (
  public.is_active_codex_user()
  and (
    public.has_codex_permission('sales.manage')
    or (
      public.has_codex_permission('sales.view')
      and (
        created_by_uid=public.current_firebase_uid()
        or exists(
          select 1 from public.sales_opportunities o
          where o.id=sales_quotations.opportunity_id
            and (
              o.owner_uid=public.current_firebase_uid()
              or o.created_by_uid=public.current_firebase_uid()
            )
        )
      )
    )
  )
);

drop policy if exists sales_quotation_items_read on public.sales_quotation_items;
create policy sales_quotation_items_read on public.sales_quotation_items
for select to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('sales.view')
  and exists(
    select 1 from public.sales_quotations q
    where q.id=sales_quotation_items.quotation_id
      and (
        public.has_codex_permission('sales.manage')
        or q.created_by_uid=public.current_firebase_uid()
        or exists(
          select 1 from public.sales_opportunities o
          where o.id=q.opportunity_id
            and (
              o.owner_uid=public.current_firebase_uid()
              or o.created_by_uid=public.current_firebase_uid()
            )
        )
      )
  )
);
