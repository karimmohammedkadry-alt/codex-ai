-- Project lifecycle: phases, QA cases, bugs, and deployment history.
insert into public.permissions(permission_key, description) values
 ('phases.view','عرض مراحل تنفيذ المشروع'),
 ('phases.manage','إنشاء وتعديل مراحل تنفيذ المشروع'),
 ('qa.view','عرض اختبارات الجودة ونتائجها'),
 ('qa.manage','إدارة حالات واختبارات الجودة'),
 ('bugs.view','عرض العيوب المسجلة بالمشروعات'),
 ('bugs.create','تسجيل عيب جديد بالمشروع'),
 ('bugs.manage','تعيين العيوب وتحديث حالتها وإغلاقها'),
 ('deployments.view','عرض سجلات نشر المشروعات'),
 ('deployments.manage','إدارة عمليات النشر ونتائجها')
on conflict (permission_key) do update set description = excluded.description;

insert into public.role_permissions(role_key, permission_key, is_allowed)
values
 ('owner','phases.view',true),('owner','phases.manage',true),
 ('admin','phases.view',true),('admin','phases.manage',true),
 ('member','phases.view',true),('member','phases.manage',false),
 ('owner','qa.view',true),('owner','qa.manage',true),
 ('admin','qa.view',true),('admin','qa.manage',true),
 ('member','qa.view',true),('member','qa.manage',false),
 ('owner','bugs.view',true),('owner','bugs.create',true),('owner','bugs.manage',true),
 ('admin','bugs.view',true),('admin','bugs.create',true),('admin','bugs.manage',true),
 ('member','bugs.view',true),('member','bugs.create',true),('member','bugs.manage',false),
 ('owner','deployments.view',true),('owner','deployments.manage',true),
 ('admin','deployments.view',true),('admin','deployments.manage',true),
 ('member','deployments.view',true),('member','deployments.manage',false)
on conflict (role_key, permission_key) do update set is_allowed = excluded.is_allowed;

create table public.project_phases (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  phase_key text not null check (phase_key in ('planning','analysis','design','development','qa','bug_fixing','deployment','delivery')),
  name text not null,
  description text,
  status text not null default 'planned' check (status in ('planned','in_progress','blocked','completed')),
  sort_order integer not null default 0,
  owner_uid text,
  start_date date,
  due_date date,
  completed_at timestamptz,
  created_by_uid text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(project_id, phase_key),
  check (due_date is null or start_date is null or due_date >= start_date)
);

create table public.project_qa_cases (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  phase_id uuid references public.project_phases(id) on delete set null,
  title text not null,
  test_steps text,
  expected_result text,
  actual_result text,
  status text not null default 'not_run' check (status in ('not_run','passed','failed','blocked')),
  tested_by_uid text,
  tested_at timestamptz,
  created_by_uid text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.project_bugs (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  phase_id uuid references public.project_phases(id) on delete set null,
  qa_case_id uuid references public.project_qa_cases(id) on delete set null,
  title text not null,
  description text,
  severity text not null default 'medium' check (severity in ('low','medium','high','critical')),
  status text not null default 'open' check (status in ('open','in_progress','fixed','verified','closed')),
  assigned_to_uid text,
  reported_by_uid text not null,
  fixed_by_uid text,
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.project_deployments (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  phase_id uuid references public.project_phases(id) on delete set null,
  environment text not null check (environment in ('staging','production')),
  version_label text,
  status text not null default 'planned' check (status in ('planned','running','succeeded','failed','rolled_back')),
  deployment_url text,
  notes text,
  deployed_by_uid text,
  deployed_at timestamptz,
  created_by_uid text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index project_phases_project_order_idx on public.project_phases(project_id, sort_order);
create index project_qa_cases_project_status_idx on public.project_qa_cases(project_id, status);
create index project_bugs_project_status_idx on public.project_bugs(project_id, status, severity);
create index project_deployments_project_created_idx on public.project_deployments(project_id, created_at desc);

alter table public.project_phases enable row level security;
alter table public.project_qa_cases enable row level security;
alter table public.project_bugs enable row level security;
alter table public.project_deployments enable row level security;

grant select, insert, update, delete on public.project_phases to authenticated;
grant select, insert, update, delete on public.project_qa_cases to authenticated;
grant select, insert, update, delete on public.project_bugs to authenticated;
grant select, insert, update, delete on public.project_deployments to authenticated;

create policy project_phases_select on public.project_phases for select to authenticated
using (has_codex_permission('phases.view') and exists (select 1 from public.projects p where p.id = project_id));
create policy project_phases_manage on public.project_phases for all to authenticated
using (has_codex_permission('phases.manage') and exists (select 1 from public.projects p where p.id = project_id))
with check (has_codex_permission('phases.manage') and exists (select 1 from public.projects p where p.id = project_id));

create policy project_qa_cases_select on public.project_qa_cases for select to authenticated
using (has_codex_permission('qa.view') and exists (select 1 from public.projects p where p.id = project_id));
create policy project_qa_cases_manage on public.project_qa_cases for all to authenticated
using (has_codex_permission('qa.manage') and exists (select 1 from public.projects p where p.id = project_id))
with check (has_codex_permission('qa.manage') and exists (select 1 from public.projects p where p.id = project_id));

create policy project_bugs_select on public.project_bugs for select to authenticated
using (has_codex_permission('bugs.view') and exists (select 1 from public.projects p where p.id = project_id));
create policy project_bugs_create on public.project_bugs for insert to authenticated
with check ((has_codex_permission('bugs.create') or has_codex_permission('bugs.manage'))
  and reported_by_uid = current_firebase_uid()
  and exists (select 1 from public.projects p where p.id = project_id));
create policy project_bugs_manage on public.project_bugs for update to authenticated
using (has_codex_permission('bugs.manage') and exists (select 1 from public.projects p where p.id = project_id))
with check (has_codex_permission('bugs.manage') and exists (select 1 from public.projects p where p.id = project_id));
create policy project_bugs_delete on public.project_bugs for delete to authenticated
using (has_codex_permission('bugs.manage') and exists (select 1 from public.projects p where p.id = project_id));

create policy project_deployments_select on public.project_deployments for select to authenticated
using (has_codex_permission('deployments.view') and exists (select 1 from public.projects p where p.id = project_id));
create policy project_deployments_manage on public.project_deployments for all to authenticated
using (has_codex_permission('deployments.manage') and exists (select 1 from public.projects p where p.id = project_id));
