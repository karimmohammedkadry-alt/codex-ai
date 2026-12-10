drop view if exists public.chat_contacts;
create table if not exists public.chat_contacts(
 firebase_uid text primary key,
 full_name text not null,
 username text,
 role text not null,
 job_title text,
 department text,
 updated_at timestamptz not null default now()
);
alter table public.chat_contacts enable row level security;
revoke all on public.chat_contacts from anon;
grant select on public.chat_contacts to authenticated;
drop policy if exists chat_contacts_select on public.chat_contacts;
create policy chat_contacts_select on public.chat_contacts for select to authenticated
using(public.is_active_codex_user() and public.has_codex_permission('chat.view'));
create index if not exists chat_contacts_name_idx on public.chat_contacts(full_name);

create or replace function public.sync_chat_contact_directory()
returns trigger language plpgsql security definer
set search_path=pg_catalog,public,pg_temp
as $$
begin
 if tg_op='DELETE' then
  delete from public.chat_contacts where firebase_uid=old.firebase_uid;
  return old;
 end if;
 if new.is_active then
  insert into public.chat_contacts(firebase_uid,full_name,username,role,job_title,department,updated_at)
  values(new.firebase_uid,new.full_name,new.username,new.role,new.job_title,new.department,now())
  on conflict(firebase_uid) do update set full_name=excluded.full_name,username=excluded.username,role=excluded.role,job_title=excluded.job_title,department=excluded.department,updated_at=now();
 else
  delete from public.chat_contacts where firebase_uid=new.firebase_uid;
 end if;
 return new;
end; $$;
revoke all on function public.sync_chat_contact_directory() from public,anon,authenticated;
drop trigger if exists sync_chat_contact_directory on public.app_users;
create trigger sync_chat_contact_directory after insert or update or delete on public.app_users
for each row execute function public.sync_chat_contact_directory();

insert into public.chat_contacts(firebase_uid,full_name,username,role,job_title,department,updated_at)
select firebase_uid,full_name,username,role,job_title,department,now() from public.app_users where is_active=true
on conflict(firebase_uid) do update set full_name=excluded.full_name,username=excluded.username,role=excluded.role,job_title=excluded.job_title,department=excluded.department,updated_at=now();
