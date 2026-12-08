create or replace function public.seed_project_lifecycle_phases()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  insert into public.project_phases
    (project_id, phase_key, name, status, sort_order, owner_uid, created_by_uid)
  values
    (new.id, 'planning', 'التخطيط', 'planned', 10, new.owner_uid, new.created_by_uid),
    (new.id, 'analysis', 'التحليل', 'planned', 20, new.owner_uid, new.created_by_uid),
    (new.id, 'design', 'التصميم', 'planned', 30, new.owner_uid, new.created_by_uid),
    (new.id, 'development', 'التطوير', 'planned', 40, new.owner_uid, new.created_by_uid),
    (new.id, 'qa', 'اختبار الجودة', 'planned', 50, new.owner_uid, new.created_by_uid),
    (new.id, 'bug_fixing', 'إصلاح العيوب', 'planned', 60, new.owner_uid, new.created_by_uid),
    (new.id, 'deployment', 'النشر', 'planned', 70, new.owner_uid, new.created_by_uid),
    (new.id, 'delivery', 'التسليم', 'planned', 80, new.owner_uid, new.created_by_uid)
  on conflict (project_id, phase_key) do nothing;
  return new;
end;
$$;

drop trigger if exists projects_seed_lifecycle_phases on public.projects;
create trigger projects_seed_lifecycle_phases
after insert on public.projects
for each row execute function public.seed_project_lifecycle_phases();

insert into public.project_phases
  (project_id, phase_key, name, status, sort_order, owner_uid, created_by_uid)
select p.id, v.phase_key, v.name, 'planned', v.sort_order, p.owner_uid, p.created_by_uid
from public.projects p
cross join (values
  ('planning','التخطيط',10),
  ('analysis','التحليل',20),
  ('design','التصميم',30),
  ('development','التطوير',40),
  ('qa','اختبار الجودة',50),
  ('bug_fixing','إصلاح العيوب',60),
  ('deployment','النشر',70),
  ('delivery','التسليم',80)
) as v(phase_key,name,sort_order)
on conflict (project_id, phase_key) do nothing;
