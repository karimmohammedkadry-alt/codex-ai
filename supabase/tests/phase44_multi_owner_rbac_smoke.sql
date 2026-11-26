-- Transactional smoke test for multiple Owners and Owner/Admin/Member RBAC.
-- Run only in a disposable/staging database. All fixture rows roll back.
begin;
insert into public.app_users(firebase_uid,username,full_name,role,is_active) values
 ('44000000-0000-4000-8000-000000000001','phase44-owner-a','Phase 44 Owner A','owner',true),
 ('44000000-0000-4000-8000-000000000002','phase44-owner-b','Phase 44 Owner B','owner',true),
 ('44000000-0000-4000-8000-000000000003','phase44-admin','Phase 44 Admin','admin',true),
 ('44000000-0000-4000-8000-000000000004','phase44-member','Phase 44 Member','member',true);

do $$ declare n integer; begin
 select count(*) into n from public.app_users
 where role='owner' and firebase_uid in ('44000000-0000-4000-8000-000000000001','44000000-0000-4000-8000-000000000002');
 if n <> 2 then raise exception 'Multiple active Owners are not supported'; end if;
end $$;

select set_config('request.jwt.claim.sub','44000000-0000-4000-8000-000000000001',true);
do $$ begin
 if not public.has_codex_permission('users.manage') then raise exception 'Owner missing users.manage'; end if;
 perform public.set_codex_user_permission('44000000-0000-4000-8000-000000000004','clients.manage',true);
end $$;

select set_config('request.jwt.claim.sub','44000000-0000-4000-8000-000000000004',true);
do $$ begin
 if not public.has_codex_permission('clients.manage') then raise exception 'Member override was not applied'; end if;
 if public.has_codex_permission('users.manage') then raise exception 'Member unexpectedly has users.manage'; end if;
end $$;

select set_config('request.jwt.claim.sub','44000000-0000-4000-8000-000000000003',true);
do $$ begin
 if not public.has_codex_permission('clients.assign') then raise exception 'Admin baseline missing clients.assign'; end if;
 if public.has_codex_permission('users.manage') then raise exception 'Admin unexpectedly has users.manage'; end if;
 begin
  perform public.set_codex_user_permission('44000000-0000-4000-8000-000000000004','clients.manage',false);
  raise exception 'Admin unexpectedly changed user permissions';
 exception when insufficient_privilege then null;
 end;
end $$;
rollback;
