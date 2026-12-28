-- Expose only active CODEX staff to authenticated ticket managers.
-- This avoids broadening direct SELECT access on app_users.
create or replace function public.list_support_ticket_assignees()
returns table (
  firebase_uid text,
  full_name text,
  department text,
  job_title text
)
language plpgsql
stable
security definer
set search_path to ''
as $function$
begin
  if not private.is_active_codex_account()
     or not private.has_codex_permission('tickets.manage'::text) then
    raise exception 'Ticket management permission is required'
      using errcode = '42501';
  end if;

  return query
  select u.firebase_uid, u.full_name, u.department, u.job_title
    from public.app_users u
   where u.is_active is true
     and u.deleted_at is null
   order by u.full_name;
end;
$function$;

revoke all on function public.list_support_ticket_assignees()
  from public, anon, authenticated;
grant execute on function public.list_support_ticket_assignees()
  to authenticated;
