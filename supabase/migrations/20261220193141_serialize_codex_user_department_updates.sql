-- Serialize department changes with role changes for the same employee.
-- The row lock and predicates are part of one statement: if a concurrent
-- transaction promotes/demotes or deactivates the target first, this statement
-- rechecks the row after waiting and refuses to update a no-longer-eligible
-- account. This migration is intentionally committed to the development
-- branch only; it is not applied to Production.

begin;

create or replace function public.set_codex_user_department(
  p_target_uid text,
  p_department text
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_old_department text;
  v_actor_uid text := private.current_firebase_uid();
begin
  if v_actor_uid is null
     or private.current_codex_role_key() is distinct from 'owner' then
    raise exception 'Only an active Owner can change employee departments'
      using errcode = '42501';
  end if;

  if p_target_uid is null or p_target_uid = v_actor_uid then
    raise exception 'Invalid department target' using errcode = '22023';
  end if;

  if p_department is null or p_department not in ('sales','marketing','social') then
    raise exception 'Department must be sales, marketing, or social'
      using errcode = '22023';
  end if;

  -- Lock and validate atomically against set_codex_user_role and
  -- set_codex_user_active, which update this same app_users row.
  select department
    into v_old_department
    from public.app_users
   where firebase_uid = p_target_uid
     and role = 'member'
     and is_active = true
   for update;

  if not found then
    raise exception 'Target must be an active Member account'
      using errcode = '22023';
  end if;

  update public.app_users
     set department = p_department,
         updated_at = pg_catalog.now()
   where firebase_uid = p_target_uid;

  insert into public.audit_logs(
    actor_uid, action, entity_type, entity_id, before_data, after_data
  )
  values (
    v_actor_uid,
    'user.department.changed',
    'app_user',
    p_target_uid,
    jsonb_build_object('department', v_old_department),
    jsonb_build_object('department', p_department)
  );
end;
$function$;

commit;
