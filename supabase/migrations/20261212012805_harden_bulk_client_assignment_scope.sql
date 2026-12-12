create or replace function public.assign_clients_bulk(p_client_ids uuid[], p_employee_uid text, p_note text default null)
returns integer
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_actor_uid text := public.current_firebase_uid();
  v_affected integer;
begin
  if v_actor_uid is null or not public.is_active_codex_user() then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if not public.has_codex_permission('clients.assign') then
    raise exception 'Not authorized to assign clients' using errcode = '42501';
  end if;

  if p_employee_uid is null or not exists (
    select 1 from public.app_users u
     where u.firebase_uid = p_employee_uid
       and u.is_active
       and u.role = 'member'
  ) then
    raise exception 'Target Member is missing, inactive, or not a Member';
  end if;

  if coalesce(array_length(p_client_ids, 1), 0) = 0 then
    return 0;
  end if;

  -- Lock only eligible, non-archived clients in a stable order.
  perform 1
    from public.clients c
   where c.id = any(p_client_ids)
     and not c.is_archived
   order by c.id
   for update;

  -- Close current assignments only for eligible clients.
  update public.client_assignments ca
     set unassigned_at = now()
    from public.clients c
   where c.id = ca.client_id
     and c.id = any(p_client_ids)
     and not c.is_archived
     and ca.unassigned_at is null;

  -- Derive history rows from the exact set of client rows updated.
  with updated_clients as (
    update public.clients c
       set assigned_to_user_id = p_employee_uid,
           updated_at = now()
     where c.id = any(p_client_ids)
       and not c.is_archived
    returning c.id
  )
  insert into public.client_assignments(
    client_id, employee_uid, assigned_by_uid, assignment_note
  )
  select id, p_employee_uid, v_actor_uid, p_note
    from updated_clients;

  get diagnostics v_affected = row_count;
  return v_affected;
end
$function$;
