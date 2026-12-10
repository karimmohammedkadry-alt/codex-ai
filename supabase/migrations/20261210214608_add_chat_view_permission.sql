insert into public.permissions (permission_key, description)
values ('chat.view', 'عرض قائمة أعضاء الفريق والمحادثات الداخلية')
on conflict (permission_key) do update
set description = excluded.description;

insert into public.role_permissions (role_key, permission_key, is_allowed)
values
  ('owner', 'chat.view', true),
  ('admin', 'chat.view', true),
  ('member', 'chat.view', true)
on conflict (role_key, permission_key) do update
set is_allowed = excluded.is_allowed;
