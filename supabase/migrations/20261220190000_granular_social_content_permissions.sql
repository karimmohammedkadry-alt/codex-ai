-- Granular content permissions. This migration is for the development branch only.
-- Production is not modified by committing this file.

begin;

insert into public.permissions(permission_key, description)
values
  ('social.create', 'إنشاء محتوى السوشيال'),
  ('social.edit', 'تعديل محتوى السوشيال'),
  ('social.schedule', 'جدولة محتوى السوشيال'),
  ('social.publish', 'تسجيل حالة النشر للمحتوى'),
  ('social.delete', 'حذف محتوى السوشيال')
on conflict (permission_key) do update
set description = excluded.description;

insert into public.role_permissions(role_key, permission_key, is_allowed)
select roles.role_key, permissions.permission_key,
       case when roles.role_key in ('owner', 'admin') then true else false end
from public.roles roles
cross join public.permissions permissions
where roles.role_key in ('owner', 'admin', 'member')
  and permissions.permission_key in (
    'social.create', 'social.edit', 'social.schedule',
    'social.publish', 'social.delete'
  )
on conflict (role_key, permission_key) do update
set is_allowed = excluded.is_allowed;

drop policy if exists social_posts_insert on public.social_posts;
drop policy if exists social_posts_update on public.social_posts;
drop policy if exists social_posts_delete on public.social_posts;

create policy social_posts_insert
on public.social_posts for insert to authenticated
with check (
  private.is_active_codex_user()
  and private.has_codex_permission('social.create')
  and created_by_uid = private.current_firebase_uid()
  and status in ('idea', 'draft')
  and scheduled_at is null
  and published_at is null
  and post_url is null
);

create policy social_posts_update
on public.social_posts for update to authenticated
using (
  private.is_active_codex_user()
  and private.has_codex_permission('social.edit')
)
with check (
  private.is_active_codex_user()
  and private.has_codex_permission('social.edit')
);

create policy social_posts_delete
on public.social_posts for delete to authenticated
using (
  private.is_active_codex_user()
  and private.has_codex_permission('social.delete')
);

-- Keep lifecycle fields out of direct client updates. They are changed only
-- through the guarded transition RPC below.
revoke update on table public.social_posts from public, anon, authenticated;
grant update (title, caption, content_type, campaign_id, assigned_to_uid, updated_at)
  on table public.social_posts to authenticated;

create or replace function public.transition_codex_social_post(
  p_post_id uuid,
  p_status text,
  p_scheduled_at timestamptz default null,
  p_post_url text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid text;
  v_updated_id uuid;
  v_current_status text;
begin
  if not private.is_active_codex_user()
     or not private.has_codex_permission('social.view') then
    raise exception 'Active CODEX account with social.view permission required' using errcode = '42501';
  end if;

  v_uid := private.current_firebase_uid();
  if v_uid is null then
    raise exception 'Authenticated CODEX user required' using errcode = '42501';
  end if;

  if p_status is null or p_status not in ('idea', 'draft', 'approved', 'scheduled', 'published', 'cancelled') then
    raise exception 'Unsupported social post status' using errcode = '22023';
  end if;

  select status into v_current_status
    from public.social_posts
   where id = p_post_id
   for update;

  if not found then
    raise exception 'Social post not found' using errcode = 'P0002';
  end if;

  if v_current_status = 'published' and p_status <> 'published' then
    raise exception 'Published content cannot be moved back to a planning state' using errcode = '22023';
  end if;

  if p_status = 'scheduled' then
    if not private.has_codex_permission('social.schedule') then
      raise exception 'social.schedule permission required' using errcode = '42501';
    end if;
    if p_scheduled_at is null or p_scheduled_at <= now() then
      raise exception 'A future schedule time is required' using errcode = '22023';
    end if;
  elsif p_status = 'published' then
    if v_current_status not in ('draft', 'approved', 'scheduled', 'published') then
      raise exception 'Only draft, approved or scheduled content can be marked published' using errcode = '22023';
    end if;
    if not private.has_codex_permission('social.publish') then
      raise exception 'social.publish permission required' using errcode = '42501';
    end if;
    if p_post_url is not null and p_post_url !~ '^https?://' then
      raise exception 'Post URL must be HTTP or HTTPS' using errcode = '22023';
    end if;
  elsif not private.has_codex_permission('social.edit') then
    raise exception 'social.edit permission required' using errcode = '42501';
  end if;

  update public.social_posts
     set status = p_status,
         scheduled_at = case when p_status = 'scheduled' then p_scheduled_at else null end,
         published_at = case when p_status = 'published' then now() else null end,
         post_url = case when p_status = 'published' then p_post_url else null end,
         updated_at = now()
   where id = p_post_id
   returning id into v_updated_id;

  if v_updated_id is null then
    raise exception 'Social post not found' using errcode = 'P0002';
  end if;

  return v_updated_id;
end;
$$;

revoke all on function public.transition_codex_social_post(uuid, text, timestamptz, text)
  from public, anon;
grant execute on function public.transition_codex_social_post(uuid, text, timestamptz, text)
  to authenticated;

commit;
