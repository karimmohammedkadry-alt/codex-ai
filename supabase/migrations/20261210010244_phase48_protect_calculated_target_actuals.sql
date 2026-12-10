create or replace function public.sync_employee_target_actual_value()
returns trigger language plpgsql set search_path=public as $$
declare v_target_id uuid;
begin
 if tg_op='DELETE' then v_target_id:=old.target_id; else v_target_id:=new.target_id; end if;
 perform set_config('codex.target_progress_sync','on',true);
 update public.employee_targets t
 set actual_value=coalesce((select sum(u.progress_value) from public.employee_target_updates u where u.target_id=v_target_id and u.status='approved'),0),
     updated_at=now()
 where t.id=v_target_id;
 perform set_config('codex.target_progress_sync','off',true);
 if tg_op='DELETE' then return old; end if;
 return new;
end; $$;

create or replace function public.guard_employee_target_actual_value()
returns trigger language plpgsql set search_path=public as $$
begin
 if new.actual_value is distinct from old.actual_value
 and coalesce(current_setting('codex.target_progress_sync',true),'off') <> 'on' then
  raise exception 'Actual progress is calculated only from approved employee submissions';
 end if;
 return new;
end; $$;

drop trigger if exists employee_targets_actual_value_guard on public.employee_targets;
create trigger employee_targets_actual_value_guard before update on public.employee_targets
for each row execute function public.guard_employee_target_actual_value();
