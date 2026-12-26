-- Attribute operational expenses to a project without changing existing company-wide records.
alter table public.operational_expenses
  add column if not exists project_id uuid;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.operational_expenses'::regclass
      and conname = 'operational_expenses_project_id_fkey'
  ) then
    alter table public.operational_expenses
      add constraint operational_expenses_project_id_fkey
      foreign key (project_id)
      references public.projects(id)
      on delete restrict;
  end if;
end
$$;

create index if not exists idx_operational_expenses_project_expense_date
  on public.operational_expenses (project_id, expense_date desc)
  where project_id is not null;

comment on column public.operational_expenses.project_id is
  'Optional project attribution for operational expenses; NULL means company-wide expense.';
