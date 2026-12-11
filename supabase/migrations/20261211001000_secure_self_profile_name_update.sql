-- A narrowly scoped self-service profile operation. The function can update only
-- the caller's own display name; it cannot change roles or permission fields.
create or replace function public.update_own_profile_name(p_full_name text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid text := public.current_firebase_uid();
begin
  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  if p_full_name is null or length(btrim(p_full_name)) < 2 or length(btrim(p_full_name)) > 100 then
    raise exception 'Display name must be between 2 and 100 characters';
  end if;

  update public.app_users
     set full_name = btrim(p_full_name)
   where firebase_uid = v_uid;

  if not found then
    raise exception 'Profile not found';
  end if;
end;
$$;

revoke all on function public.update_own_profile_name(text) from public, anon;
grant execute on function public.update_own_profile_name(text) to authenticated;
