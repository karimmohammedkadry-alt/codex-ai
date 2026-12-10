create or replace function public.create_project_from_contract(p_contract_id uuid)
returns uuid language plpgsql security invoker set search_path=public as $$
declare c public.client_contracts%rowtype; v_uid text; v_project_id uuid;
begin
 v_uid:=public.current_firebase_uid();
 if v_uid is null or not public.is_active_codex_user() or not public.has_codex_permission('contracts.manage') or not public.has_codex_permission('projects.manage') then
  raise exception 'Insufficient permissions to convert contract to project';
 end if;
 select * into c from public.client_contracts where id=p_contract_id for update;
 if not found then raise exception 'Contract not found'; end if;
 if c.status<>'active' then raise exception 'Only active contracts can be converted to projects'; end if;
 if c.project_id is not null then raise exception 'This contract is already linked to a project'; end if;
 insert into public.projects(name,description,status,priority,start_date,owner_uid,created_by_uid)
 values(c.title,coalesce(c.description,'Project created from contract '||coalesce(c.contract_number,c.id::text)),'planned','medium',current_date,v_uid,v_uid)
 returning id into v_project_id;
 update public.client_contracts set project_id=v_project_id,updated_at=now() where id=p_contract_id;
 return v_project_id;
end; $$;
grant execute on function public.create_project_from_contract(uuid) to authenticated;
