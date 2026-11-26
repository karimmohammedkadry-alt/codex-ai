-- Trusted Owner bootstrap template. Multiple active Owners are supported.
-- 1) In Supabase Dashboard > Authentication > Users, create the initial user with:
--    email: owner@codex.invalid
--    a strong temporary password, with email confirmed.
-- 2) Copy that user's Auth UID and replace the placeholder below.
-- 3) For another Owner, use a different username/full_name and the second Auth UID.
-- 4) Run this in SQL Editor. Then sign in with the selected username.
-- 5) Change the temporary password immediately from the in-app Profile page.
insert into public.app_users(firebase_uid, username, full_name, role, is_active)
values ('REPLACE_WITH_SUPABASE_AUTH_UID', 'owner', 'CODEX Owner', 'owner', true)
on conflict (firebase_uid) do update
set username = excluded.username,
    full_name = excluded.full_name,
    role = 'owner',
    is_active = true;

-- Additional Owner accounts may be provisioned through the same trusted process.
-- Admin and Member accounts are created from the application.
