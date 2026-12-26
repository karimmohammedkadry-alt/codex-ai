begin;

-- Shared and personal memory are visible only inside the Agent's department.
-- AI managers retain cross-department visibility for administration.
drop policy if exists codex_ai_memory_read on public.codex_ai_agent_memory;
create policy codex_ai_memory_read
on public.codex_ai_agent_memory
for select
to authenticated
using (
  private.is_active_codex_account()
  and (
    private.has_codex_permission('ai.manage')
    or (
      private.has_codex_permission('ai.view')
      and (
        owner_uid = private.current_firebase_uid()
        or owner_uid is null
      )
      and exists (
        select 1
        from public.codex_ai_agents a
        join public.app_users u
          on u.firebase_uid = private.current_firebase_uid()
        where a.id = codex_ai_agent_memory.agent_id
          and u.is_active = true
          and (
            lower(coalesce(u.role, '')) in ('owner', 'admin')
            or coalesce(nullif(lower(trim(a.department_key)), ''), '') = ''
            or (
              lower(coalesce(a.department_key, '')) <> 'management'
              and (
                case when lower(coalesce(a.department_key, '')) = 'media'
                  then 'social' else lower(coalesce(a.department_key, '')) end
              ) = (
                case when lower(coalesce(u.department, '')) = 'media'
                  then 'social' else lower(coalesce(u.department, '')) end
              )
            )
          )
      )
    )
  )
);

-- A source run must belong to the same Agent and memory owner.
-- Shared memories intentionally have no employee-specific source run.
create or replace function private.validate_codex_ai_agent_memory_scope()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_run_agent_id uuid;
  v_run_owner_uid text;
begin
  if new.owner_uid is null and new.source_run_id is not null then
    raise exception 'Shared Agent memory cannot reference an employee run';
  end if;

  if new.source_run_id is not null then
    select r.agent_id, r.requested_by_uid
      into v_run_agent_id, v_run_owner_uid
      from public.codex_ai_agent_runs r
     where r.id = new.source_run_id;

    if not found
       or v_run_agent_id <> new.agent_id
       or v_run_owner_uid <> new.owner_uid then
      raise exception 'Agent memory source run must match its Agent and owner';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists codex_ai_agent_memory_validate_scope
  on public.codex_ai_agent_memory;
create trigger codex_ai_agent_memory_validate_scope
before insert or update of agent_id, owner_uid, source_run_id
on public.codex_ai_agent_memory
for each row
execute function private.validate_codex_ai_agent_memory_scope();

commit;
