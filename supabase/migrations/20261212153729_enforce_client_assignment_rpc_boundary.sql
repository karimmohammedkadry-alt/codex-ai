create or replace function public.guard_client_assignment_fields()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if tg_op = 'INSERT' then
    if new.assigned_to_user_id is not null
       and current_user not in ('postgres', 'service_role', 'supabase_admin') then
      raise exception 'Client assignment must use the approved assignment RPC'
        using errcode = '42501';
    end if;
    return new;
  end if;

  if new.assigned_to_user_id is distinct from old.assigned_to_user_id
     and current_user not in ('postgres', 'service_role', 'supabase_admin') then
    raise exception 'Client assignment must use the approved assignment RPC'
      using errcode = '42501';
  end if;

  if new.created_by_user_id is distinct from old.created_by_user_id
     and public.current_codex_role() <> 'admin' then
    raise exception 'Only an admin may correct client creator metadata';
  end if;

  if public.current_codex_role() = 'employee'
     and new.is_archived is distinct from old.is_archived then
    raise exception 'Employees cannot archive clients';
  end if;

  new.updated_at = pg_catalog.now();
  return new;
end
$function$;

drop trigger if exists trg_guard_client_assignment_fields on public.clients;
create trigger trg_guard_client_assignment_fields
before insert or update on public.clients
for each row execute function public.guard_client_assignment_fields();
