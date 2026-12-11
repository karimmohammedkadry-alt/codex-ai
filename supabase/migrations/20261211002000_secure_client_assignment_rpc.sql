-- Explicitly authorized assignment endpoint. It updates only the assignment field.
create or replace function public.assign_client_to_user(
  p_client_id uuid,
  p_assignee_uid text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.current_firebase_uid() is null then
    raise exception 'Authentication required';
  end if;

  if not public.has_codex_permission('clients.assign') then
    raise exception 'Permission denied: clients.assign';
  end if;

  if p_assignee_uid is not null and not exists (
    select 1 from public.app_users
     where firebase_uid = p_assignee_uid
       and is_active = true
  ) then
    raise exception 'The selected assignee is not an active CODEX user';
  end if;

  update public.clients
     set assigned_to_user_id = p_assignee_uid,
         updated_at = now()
   where id = p_client_id
     and is_archived = false;

  if not found then
    raise exception 'Client not found or archived';
  end if;
end;
$$;

revoke all on function public.assign_client_to_user(uuid, text) from public, anon;
grant execute on function public.assign_client_to_user(uuid, text) to authenticated;
