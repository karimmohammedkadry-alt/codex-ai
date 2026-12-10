do $$
declare
  t text;
begin
  foreach t in array array[
    'project_phases',
    'project_qa_cases',
    'project_bugs',
    'project_deployments',
    'project_members',
    'employee_attendance',
    'task_attachments'
  ]
  loop
    execute format('drop trigger if exists codex_audit_%I on public.%I',t,t);
    execute format(
      'create trigger codex_audit_%I after insert or update or delete on public.%I for each row execute function public.capture_codex_audit_log()',
      t,t
    );
  end loop;
end;
$$;
