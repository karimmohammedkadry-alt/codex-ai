-- Restore caller-privilege execution after the invoice batching update.
-- The RPC retains its explicit active-account and finance permission checks,
-- while RLS and table grants remain enforced for the invoking user.

begin;

alter function public.create_codex_invoice_from_quotation(uuid, jsonb)
  security invoker;

do $verification$
declare
  v_is_definer boolean;
  v_definition text;
begin
  select p.prosecdef
    into v_is_definer
    from pg_catalog.pg_proc p
   where p.oid = 'public.create_codex_invoice_from_quotation(uuid,jsonb)'::regprocedure;

  if v_is_definer is distinct from false then
    raise exception 'Invoice-from-quotation RPC must remain SECURITY INVOKER';
  end if;

  select pg_catalog.pg_get_functiondef(
    'public.create_codex_invoice_from_quotation(uuid,jsonb)'::regprocedure
  ) into v_definition;

  if position('private.is_active_codex_account()' in v_definition) = 0
     or position('finance.view' in v_definition) = 0
     or position('finance.manage' in v_definition) = 0
     or position('codex.invoice_items_batch_rpc' in v_definition) = 0 then
    raise exception 'Invoice-from-quotation RPC is missing its actor, permission, or batch safeguards';
  end if;

  if has_function_privilege('anon',
       'public.create_codex_invoice_from_quotation(uuid,jsonb)', 'EXECUTE')
     or not has_function_privilege('authenticated',
       'public.create_codex_invoice_from_quotation(uuid,jsonb)', 'EXECUTE') then
    raise exception 'Invoice-from-quotation RPC grants are invalid';
  end if;
end;
$verification$;

commit;
