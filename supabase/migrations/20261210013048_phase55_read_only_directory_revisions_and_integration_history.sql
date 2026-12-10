revoke insert,update,delete on public.chat_contacts from authenticated;
grant select on public.chat_contacts to authenticated;
revoke insert,update,delete on public.knowledge_article_revisions from authenticated;
grant select on public.knowledge_article_revisions to authenticated;
revoke insert,update,delete on public.api_integration_checks from authenticated;
grant select on public.api_integration_checks to authenticated;
