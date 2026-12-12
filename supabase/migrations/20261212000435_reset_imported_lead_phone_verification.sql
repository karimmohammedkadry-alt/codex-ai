-- If an imported lead's phone changes, its manual verification must be reset.
create or replace function public.reset_imported_lead_phone_verification()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
begin
  if new.source = 'CODEX Sales Contact Pack'
     and new.phone is distinct from old.phone then
    new.custom_fields :=
      (coalesce(new.custom_fields, '{}'::jsonb) - 'phone_verified_at' - 'phone_verified_by_uid')
      || jsonb_build_object(
        'phone_status',
        'تم تعديل الرقم؛ يحتاج تحققًا يدويًا'
      );
  end if;
  return new;
end;
$$;

drop trigger if exists clients_reset_imported_phone_verification on public.clients;
create trigger clients_reset_imported_phone_verification
before update of phone on public.clients
for each row
execute function public.reset_imported_lead_phone_verification();
