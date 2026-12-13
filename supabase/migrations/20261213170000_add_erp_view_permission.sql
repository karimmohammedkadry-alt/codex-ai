-- Add missing navigation permissions to the canonical permission catalog.
-- This migration is committed for review and is not applied automatically.
INSERT INTO public.permissions (permission_key, description)
VALUES ('erp.view', 'View ERP workspace')
ON CONFLICT (permission_key) DO NOTHING;

INSERT INTO public.role_permissions (role_key, permission_key, is_allowed)
VALUES
  ('owner', 'erp.view', true),
  ('admin', 'erp.view', true),
  ('member', 'erp.view', true)
ON CONFLICT (role_key, permission_key) DO NOTHING;

-- Employees can view their own target records; management remains admin/owner-only.
INSERT INTO public.permissions (permission_key, description)
VALUES ('targets.view', 'View assigned employee targets')
ON CONFLICT (permission_key) DO NOTHING;

INSERT INTO public.role_permissions (role_key, permission_key, is_allowed)
VALUES
  ('owner', 'targets.view', true),
  ('admin', 'targets.view', true),
  ('member', 'targets.view', true)
ON CONFLICT (role_key, permission_key) DO NOTHING;
