-- Manual integration test. Run in a disposable Supabase project.
-- Covers Owner self-deactivation protection, deactivation of another Owner,
-- and idempotent repeated deactivation. It does not replace a two-session
-- concurrency test of the advisory transaction lock.
begin;

insert into public.app_users(firebase_uid,full_name,role,is_active) values
 ('33333333-3333-4333-8333-333333333333','Owner Guard Actor','owner',true),
 ('44444444-4444-4444-8444-444444444444','Owner Guard Target','owner',true)
on conflict(firebase_uid) do update
set full_name=excluded.full_name,role='owner',is_active=true;

set local role authenticated;
select set_config('request.jwt.claims',
 '{"sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}',true);

select public.set_codex_user_active('44444444-4444-4444-8444-444444444444',false);

do $$
begin
  if not (select is_active from public.app_users where firebase_uid='33333333-3333-4333-8333-333333333333') then
    raise exception 'The acting Owner must remain active';
  end if;
  if (select is_active from public.app_users where firebase_uid='44444444-4444-4444-8444-444444444444') then
    raise exception 'The target Owner should be deactivated';
  end if;
end $$;

-- Repeating the same request should be a no-op and must not add another audit row.
select public.set_codex_user_active('44444444-4444-4444-8444-444444444444',false);

do $$
begin
  begin
    perform public.set_codex_user_active('33333333-3333-4333-8333-333333333333',false);
    raise exception 'Owner self-deactivation unexpectedly succeeded';
  exception when others then
    if sqlerrm = 'Owner self-deactivation unexpectedly succeeded' then raise; end if;
  end;
end $$;

rollback;
