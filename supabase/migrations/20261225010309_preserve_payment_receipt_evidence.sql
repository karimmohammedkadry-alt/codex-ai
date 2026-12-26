begin;

-- Payment receipts are supporting evidence for posted collections.
-- Keep both metadata and private Storage objects immutable for authenticated users.
drop policy if exists client_payment_receipts_delete on public.client_payment_receipts;
revoke delete on table public.client_payment_receipts from public, anon, authenticated;

drop policy if exists codex_payment_receipts_storage_delete on storage.objects;

do $verification$
begin
  if has_table_privilege('authenticated', 'public.client_payment_receipts', 'DELETE') then
    raise exception 'Authenticated users must not hard-delete payment receipt metadata';
  end if;

  if exists (
    select 1 from pg_policies
     where schemaname = 'public'
       and tablename = 'client_payment_receipts'
       and cmd = 'DELETE'
  ) then
    raise exception 'Payment receipt DELETE policy must not remain';
  end if;

  if exists (
    select 1 from pg_policies
     where schemaname = 'storage'
       and tablename = 'objects'
       and policyname = 'codex_payment_receipts_storage_delete'
  ) then
    raise exception 'Payment receipt Storage DELETE policy must not remain';
  end if;
end;
$verification$;

commit;
