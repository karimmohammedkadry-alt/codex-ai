-- Department permissions and project contribution regression test.
-- Run only in an isolated/disposable Supabase project after applying
-- 20261216090000_employee_departments_and_project_contributions.sql.
-- All synthetic fixtures are inside one transaction and rolled back.

begin;

insert into public.app_users(firebase_uid, full_name, role, is_active)
values
  ('16660000-0000-4000-8000-000000000001', 'Phase66 Regression Owner', 'owner', true),
  ('16660000-0000-4000-8000-000000000002', 'Phase66 Regression Sales Member', 'member', true),
  ('16660000-0000-4000-8000-000000000003', 'Phase66 Regression Social Member', 'member', true),
  ('16660000-0000-4000-8000-000000000004', 'Phase66 Regression Non-Member', 'member', true)
on conflict (firebase_uid) do update
set full_name = excluded.full_name,
    role = excluded.role,
    is_active = true;

insert into public.projects(id, name, owner_uid, created_by_uid)
values (
  '16660000-0000-4000-8000-000000000010',
  'Phase66 Contribution Regression Project',
  '16660000-0000-4000-8000-000000000001',
  '16660000-0000-4000-8000-000000000001'
)
on conflict (id) do nothing;

insert into public.project_members(project_id, employee_uid, added_by_uid)
values
  ('16660000-0000-4000-8000-000000000010', '16660000-0000-4000-8000-000000000002', '16660000-0000-4000-8000-000000000001'),
  ('16660000-0000-4000-8000-000000000010', '16660000-0000-4000-8000-000000000003', '16660000-0000-4000-8000-000000000001')
on conflict (project_id, employee_uid) do nothing;

insert into public.user_permission_overrides(firebase_uid, permission_key, is_allowed, granted_by)
values
  ('16660000-0000-4000-8000-000000000002', 'users.manage', true, '16660000-0000-4000-8000-000000000001'),
  ('16660000-0000-4000-8000-000000000002', 'clients.view', false, '16660000-0000-4000-8000-000000000001')
on conflict (firebase_uid, permission_key) do update
set is_allowed = excluded.is_allowed,
    granted_by = excluded.granted_by;

set local role authenticated;
select pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"16660000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

select public.set_codex_user_department(
  '16660000-0000-4000-8000-000000000002',
  'sales'
);
select public.set_codex_user_department(
  '16660000-0000-4000-8000-000000000003',
  'social'
);

select public.set_project_member_contributions(
  '16660000-0000-4000-8000-000000000010',
  jsonb_build_array(
    jsonb_build_object('employee_uid', '16660000-0000-4000-8000-000000000002', 'contribution_percent', 60),
    jsonb_build_object('employee_uid', '16660000-0000-4000-8000-000000000003', 'contribution_percent', 40)
  )
);

do $owner_test$
declare
  v_total numeric(7,2);
begin
  if not private.has_codex_permission('projects.manage') then
    raise exception 'Owner must retain projects.manage';
  end if;

  if not private.has_codex_permission('users.manage') then
    raise exception 'Owner must retain users.manage';
  end if;

  select coalesce(sum(contribution_percent), 0)
    into v_total
    from public.project_member_contributions
   where project_id = '16660000-0000-4000-8000-000000000010';

  if v_total <> 100 then
    raise exception 'Expected contribution total 100; found %', v_total;
  end if;

  begin
    perform public.set_project_member_contributions(
      '16660000-0000-4000-8000-000000000010',
      jsonb_build_array(
        jsonb_build_object('employee_uid', '16660000-0000-4000-8000-000000000002', 'contribution_percent', 70),
        jsonb_build_object('employee_uid', '16660000-0000-4000-8000-000000000003', 'contribution_percent', 40)
      )
    );
    raise exception 'Contribution total above 100 unexpectedly succeeded';
  exception when check_violation then
    null;
  end;

  begin
    perform public.set_project_member_contributions(
      '16660000-0000-4000-8000-000000000010',
      jsonb_build_array(
        jsonb_build_object('employee_uid', '16660000-0000-4000-8000-000000000002', 'contribution_percent', 50),
        jsonb_build_object('employee_uid', '16660000-0000-4000-8000-000000000002', 'contribution_percent', 50)
      )
    );
    raise exception 'Duplicate employee contribution unexpectedly succeeded';
  exception when invalid_parameter_value then
    null;
  end;

  begin
    perform public.set_project_member_contributions(
      '16660000-0000-4000-8000-000000000010',
      jsonb_build_array(
        jsonb_build_object('employee_uid', '16660000-0000-4000-8000-000000000004', 'contribution_percent', 100)
      )
    );
    raise exception 'Non-member contribution unexpectedly succeeded';
  exception when foreign_key_violation then
    null;
  end;

  select coalesce(sum(contribution_percent), 0)
    into v_total
    from public.project_member_contributions
   where project_id = '16660000-0000-4000-8000-000000000010';

  if v_total <> 100 then
    raise exception 'Rejected contribution changes altered the previous total: %', v_total;
  end if;
end
$owner_test$;

-- The Sales department receives its defaults, while individual overrides
-- still take precedence and users.manage remains non-delegable.
select pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"16660000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);

do $sales_member_test$
declare
  v_count integer;
begin
  if not private.has_codex_permission('clients.update_assigned') then
    raise exception 'Sales department default permission was not applied';
  end if;

  if private.has_codex_permission('clients.view') then
    raise exception 'Explicit deny override did not take precedence over department default';
  end if;

  if private.has_codex_permission('users.manage') then
    raise exception 'Member override must not grant Owner-only users.manage';
  end if;

  if not private.has_codex_permission('projects.view') then
    raise exception 'Sales department should retain projects.view';
  end if;

  select count(*)
    into v_count
    from public.project_member_contributions
   where project_id = '16660000-0000-4000-8000-000000000010';

  if v_count <> 1 then
    raise exception 'Sales Member must only see their own contribution row; saw %', v_count;
  end if;

  begin
    perform public.set_codex_user_department(
      '16660000-0000-4000-8000-000000000003',
      'marketing'
    );
    raise exception 'Member unexpectedly changed another user department';
  exception when insufficient_privilege then
    null;
  end;

  begin
    perform public.set_project_member_contributions(
      '16660000-0000-4000-8000-000000000010',
      '[]'::jsonb
    );
    raise exception 'Member without projects.manage unexpectedly changed contributions';
  exception when insufficient_privilege then
    null;
  end;

  begin
    insert into public.project_member_contributions(
      project_id, employee_uid, contribution_percent, assigned_by_uid
    )
    values (
      '16660000-0000-4000-8000-000000000010',
      '16660000-0000-4000-8000-000000000002',
      1,
      '16660000-0000-4000-8000-000000000002'
    );
    raise exception 'Direct contribution insert unexpectedly succeeded';
  exception when insufficient_privilege then
    null;
  end;
end
$sales_member_test$;

select pg_catalog.set_config(
  'request.jwt.claims',
  '{"sub":"16660000-0000-4000-8000-000000000003","role":"authenticated"}',
  true
);

do $social_member_test$
declare
  v_count integer;
begin
  if not private.has_codex_permission('social.manage') then
    raise exception 'Social department default permission was not applied';
  end if;

  select count(*)
    into v_count
    from public.project_member_contributions
   where project_id = '16660000-0000-4000-8000-000000000010';

  if v_count <> 1 then
    raise exception 'Social Member must only see their own contribution row; saw %', v_count;
  end if;
end
$social_member_test$;

rollback;
