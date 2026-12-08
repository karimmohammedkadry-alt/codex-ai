-- Weekly performance reports are controlled by Owner, not Admin.
update public.role_permissions
set is_allowed=false
where role_key='admin' and permission_key='reports.generate_weekly';

insert into public.role_permissions(role_key,permission_key,is_allowed)
values ('owner','reports.generate_weekly',true)
on conflict(role_key,permission_key) do update set is_allowed=true;
