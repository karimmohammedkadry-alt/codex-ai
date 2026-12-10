create or replace view public.chat_contacts
with (security_barrier = true)
as
select u.firebase_uid,u.full_name,u.username,u.role,u.job_title,u.department
from public.app_users u
where u.is_active=true
and public.is_active_codex_user()
and public.has_codex_permission('chat.view');

revoke all on public.chat_contacts from anon;
grant select on public.chat_contacts to authenticated;
drop function if exists public.get_chat_contacts();
