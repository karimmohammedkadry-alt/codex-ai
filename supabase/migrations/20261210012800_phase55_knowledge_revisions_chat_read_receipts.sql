alter table public.knowledge_articles
 add column if not exists article_type text not null default 'guide',
 add column if not exists tags text[] not null default '{}',
 add column if not exists related_entity_type text,
 add column if not exists related_entity_id uuid,
 add column if not exists review_due_at date,
 add column if not exists version integer not null default 1;
alter table public.knowledge_articles drop constraint if exists knowledge_articles_article_type_check;
alter table public.knowledge_articles add constraint knowledge_articles_article_type_check check(article_type in('sop','guide','troubleshooting','policy','reference'));
alter table public.knowledge_articles drop constraint if exists knowledge_articles_related_entity_type_check;
alter table public.knowledge_articles add constraint knowledge_articles_related_entity_type_check check(related_entity_type is null or related_entity_type in('project','task','client','social_campaign'));
alter table public.knowledge_articles drop constraint if exists knowledge_articles_version_check;
alter table public.knowledge_articles add constraint knowledge_articles_version_check check(version>=1);
create index if not exists knowledge_articles_tags_gin_idx on public.knowledge_articles using gin(tags);
create index if not exists knowledge_articles_related_entity_idx on public.knowledge_articles(related_entity_type,related_entity_id);

create table if not exists public.knowledge_article_revisions(
 id uuid primary key default gen_random_uuid(),
 article_id uuid not null references public.knowledge_articles(id) on delete cascade,
 version integer not null,title text not null,summary text,content text not null,category text not null,
 article_type text not null,tags text[] not null default '{}',visibility text not null,
 related_entity_type text,related_entity_id uuid,review_due_at date,changed_by_uid text,
 changed_at timestamptz not null default now(),unique(article_id,version)
);
alter table public.knowledge_article_revisions enable row level security;
revoke all on public.knowledge_article_revisions from anon;
grant select on public.knowledge_article_revisions to authenticated;
create policy knowledge_article_revisions_read on public.knowledge_article_revisions for select to authenticated
using(exists(select 1 from public.knowledge_articles a where a.id=knowledge_article_revisions.article_id and
 ((a.status='published' and a.visibility='team' and public.has_codex_permission('knowledge.view'))
 or a.author_uid=public.current_firebase_uid() or public.has_codex_permission('knowledge.manage'))));

create or replace function public.snapshot_knowledge_article_revision()
returns trigger language plpgsql security definer
set search_path=pg_catalog,public,pg_temp
as $$
begin
 if row(old.title,old.summary,old.content,old.category,old.visibility,old.article_type,old.tags,old.related_entity_type,old.related_entity_id,old.review_due_at)
 is distinct from
 row(new.title,new.summary,new.content,new.category,new.visibility,new.article_type,new.tags,new.related_entity_type,new.related_entity_id,new.review_due_at) then
  insert into public.knowledge_article_revisions(article_id,version,title,summary,content,category,article_type,tags,visibility,related_entity_type,related_entity_id,review_due_at,changed_by_uid)
  values(old.id,old.version,old.title,old.summary,old.content,old.category,old.article_type,old.tags,old.visibility,old.related_entity_type,old.related_entity_id,old.review_due_at,public.current_firebase_uid());
  new.version:=old.version+1;
 end if;
 return new;
end; $$;
revoke all on function public.snapshot_knowledge_article_revision() from public,anon,authenticated;
drop trigger if exists knowledge_article_revision_snapshot on public.knowledge_articles;
create trigger knowledge_article_revision_snapshot before update on public.knowledge_articles for each row execute function public.snapshot_knowledge_article_revision();

create index if not exists internal_messages_recipient_unread_idx on public.internal_messages(recipient_uid,created_at desc) where read_at is null and team_wide=false;
drop policy if exists messages_update_recipient on public.internal_messages;
create policy messages_update_recipient on public.internal_messages for update to authenticated
using(public.is_active_codex_user() and team_wide=false and recipient_uid=public.current_firebase_uid())
with check(public.is_active_codex_user() and team_wide=false and recipient_uid=public.current_firebase_uid());

create or replace function public.guard_internal_message_read_update()
returns trigger language plpgsql security invoker
set search_path=pg_catalog,public,pg_temp
as $$
begin
 if not public.is_active_codex_user() or old.team_wide or old.recipient_uid is distinct from public.current_firebase_uid() then
  raise exception 'Only the active recipient may mark a direct message as read';
 end if;
 if row(new.id,new.sender_uid,new.recipient_uid,new.team_wide,new.subject,new.body,new.created_at)
 is distinct from row(old.id,old.sender_uid,old.recipient_uid,old.team_wide,old.subject,old.body,old.created_at) then
  raise exception 'Message content and sender fields are immutable';
 end if;
 if old.read_at is not null or new.read_at is null then raise exception 'A message read receipt can only be set once'; end if;
 new.read_at:=now();
 return new;
end; $$;
revoke all on function public.guard_internal_message_read_update() from public,anon,authenticated;
drop trigger if exists internal_message_read_guard on public.internal_messages;
create trigger internal_message_read_guard before update on public.internal_messages for each row execute function public.guard_internal_message_read_update();
