-- Sales members may move only their own opportunities through the secure RPC.
-- Ownership assignment remains manager-only; the UI's own-sales stage action
-- must not be rejected by a manager-only database function.

begin;

create or replace function public.update_codex_sales_opportunity(
  p_opportunity_id uuid,
  p_owner_uid text default null,
  p_stage text default null
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_opportunity public.sales_opportunities%rowtype;
  v_can_manage boolean;
begin
  v_can_manage := private.has_codex_permission('sales.manage');

  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not (
       v_can_manage
       or private.has_codex_permission('sales.create_own')
     ) then
    raise exception 'Insufficient permissions to manage sales opportunities'
      using errcode = '42501';
  end if;

  if p_opportunity_id is null
     or (p_owner_uid is null and p_stage is null) then
    raise exception 'An opportunity and at least one change are required'
      using errcode = '22023';
  end if;

  if p_stage is not null
     and p_stage not in ('lead', 'qualified', 'proposal', 'negotiation', 'won', 'lost') then
    raise exception 'Invalid sales opportunity stage'
      using errcode = '22023';
  end if;

  select * into v_opportunity
    from public.sales_opportunities
   where id = p_opportunity_id
   for update;

  if not found then
    raise exception 'Sales opportunity not found'
      using errcode = 'P0002';
  end if;

  if not v_can_manage then
    if p_owner_uid is not null then
      raise exception 'Only sales managers may reassign opportunity ownership'
        using errcode = '42501';
    end if;

    if v_opportunity.owner_uid is distinct from v_actor_uid then
      raise exception 'Sales members may only update opportunities assigned to themselves'
        using errcode = '42501';
    end if;
  end if;

  update public.sales_opportunities
     set owner_uid = case when v_can_manage then coalesce(p_owner_uid, owner_uid) else owner_uid end,
         stage = coalesce(p_stage, stage),
         probability = case p_stage
           when 'lead' then 10
           when 'qualified' then 30
           when 'proposal' then 55
           when 'negotiation' then 75
           when 'won' then 100
           when 'lost' then 0
           else probability
         end,
         updated_at = pg_catalog.now()
   where id = p_opportunity_id;
end;
$function$;

revoke all on function public.update_codex_sales_opportunity(uuid,text,text)
  from public, anon;
grant execute on function public.update_codex_sales_opportunity(uuid,text,text)
  to authenticated;

do $verification$
declare v_definition text;
begin
  select pg_catalog.pg_get_functiondef(
    'public.update_codex_sales_opportunity(uuid,text,text)'::regprocedure
  ) into v_definition;

  if position('sales.create_own' in v_definition) = 0
     or position('Only sales managers may reassign opportunity ownership' in v_definition) = 0
     or position('owner_uid is distinct from v_actor_uid' in v_definition) = 0 then
    raise exception 'Own-sales opportunity scope or manager-only reassignment guard is missing';
  end if;

  if has_function_privilege('anon',
       'public.update_codex_sales_opportunity(uuid,text,text)', 'EXECUTE')
     or not has_function_privilege('authenticated',
       'public.update_codex_sales_opportunity(uuid,text,text)', 'EXECUTE') then
    raise exception 'Sales opportunity RPC grants are invalid';
  end if;
end;
$verification$;

commit;
