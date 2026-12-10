create or replace function public.store_codex_api_integration_secret(p_integration_id uuid,p_secret text,p_actor_uid text)
returns text language plpgsql security definer
set search_path=pg_catalog,public,vault,pg_temp
as $$
declare v_reference text; v_secret_id uuid; v_name text;
begin
 if p_secret is null or length(p_secret)<1 or length(p_secret)>4096 then raise exception 'Integration secret length is invalid'; end if;
 select secret_reference into v_reference from public.api_integrations where id=p_integration_id;
 if not found then raise exception 'Integration not found'; end if;
 v_name:='codex_api_integration_'||p_integration_id::text;
 if v_reference like 'vault:%' then
  begin v_secret_id:=split_part(v_reference,':',2)::uuid;
  exception when others then v_secret_id:=null; end;
 end if;
 if v_secret_id is null then
  v_secret_id:=vault.create_secret(new_secret:=p_secret,new_name:=v_name,new_description:='CODEX API integration credential. Owner UID: '||coalesce(p_actor_uid,'unknown'));
 else
  perform vault.update_secret(secret_id:=v_secret_id,new_secret:=p_secret,new_name:=v_name,new_description:='CODEX API integration credential. Owner UID: '||coalesce(p_actor_uid,'unknown'));
 end if;
 update public.api_integrations set secret_reference='vault:'||v_secret_id::text,updated_at=now() where id=p_integration_id;
 return 'vault:'||v_secret_id::text;
end; $$;

create or replace function public.get_codex_api_integration_secret(p_integration_id uuid)
returns text language plpgsql security definer
set search_path=pg_catalog,public,vault,pg_temp
as $$
declare v_reference text; v_secret_id uuid; v_secret text;
begin
 select secret_reference into v_reference from public.api_integrations where id=p_integration_id;
 if not found or v_reference is null or v_reference not like 'vault:%' then return null; end if;
 v_secret_id:=split_part(v_reference,':',2)::uuid;
 select decrypted_secret into v_secret from vault.decrypted_secrets where id=v_secret_id;
 return v_secret;
end; $$;

revoke all on function public.store_codex_api_integration_secret(uuid,text,text) from public,anon,authenticated;
revoke all on function public.get_codex_api_integration_secret(uuid) from public,anon,authenticated;
grant execute on function public.store_codex_api_integration_secret(uuid,text,text) to service_role;
grant execute on function public.get_codex_api_integration_secret(uuid) to service_role;
