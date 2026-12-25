-- Catalog-only regression for the knowledge article review lifecycle.
-- No knowledge articles, users, or attachments are created.
begin;
select plan(7);

select ok(
  exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='knowledge_articles'
      and column_name='submitted_by_uid' and data_type='text'
  ) and exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='knowledge_articles'
      and column_name='reviewed_by_uid' and data_type='text'
  ),
  'article review actor fields exist'
);

select ok(
  exists (
    select 1 from pg_constraint
    where conrelid='public.knowledge_articles'::regclass
      and conname='knowledge_articles_status_check'
      and pg_get_constraintdef(oid) like '%pending_review%'
  ),
  'pending_review is a valid article status'
);

select ok(
  exists (
    select 1 from pg_trigger
    where tgrelid='public.knowledge_articles'::regclass
      and tgname='knowledge_article_review_lifecycle_guard'
      and not tgisinternal
  ),
  'review state transitions are guarded by a database trigger'
);

select ok(
  has_function_privilege('authenticated','public.submit_knowledge_article_for_review(uuid)','EXECUTE'),
  'authenticated users can call the submit RPC'
);

select ok(
  has_function_privilege('authenticated','public.review_knowledge_article(uuid,text,text)','EXECUTE'),
  'authenticated users can call the review RPC'
);

select ok(
  not has_function_privilege('anon','public.submit_knowledge_article_for_review(uuid)','EXECUTE')
  and not has_function_privilege('anon','public.review_knowledge_article(uuid,text,text)','EXECUTE'),
  'anonymous users cannot call knowledge review RPCs'
);

select ok(
  exists (
    select 1 from pg_indexes
    where schemaname='public' and tablename='knowledge_articles'
      and indexname='idx_knowledge_articles_pending_review'
  ),
  'pending review queue has a supporting index'
);

select * from finish();
rollback;
