-- Expose a minimal active-user directory for authenticated CODEX chat.
-- The SECURITY DEFINER function returns only fields needed to address a message;
-- it never exposes account emails or password/authentication metadata.
create or replace function public.get_chat_contacts()
returns table (
  firebase_uid text,
  full_name text,
  username text,
  role text,
  job_title text,
  department text
)
language sql
stable
security definer
set search_path = public
as $function$
  select u.firebase_uid, u.full_name, u.username, u.role, u.job_title, u.department
  from public.app_users u
  where u.is_active = true
    and public.is_active_codex_user()
  order by u.full_name asc;
$function$;

revoke all on function public.get_chat_contacts() from public, anon;
grant execute on function public.get_chat_contacts() to authenticated;
