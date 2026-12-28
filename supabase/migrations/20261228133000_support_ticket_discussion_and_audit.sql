-- Support ticket discussion, immutable event history, and reliable updated_at.
create table if not exists public.support_ticket_comments (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.support_tickets(id) on delete restrict,
  author_uid text not null references public.app_users(firebase_uid),
  body text not null check (char_length(btrim(body)) between 1 and 4000),
  created_at timestamptz not null default now()
);

create index if not exists support_ticket_comments_ticket_created_idx
  on public.support_ticket_comments(ticket_id, created_at desc);

alter table public.support_ticket_comments enable row level security;
revoke all on public.support_ticket_comments from public, anon, authenticated;
grant select, insert on public.support_ticket_comments to authenticated;

drop policy if exists support_ticket_comments_read on public.support_ticket_comments;
create policy support_ticket_comments_read
  on public.support_ticket_comments for select to authenticated
  using (
    exists (
      select 1 from public.support_tickets t
       where t.id = support_ticket_comments.ticket_id
    )
  );

drop policy if exists support_ticket_comments_insert on public.support_ticket_comments;
create policy support_ticket_comments_insert
  on public.support_ticket_comments for insert to authenticated
  with check (
    author_uid = private.current_firebase_uid()
    and exists (
      select 1 from public.support_tickets t
       where t.id = support_ticket_comments.ticket_id
    )
  );

