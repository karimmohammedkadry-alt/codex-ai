-- Track whether task due notices are currently applicable independently
-- from whether the recipient has read them.
alter table public.notifications
  add column if not exists is_active boolean not null default true;

create or replace function public.sync_task_due_notifications(
  p_active_notices jsonb default '[]'::jsonb
)
returns void
language plpgsql
security invoker
set search_path to ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
begin
  if v_uid is null or not private.is_active_codex_account() then
    raise exception 'An active authenticated CODEX account is required'
      using errcode = '42501';
  end if;

  if p_active_notices is null or jsonb_typeof(p_active_notices) <> 'array' then
    raise exception 'Active task notices must be a JSON array'
      using errcode = '22023';
  end if;

  if exists (
    select 1
      from jsonb_to_recordset(p_active_notices) as n(
        category text,
        title text,
        body text,
        related_entity_type text,
        related_entity_id uuid
      )
     where n.category is null
        or n.category not in ('task_due_soon', 'task_overdue')
        or n.related_entity_type is distinct from 'task'
        or n.related_entity_id is null
  ) then
    raise exception 'Invalid task due notice payload'
      using errcode = '22023';
  end if;

  if exists (
    select 1
      from jsonb_to_recordset(p_active_notices) as n(
        category text,
        related_entity_id uuid
      )
     group by n.category, n.related_entity_id
    having count(*) > 1
  ) then
    raise exception 'Duplicate task due notice payload entries'
      using errcode = '22023';
  end if;

  -- Retire only due notices that are no longer present in the active snapshot.
  -- Reading a notice does not retire it.
  update public.notifications as current_notice
     set is_active = false
   where current_notice.recipient_uid = v_uid
     and current_notice.category in ('task_due_soon', 'task_overdue')
     and current_notice.related_entity_type = 'task'
     and current_notice.is_active
     and not exists (
       select 1
         from jsonb_to_recordset(p_active_notices) as active_notice(
           category text,
           related_entity_id uuid
         )
        where active_notice.category = current_notice.category
          and active_notice.related_entity_id = current_notice.related_entity_id
     );

  insert into public.notifications as existing_notice (
    recipient_uid,
    title,
    body,
    category,
    related_entity_type,
    related_entity_id,
    is_active
  )
  select
    v_uid,
    coalesce(nullif(n.title, ''), 'تنبيه مهمة'),
    coalesce(n.body, ''),
    n.category,
    n.related_entity_type,
    n.related_entity_id,
    true
  from jsonb_to_recordset(p_active_notices) as n(
    category text,
    title text,
    body text,
    related_entity_type text,
    related_entity_id uuid
  )
  on conflict (recipient_uid, category, related_entity_id)
  do update set
    title = excluded.title,
    body = excluded.body,
    related_entity_type = excluded.related_entity_type,
    read_at = case
      when existing_notice.is_active is false then null
      else existing_notice.read_at
    end,
    created_at = case
      when existing_notice.is_active is false then now()
      else existing_notice.created_at
    end,
    is_active = true;
end;
$function$;

revoke all on function public.sync_task_due_notifications(jsonb)
  from public, anon, authenticated;
grant execute on function public.sync_task_due_notifications(jsonb)
  to authenticated;
