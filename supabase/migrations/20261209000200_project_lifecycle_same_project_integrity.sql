-- Enforce same-project references for project lifecycle records.
-- This migration is intentionally idempotent because the constraints were
-- applied directly to the live database during Phase 45 verification.

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'project_phases_id_project_id_key'
      and conrelid = 'public.project_phases'::regclass
  ) then
    alter table public.project_phases
      add constraint project_phases_id_project_id_key unique (id, project_id);
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname = 'project_qa_cases_id_project_id_key'
      and conrelid = 'public.project_qa_cases'::regclass
  ) then
    alter table public.project_qa_cases
      add constraint project_qa_cases_id_project_id_key unique (id, project_id);
  end if;
end $$;

alter table public.project_qa_cases
  drop constraint if exists project_qa_cases_phase_id_fkey;
do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'project_qa_cases_phase_project_fkey'
      and conrelid = 'public.project_qa_cases'::regclass
  ) then
    alter table public.project_qa_cases
      add constraint project_qa_cases_phase_project_fkey
      foreign key (phase_id, project_id)
      references public.project_phases(id, project_id)
      on delete set null (phase_id);
  end if;
end $$;

alter table public.project_bugs
  drop constraint if exists project_bugs_phase_id_fkey,
  drop constraint if exists project_bugs_qa_case_id_fkey;
do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'project_bugs_phase_project_fkey'
      and conrelid = 'public.project_bugs'::regclass
  ) then
    alter table public.project_bugs
      add constraint project_bugs_phase_project_fkey
      foreign key (phase_id, project_id)
      references public.project_phases(id, project_id)
      on delete set null (phase_id);
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname = 'project_bugs_qa_project_fkey'
      and conrelid = 'public.project_bugs'::regclass
  ) then
    alter table public.project_bugs
      add constraint project_bugs_qa_project_fkey
      foreign key (qa_case_id, project_id)
      references public.project_qa_cases(id, project_id)
      on delete set null (qa_case_id);
  end if;
end $$;

alter table public.project_deployments
  drop constraint if exists project_deployments_phase_id_fkey;
do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'project_deployments_phase_project_fkey'
      and conrelid = 'public.project_deployments'::regclass
  ) then
    alter table public.project_deployments
      add constraint project_deployments_phase_project_fkey
      foreign key (phase_id, project_id)
      references public.project_phases(id, project_id)
      on delete set null (phase_id);
  end if;
end $$;
