-- Preserve the four-argument client contract while the canonical RPC uses a
-- stable idempotency key for retry safety.
create or replace function public.request_codex_payment_reversal(
  p_payment_id uuid,
  p_amount numeric,
  p_reason text,
  p_reference text
)
returns uuid
language sql
set search_path = ''
as $function$
  select public.request_codex_payment_reversal(
    p_payment_id,
    p_amount,
    p_reason,
    pg_catalog.gen_random_uuid(),
    p_reference
  );
$function$;

revoke all on function public.request_codex_payment_reversal(uuid,numeric,text,text)
  from public, anon;
grant execute on function public.request_codex_payment_reversal(uuid,numeric,text,text)
  to authenticated, service_role;
