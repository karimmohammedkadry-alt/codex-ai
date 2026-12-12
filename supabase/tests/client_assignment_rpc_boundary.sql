-- Manual integration test. Run after 20261212153729_enforce_client_assignment_rpc_boundary.sql
-- in a disposable Supabase project.
begin;

insert into public.app_users(firebase_uid,full_name,role,is_active) values
 ('55555555-5555-4555-8555-555555555555','Assignment Boundary Owner','owner',true),
 ('66666666-6666-4666-8666-666666666666','Assignment Boundary Member','member',true)
on conflict(firebase_uid) do update
set full_name=excluded.full_name,role=excluded.role,is_active=true;

insert into public.clients(id,full_name,assigned_to_user_id,created_by_user_id)
values ('77777777-7777-4777-8777-777777777777','Assignment Boundary Client',null,
 '55555555-5555-4555-8555-555555555555')
on conflict(id) do update
set assigned_to_user_id=null,created_by_user_id=excluded.created_by_user_id;

set local role authenticated;
select set_config('request.jwt.claims',
 '{"sub":"55555555-5555-4555-8555-555555555555","role":"authenticated"}',true);

do $$
begin
  begin
    update public.clients
       set assigned_to_user_id='66666666-6666-4666-8666-666666666666'
     where id='77777777-7777-4777-8777-777777777777';
    raise exception 'Direct assignment update unexpectedly succeeded';
  exception when insufficient_privilege then
    null;
  end;
end $$;

do $$
begin
  begin
    insert into public.clients(id,full_name,assigned_to_user_id,created_by_user_id)
    values ('88888888-8888-4888-8888-888888888888','Direct Assigned Insert',
      '66666666-6666-4666-8666-666666666666','55555555-5555-4555-8555-555555555555');
    raise exception 'Direct assigned-client insert unexpectedly succeeded';
  exception when insufficient_privilege then
    null;
  end;
end $$;

select public.assign_client_to_user(
 '77777777-7777-4777-8777-777777777777'::uuid,
 '66666666-6666-4666-8666-666666666666'
);

do $$
declare
  v_assignee text;
  v_history_count integer;
begin
  select assigned_to_user_id into v_assignee
    from public.clients where id='77777777-7777-4777-8777-777777777777';
  if v_assignee <> '66666666-6666-4666-8666-666666666666' then
    raise exception 'Approved assignment RPC did not update the client';
  end if;

  select count(*) into v_history_count
    from public.client_assignments
   where client_id='77777777-7777-4777-8777-777777777777'
     and employee_uid='66666666-6666-4666-8666-666666666666'
     and unassigned_at is null;
  if v_history_count <> 1 then
    raise exception 'Expected exactly one active assignment-history row; got %',v_history_count;
  end if;
end $$;

rollback;