create table if not exists public.support_ticket_events (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.support_tickets(id) on delete restrict,
  actor_uid text references public.app_users(firebase_uid),
  event_type text not null,
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists support_ticket_events_ticket_created_idx
  on public.support_ticket_events(ticket_id, created_at desc);

alter table public.support_ticket_events enable row level security;
revoke all on public.support_ticket_events from public, anon, authenticated;
grant select on public.support_ticket_events to authenticated;

drop policy if exists support_ticket_events_read on public.support_ticket_events;
create policy support_ticket_events_read
  on public.support_ticket_events for select to authenticated
  using (
    exists (
      select 1 from public.support_tickets t
       where t.id = support_ticket_events.ticket_id
    )
  );

create or replace function private.touch_support_ticket_updated_at()
returns trigger
language plpgsql
set search_path to ''
as $function$
begin
  new.updated_at := now();
  return new;
end;
$function$;

revoke all on function private.touch_support_ticket_updated_at()
  from public, anon, authenticated;

drop trigger if exists support_tickets_touch_updated_at on public.support_tickets;
create trigger support_tickets_touch_updated_at
before update on public.support_tickets
for each row execute function private.touch_support_ticket_updated_at();

create or replace function private.capture_support_ticket_event()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_changes jsonb := '{}'::jsonb;
begin
  if tg_op = 'INSERT' then
    insert into public.support_ticket_events(ticket_id, actor_uid, event_type, payload)
    values (
      new.id,
      v_actor_uid,
      'ticket_created',
      jsonb_build_object(
        'ticket_number', new.ticket_number,
        'title', new.title,
        'status', new.status,
        'priority', new.priority
      )
    );
    return new;
  end if;

  if old.status is distinct from new.status then
    v_changes := v_changes || jsonb_build_object(
      'status', jsonb_build_object('from', old.status, 'to', new.status)
    );
  end if;
  if old.priority is distinct from new.priority then
    v_changes := v_changes || jsonb_build_object(
      'priority', jsonb_build_object('from', old.priority, 'to', new.priority)
    );
  end if;
  if old.title is distinct from new.title then
    v_changes := v_changes || jsonb_build_object(
      'title', jsonb_build_object('from', old.title, 'to', new.title)
    );
  end if;
  if old.category is distinct from new.category then
    v_changes := v_changes || jsonb_build_object(
      'category', jsonb_build_object('from', old.category, 'to', new.category)
    );
  end if;
  if old.description is distinct from new.description then
    v_changes := v_changes || jsonb_build_object('description_changed', true);
  end if;
  if old.assigned_to_uid is distinct from new.assigned_to_uid then
    v_changes := v_changes || jsonb_build_object(
      'assigned_to_uid', jsonb_build_object('from', old.assigned_to_uid, 'to', new.assigned_to_uid)
    );
  end if;
  if old.client_id is distinct from new.client_id then
    v_changes := v_changes || jsonb_build_object(
      'client_id', jsonb_build_object('from', old.client_id, 'to', new.client_id)
    );
  end if;
  if old.project_id is distinct from new.project_id then
    v_changes := v_changes || jsonb_build_object(
      'project_id', jsonb_build_object('from', old.project_id, 'to', new.project_id)
    );
  end if;
  if old.resolution_note is distinct from new.resolution_note then
    v_changes := v_changes || jsonb_build_object('resolution_note_changed', true);
  end if;

  if v_changes <> '{}'::jsonb then
    insert into public.support_ticket_events(ticket_id, actor_uid, event_type, payload)
    values (new.id, v_actor_uid, 'ticket_updated', v_changes);
  end if;
  return new;
end;
$function$;

revoke all on function private.capture_support_ticket_event()
  from public, anon, authenticated;

drop trigger if exists support_tickets_capture_event on public.support_tickets;
create trigger support_tickets_capture_event
after insert or update on public.support_tickets
for each row execute function private.capture_support_ticket_event();

create or replace function private.capture_support_ticket_comment_event()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  insert into public.support_ticket_events(ticket_id, actor_uid, event_type, payload)
  values (
    new.ticket_id,
    new.author_uid,
    'comment_added',
    jsonb_build_object('comment_id', new.id)
  );
  return new;
end;
$function$;

revoke all on function private.capture_support_ticket_comment_event()
  from public, anon, authenticated;

drop trigger if exists support_ticket_comments_capture_event on public.support_ticket_comments;
create trigger support_ticket_comments_capture_event
after insert on public.support_ticket_comments
for each row execute function private.capture_support_ticket_comment_event();

-- Assigned staff may progress their own tickets, but must not rewrite ticket
-- ownership, client/project links, priority, or the original request.
create or replace function private.guard_support_ticket_assignee_update()
returns trigger
language plpgsql
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
begin
  if private.has_codex_permission('tickets.manage'::text) then
    -- Managers may change any ticket state, but resolution timestamps remain
    -- database-owned and cannot be forged or omitted by a direct API update.
    if old.status is distinct from new.status then
      if new.status in ('resolved', 'closed') then
        new.resolved_at := pg_catalog.clock_timestamp();
      else
        new.resolved_at := null;
      end if;
    elsif new.resolved_at is distinct from old.resolved_at then
      raise exception 'Resolution timestamps are managed by the database'
        using errcode = '42501';
    end if;
    return new;
  end if;

  if v_actor_uid is null
     or not private.is_active_codex_account()
     or old.assigned_to_uid is distinct from v_actor_uid then
    raise exception 'Assigned ticket access is required'
      using errcode = '42501';
  end if;

  if old.ticket_number is distinct from new.ticket_number
     or old.client_id is distinct from new.client_id
     or old.project_id is distinct from new.project_id
     or old.title is distinct from new.title
     or old.description is distinct from new.description
     or old.category is distinct from new.category
     or old.priority is distinct from new.priority
     or old.assigned_to_uid is distinct from new.assigned_to_uid
     or old.created_by_uid is distinct from new.created_by_uid
     or old.created_at is distinct from new.created_at then
    raise exception 'Assigned staff cannot change ticket ownership or core details'
      using errcode = '42501';
  end if;

  if old.status in ('resolved', 'closed')
     and new.status is distinct from old.status then
    raise exception 'Resolved or closed tickets must be reopened by a ticket manager'
      using errcode = '42501';
  end if;

  if new.status is distinct from old.status
     and new.status not in ('in_progress', 'waiting_client', 'resolved') then
    raise exception 'Assigned staff may only progress a ticket or resolve it'
      using errcode = '42501';
  end if;

  if new.resolution_note is distinct from old.resolution_note
     and new.status <> 'resolved' then
    raise exception 'A resolution note can only be saved when resolving a ticket'
      using errcode = '22023';
  end if;

  -- The resolving transition owns its timestamp. Do not require the client
  -- to send a synthetic resolved_at value: ordinary status-only updates must
  -- still receive a server-generated resolution time.
  if old.status is distinct from new.status and new.status = 'resolved' then
    new.resolved_at := pg_catalog.clock_timestamp();
  elsif new.resolved_at is distinct from old.resolved_at then
    raise exception 'Only the resolving transition may set the resolution timestamp'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

revoke all on function private.guard_support_ticket_assignee_update()
  from public, anon, authenticated;

drop trigger if exists support_tickets_guard_assignee_update on public.support_tickets;
create trigger support_tickets_guard_assignee_update
before update on public.support_tickets
for each row execute function private.guard_support_ticket_assignee_update();
