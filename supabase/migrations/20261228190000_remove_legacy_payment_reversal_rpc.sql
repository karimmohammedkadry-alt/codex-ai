begin;

-- Remove the legacy four-argument overload. It generated a fresh request key
-- on every call, so a retry could create a second reversal request.
drop function if exists public.request_codex_payment_reversal(uuid,numeric,text,text);

do $verification$
begin
  if to_regprocedure('public.request_codex_payment_reversal(uuid,numeric,text,text)') is not null then
    raise exception 'Legacy four-argument payment reversal RPC still exists';
  end if;

  if to_regprocedure('public.request_codex_payment_reversal(uuid,numeric,text,uuid,text)') is null then
    raise exception 'Canonical idempotent payment reversal RPC is missing';
  end if;

  if not has_function_privilege(
       'authenticated',
       'public.request_codex_payment_reversal(uuid,numeric,text,uuid,text)',
       'EXECUTE'
     )
     or has_function_privilege(
       'anon',
       'public.request_codex_payment_reversal(uuid,numeric,text,uuid,text)',
       'EXECUTE'
     ) then
    raise exception 'Canonical payment reversal RPC grants are invalid';
  end if;
end;
$verification$;

commit;
