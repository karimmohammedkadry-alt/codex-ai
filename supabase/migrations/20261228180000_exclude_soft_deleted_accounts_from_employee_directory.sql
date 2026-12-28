-- Keep soft-deleted accounts out of the employee directory used by
-- attendance, targets, and reporting screens. Inactive-but-not-deleted users
-- remain visible where the caller has the corresponding team/report permission.
create or replace function public.get_codex_employee_directory()
returns table (
  firebase_uid text,
  full_name text,
  role text,
  job_title text,
  department text,
  is_active boolean,
  created_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_can_view_all boolean;
begin
  if v_uid is null or not private.is_active_codex_account() then
    raise exception 'Active CODEX account required'
      using errcode = '42501';
  end if;

  v_can_view_all :=
    private.has_codex_permission('team.view')
    or private.has_codex_permission('users.manage')
    or private.has_codex_permission('attendance.manage')
    or private.has_codex_permission('attendance.view_all')
    or private.has_codex_permission('attendance.review')
    or private.has_codex_permission('reports.view')
    or private.has_codex_permission('reports.view_all');

  return query
  select u.firebase_uid, u.full_name, u.role, u.job_title,
         u.department, u.is_active, u.created_at
    from public.app_users as u
   where u.deleted_at is null
     and (v_can_view_all or u.firebase_uid = v_uid)
   order by u.full_name;
end;
$function$;

revoke all on function public.get_codex_employee_directory() from public, anon;
grant execute on function public.get_codex_employee_directory() to authenticated;
