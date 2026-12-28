-- Employee report exports contain multiple independently permissioned data sets.
-- Audit the exact sheets requested instead of requiring reports.view for all exports.
create or replace function public.log_client_export(
  p_export_type text,
  p_row_count integer,
  p_filters jsonb default '{}'::jsonb
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_uid text;
  v_id uuid;
  v_filters jsonb := coalesce(p_filters, '{}'::jsonb);
begin
  v_uid := private.current_firebase_uid();
  if v_uid is null or not private.is_active_codex_account() then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if p_export_type not in (
    'assigned_clients', 'all_clients', 'client_import_errors',
    'report', 'employee_report'
  ) then
    raise exception 'Invalid export type';
  end if;

  if p_row_count is null or p_row_count < 0 then
    raise exception 'Invalid row count';
  end if;

  if p_export_type = 'all_clients'
     and (not private.has_codex_permission('clients.export_all')
       or not private.has_codex_permission('clients.view_all')) then
    raise exception 'Not authorized to export all clients' using errcode = '42501';
  end if;

  if p_export_type = 'assigned_clients'
     and not private.has_codex_permission('clients.export_all') then
    raise exception 'Not authorized to export clients' using errcode = '42501';
  end if;

  if p_export_type = 'client_import_errors'
     and not private.has_codex_permission('clients.import') then
    raise exception 'Not authorized to export client import errors' using errcode = '42501';
  end if;

  if p_export_type = 'report'
     and not private.has_codex_permission('reports.view') then
    raise exception 'Not authorized to export reports' using errcode = '42501';
  end if;

  if p_export_type = 'employee_report' then
    if pg_catalog.jsonb_typeof(v_filters) is distinct from 'object'
       or not (
         coalesce(v_filters->>'employees', 'false') = 'true'
         or coalesce(v_filters->>'attendance', 'false') = 'true'
         or coalesce(v_filters->>'targets', 'false') = 'true'
       ) then
      raise exception 'Invalid employee report export scope' using errcode = '22023';
    end if;

    if v_filters->>'employees' = 'true'
       and not private.has_codex_permission('team.view') then
      raise exception 'Not authorized to export employee directory data' using errcode = '42501';
    end if;

    if v_filters->>'attendance' = 'true'
       and not private.has_codex_permission('attendance.view_all') then
      raise exception 'Not authorized to export team attendance data' using errcode = '42501';
    end if;

    if v_filters->>'targets' = 'true'
       and not private.has_codex_permission('reports.view') then
      raise exception 'Not authorized to export employee target reports' using errcode = '42501';
    end if;
  end if;

  insert into public.data_export_logs(exported_by_uid, export_type, row_count, filters)
  values (v_uid, p_export_type, p_row_count, v_filters)
  returning id into v_id;

  return v_id;
end;
$function$;

revoke all on function public.log_client_export(text, integer, jsonb)
  from public, anon;
grant execute on function public.log_client_export(text, integer, jsonb)
  to authenticated;
