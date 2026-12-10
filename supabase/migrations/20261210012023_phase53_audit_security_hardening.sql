create or replace function public.can_manage_codex_users()
returns boolean language sql stable security invoker
set search_path=pg_catalog,public,pg_temp
as $$ select public.current_codex_role()='admin' $$;

create or replace function public.get_chat_contacts()
returns table(firebase_uid text,full_name text,username text,role text,job_title text,department text)
language sql stable security definer
set search_path=pg_catalog,public,pg_temp
as $$
 select u.firebase_uid,u.full_name,u.username,u.role,u.job_title,u.department
 from public.app_users u
 where u.is_active=true
 and public.is_active_codex_user()
 and public.has_codex_permission('chat.view')
 order by u.full_name asc;
$$;

create or replace function public.capture_codex_audit_log()
returns trigger language plpgsql security definer
set search_path=pg_catalog,public,pg_temp
as $function$
declare v_before jsonb; v_after jsonb; v_id text;
begin
 if tg_op='INSERT' then v_after:=to_jsonb(new);v_id:=v_after->>'id';
 elsif tg_op='UPDATE' then v_before:=to_jsonb(old);v_after:=to_jsonb(new);v_id:=coalesce(v_after->>'id',v_before->>'id');
 else v_before:=to_jsonb(old);v_id:=v_before->>'id'; end if;
 insert into public.audit_logs(actor_uid,action,entity_type,entity_id,before_data,after_data)
 values(public.current_firebase_uid(),lower(tg_op),tg_table_name,v_id,v_before,v_after);
 if tg_op='DELETE' then return old; end if; return new;
end; $function$;

create schema if not exists codex_private;
revoke all on schema codex_private from public,anon,authenticated;
create or replace function codex_private.prevent_audit_log_mutation()
returns trigger language plpgsql security invoker
set search_path=pg_catalog,public,pg_temp
as $$
begin
 if current_user<>'postgres' then raise exception 'audit_logs is append-only; updates and deletes are blocked'; end if;
 if tg_op='DELETE' then return old; end if; return new;
end; $$;
revoke all on function codex_private.prevent_audit_log_mutation() from public,anon,authenticated;
drop trigger if exists audit_logs_append_only on public.audit_logs;
create trigger audit_logs_append_only before update or delete on public.audit_logs
for each row execute function codex_private.prevent_audit_log_mutation();
create index if not exists audit_logs_created_at_idx on public.audit_logs(created_at desc);

do $$
begin
 if to_regclass('public.contract_signatures') is not null and not exists(
  select 1 from pg_trigger where tgrelid='public.contract_signatures'::regclass and tgname='codex_audit_contract_signatures' and not tgisinternal
 ) then
  execute 'create trigger codex_audit_contract_signatures after insert or update or delete on public.contract_signatures for each row execute function public.capture_codex_audit_log()';
 end if;
end; $$;
