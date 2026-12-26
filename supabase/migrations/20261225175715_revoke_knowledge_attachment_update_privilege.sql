-- Attachment metadata is immutable after creation; only SELECT, INSERT and
-- DELETE are needed by the client. Remove any inherited/default UPDATE grant.
revoke all on table public.knowledge_article_attachments from anon, public, authenticated;
grant select, insert, delete on table public.knowledge_article_attachments to authenticated;
