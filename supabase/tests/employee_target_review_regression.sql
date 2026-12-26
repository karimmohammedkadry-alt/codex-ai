-- Catalog-level regression checks for employee target progress review separation of duties.
-- Run only after the migration is applied to an approved disposable database.

do $$
declare
  v_definition text;
begin
  v_definition := lower(pg_get_functiondef(
    'public.guard_employee_target_update()'::regprocedure
  ));

  if position('submitted_by_uid is not distinct from v_actor_uid' in v_definition) = 0
     or position('reviewed_by_uid is distinct from v_actor_uid' in v_definition) = 0
     or position('is_active_codex_user' in v_definition) = 0 then
    raise exception 'employee target review must enforce active reviewer identity and block self-review';
  end if;

  if not exists (
    select 1
      from pg_trigger
     where tgrelid = 'public.employee_target_updates'::regclass
       and tgname = 'employee_target_updates_guard_review'
       and not tgisinternal
  ) then
    raise exception 'employee target review guard trigger is missing';
  end if;
end;
$$;
