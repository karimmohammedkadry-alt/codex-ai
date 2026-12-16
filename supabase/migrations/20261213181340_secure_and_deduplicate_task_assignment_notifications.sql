CREATE OR REPLACE FUNCTION public.notify_task_assignee()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
begin
  -- Retire an unread assignment notice for the previous assignee.
  if tg_op = 'UPDATE'
     and old.assigned_to_uid is distinct from new.assigned_to_uid
     and old.assigned_to_uid is not null then
    update public.notifications
       set read_at = coalesce(read_at, now())
     where recipient_uid = old.assigned_to_uid
       and category = 'task'
       and related_entity_type = 'task'
       and related_entity_id = new.id;
  end if;

  -- A task notification is written for another user by the database trigger,
  -- so SECURITY DEFINER is required to pass notifications_self RLS safely.
  -- Upsert also makes reassignment back to a previous employee idempotent.
  if new.assigned_to_uid is not null
     and (tg_op = 'INSERT' or old.assigned_to_uid is distinct from new.assigned_to_uid) then
    insert into public.notifications(
      recipient_uid, title, body, category, related_entity_type, related_entity_id, read_at, created_at
    )
    values(
      new.assigned_to_uid,
      'مهمة جديدة مخصصة لك',
      new.title,
      'task',
      'task',
      new.id,
      null,
      now()
    )
    on conflict (recipient_uid, category, related_entity_id)
    do update set
      title = excluded.title,
      body = excluded.body,
      related_entity_type = excluded.related_entity_type,
      read_at = null,
      created_at = now();
  end if;

  return new;
end;
$function$;
