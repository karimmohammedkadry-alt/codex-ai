-- Align the quotation initial-state trigger with the sales.create_own
-- permission already accepted by create_codex_sales_quotation and table RLS.
-- Sales members may create a draft quote only for themselves; when linked to
-- an opportunity, that opportunity must belong to the same client and actor.

create or replace function private.guard_codex_sales_quotation_initial_state()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
begin
  if new.status <> 'draft' then
    raise exception 'New sales quotations must start in draft status'
      using errcode = '23514';
  end if;

  if v_actor_uid is null
     or new.created_by_uid is distinct from v_actor_uid
     or not private.is_active_codex_account()
     or not (
       private.has_codex_permission('sales.manage')
       or (
         private.has_codex_permission('sales.create_own')
         and (
           new.opportunity_id is null
           or exists (
             select 1
               from public.sales_opportunities o
              where o.id = new.opportunity_id
                and o.client_id = new.client_id
                and o.owner_uid = v_actor_uid
           )
         )
       )
     ) then
    raise exception 'Quotation creator must be the active authorized user'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;
