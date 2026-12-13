-- Add the ERP workspace permission to the canonical permission catalog.
-- This migration is committed for review and is not applied automatically.
INSERT INTO public.permissions (permission_key, description)
VALUES ('erp.view', 'View ERP workspace')
ON CONFLICT (permission_key) DO UPDATE
SET description = EXCLUDED.description;

INSERT INTO public.role_permissions (role_key, permission_key, is_allowed)
VALUES
  ('owner', 'erp.view', true),
  ('admin', 'erp.view', true),
  ('member', 'erp.view', true)
ON CONFLICT (role_key, permission_key) DO UPDATE
SET is_allowed = EXCLUDED.is_allowed;
