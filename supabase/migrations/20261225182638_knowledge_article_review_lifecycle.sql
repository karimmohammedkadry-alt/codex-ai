alter table public.knowledge_articles
  add column if not exists submitted_by_uid text,
  add column if not exists submitted_at timestamptz,
  add column if not exists reviewed_by_uid text,
  add column if not exists reviewed_at timestamptz,
  add column if not exists review_comment text;

alter table public.knowledge_articles
  drop constraint if exists knowledge_articles_status_check;
alter table public.knowledge_articles
  add constraint knowledge_articles_status_check
  check (status = any (array['draft','pending_review','published','archived']::text[]));

create index if not exists idx_knowledge_articles_pending_review
  on public.knowledge_articles (submitted_at desc, id)
  where status = 'pending_review';

create or replace function public.guard_knowledge_article_review_lifecycle()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_review_rpc boolean :=
    coalesce(pg_catalog.current_setting('codex.knowledge_review_rpc', true), 'off') = 'on';
  v_content_changed boolean := false;
begin
  if tg_op = 'INSERT' then
    if new.status <> 'draft'
       or new.published_at is not null
       or new.submitted_by_uid is not null
       or new.submitted_at is not null
       or new.reviewed_by_uid is not null
       or new.reviewed_at is not null
       or new.review_comment is not null then
      raise exception 'Knowledge articles must be created as drafts';
    end if;
    return new;
  end if;
  if v_review_rpc then return new; end if;
  v_content_changed :=
    old.title is distinct from new.title
    or old.slug is distinct from new.slug
    or old.summary is distinct from new.summary
    or old.content is distinct from new.content
    or old.category is distinct from new.category
    or old.visibility is distinct from new.visibility
    or old.article_type is distinct from new.article_type
    or old.tags is distinct from new.tags
    or old.related_entity_type is distinct from new.related_entity_type
    or old.related_entity_id is distinct from new.related_entity_id
    or old.review_due_at is distinct from new.review_due_at;
  if v_content_changed then
    if new.status is distinct from old.status
       or new.published_at is distinct from old.published_at
       or new.submitted_by_uid is distinct from old.submitted_by_uid
       or new.submitted_at is distinct from old.submitted_at
       or new.reviewed_by_uid is distinct from old.reviewed_by_uid
       or new.reviewed_at is distinct from old.reviewed_at
       or new.review_comment is distinct from old.review_comment then
      raise exception 'Article content edits cannot change review state directly';
    end if;
    if old.status in ('published','pending_review') then
      new.status := 'draft';
      new.published_at := null;
      new.submitted_by_uid := null;
      new.submitted_at := null;
      new.reviewed_by_uid := null;
      new.reviewed_at := null;
      new.review_comment := null;
    end if;
  end if;
  if new.status is distinct from old.status
     or new.published_at is distinct from old.published_at
     or new.submitted_by_uid is distinct from old.submitted_by_uid
     or new.submitted_at is distinct from old.submitted_at
     or new.reviewed_by_uid is distinct from old.reviewed_by_uid
     or new.reviewed_at is distinct from old.reviewed_at
     or new.review_comment is distinct from old.review_comment then
    raise exception 'Knowledge article review state must be changed through its review RPC';
  end if;
  return new;
end;
$$;

drop trigger if exists knowledge_article_review_lifecycle_guard
  on public.knowledge_articles;
create trigger knowledge_article_review_lifecycle_guard
before insert or update on public.knowledge_articles
for each row execute function public.guard_knowledge_article_review_lifecycle();

create or replace function public.submit_knowledge_article_for_review(p_article_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid text := private.current_firebase_uid();
  v_id uuid;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('knowledge.manage') then
    raise exception 'knowledge.manage permission is required' using errcode = '42501';
  end if;
  if p_article_id is null then
    raise exception 'Article ID is required' using errcode = '22023';
  end if;
  perform pg_catalog.set_config('codex.knowledge_review_rpc', 'on', true);
  update public.knowledge_articles
     set status = 'pending_review',
         submitted_by_uid = v_uid,
         submitted_at = pg_catalog.clock_timestamp(),
         reviewed_by_uid = null,
         reviewed_at = null,
         review_comment = null,
         published_at = null,
         updated_at = pg_catalog.clock_timestamp()
   where id = p_article_id and status = 'draft'
  returning id into v_id;
  perform pg_catalog.set_config('codex.knowledge_review_rpc', 'off', true);
  if v_id is null then
    raise exception 'Only an existing draft can be submitted for review' using errcode = 'P0002';
  end if;
  return v_id;
end;
$$;

create or replace function public.review_knowledge_article(
  p_article_id uuid, p_decision text, p_comment text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid text := private.current_firebase_uid();
  v_article public.knowledge_articles%rowtype;
  v_id uuid;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('knowledge.manage') then
    raise exception 'knowledge.manage permission is required' using errcode = '42501';
  end if;
  if p_article_id is null
     or p_decision is null
     or p_decision not in ('approved','rejected','archived','unpublished') then
    raise exception 'Invalid knowledge article review decision' using errcode = '22023';
  end if;
  if p_decision = 'rejected'
     and nullif(pg_catalog.btrim(coalesce(p_comment,'')), '') is null then
    raise exception 'A rejection comment is required' using errcode = '22023';
  end if;
  select * into v_article from public.knowledge_articles where id = p_article_id for update;
  if not found then raise exception 'Knowledge article was not found' using errcode = 'P0002'; end if;
  if p_decision in ('approved','rejected') then
    if v_article.status <> 'pending_review'
       or v_article.submitted_by_uid is not distinct from v_uid then
      raise exception 'Article is not pending review or reviewer is the submitter' using errcode = '42501';
    end if;
  elsif p_decision = 'archived' then
    if v_article.status <> 'published' then
      raise exception 'Only a published article can be archived' using errcode = 'P0002';
    end if;
  elsif p_decision = 'unpublished' then
    if v_article.status not in ('published','archived') then
      raise exception 'Only a published or archived article can return to draft' using errcode = 'P0002';
    end if;
  end if;
  perform pg_catalog.set_config('codex.knowledge_review_rpc', 'on', true);
  update public.knowledge_articles
     set status = case p_decision
           when 'approved' then 'published'
           when 'rejected' then 'draft'
           when 'archived' then 'archived'
           else 'draft'
         end,
         published_at = case
           when p_decision = 'approved' then pg_catalog.clock_timestamp()
           when p_decision in ('rejected','unpublished') then null
           else published_at
         end,
         reviewed_by_uid = v_uid,
         reviewed_at = pg_catalog.clock_timestamp(),
         review_comment = nullif(pg_catalog.btrim(coalesce(p_comment,'')), ''),
         updated_at = pg_catalog.clock_timestamp()
   where id = p_article_id
  returning id into v_id;
  perform pg_catalog.set_config('codex.knowledge_review_rpc', 'off', true);
  return v_id;
end;
$$;

revoke all on function public.submit_knowledge_article_for_review(uuid) from public, anon;
revoke all on function public.review_knowledge_article(uuid, text, text) from public, anon;
grant execute on function public.submit_knowledge_article_for_review(uuid) to authenticated;
grant execute on function public.review_knowledge_article(uuid, text, text) to authenticated;

comment on column public.knowledge_articles.submitted_by_uid is 'User who submitted the current article revision for review.';
comment on column public.knowledge_articles.reviewed_by_uid is 'User who made the latest approval, rejection, archive, or unpublish decision.';
