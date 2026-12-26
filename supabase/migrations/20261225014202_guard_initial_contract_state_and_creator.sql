-- Require every new contract to begin as a draft and bind its creator to the
-- authenticated CODEX user. The existing status-transition trigger continues
-- to govern every subsequent status change.
create or replace function private.guard_codex_contract_status_transition()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if tg_op = 'INSERT' then
    if new.status <> 'draft' then
      raise exception 'New contracts must start in draft status'
        using errcode = '23514';
    end if;

    if new.created_by_uid is distinct from private.current_firebase_uid()
       or not private.is_active_codex_account()
       or not private.has_codex_permission('contracts.manage') then
      raise exception 'Contract creator must be the active authorized user'
        using errcode = '42501';
    end if;

    return new;
  end if;

  if new.status is not distinct from old.status then
    return new;
  end if;

  if not (
    (old.status = 'draft' and new.status in ('pending_review', 'terminated'))
    or (old.status = 'pending_review' and new.status in ('draft', 'active', 'terminated'))
    or (old.status = 'active' and new.status in ('expired', 'terminated'))
  ) then
    raise exception 'Invalid contract status transition: % -> %', old.status, new.status
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

drop trigger if exists codex_contract_initial_state_guard on public.client_contracts;
create trigger codex_contract_initial_state_guard
before insert on public.client_contracts
for each row execute function private.guard_codex_contract_status_transition();
