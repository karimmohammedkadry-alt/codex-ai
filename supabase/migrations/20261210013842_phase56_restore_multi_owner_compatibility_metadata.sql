drop index if exists public.app_users_single_owner_uq;
comment on table public.app_users is
  'CODEX users authenticated by Supabase Auth. Multiple active Owner accounts are supported; firebase_uid is a legacy column name storing auth.uid() as text.';
