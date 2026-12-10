drop policy if exists clients_select_scoped on public.clients;
create policy clients_select_scoped on public.clients
for select to authenticated
using (
  public.has_codex_permission('clients.view')
  and (
    public.has_codex_permission('clients.view_all')
    or (
      not is_archived
      and (
        assigned_to_user_id=public.current_firebase_uid()
        or exists(
          select 1 from public.sales_opportunities o
          where o.client_id=clients.id
            and o.owner_uid=public.current_firebase_uid()
            and public.has_codex_permission('sales.view')
        )
      )
    )
  )
);
