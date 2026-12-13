-- A CRM prospect may be known before a phone number is discovered.
-- Keep the field optional at the database layer; the UI can still require it
-- for manually-created clients when appropriate.
alter table public.clients
  alter column phone drop not null;
