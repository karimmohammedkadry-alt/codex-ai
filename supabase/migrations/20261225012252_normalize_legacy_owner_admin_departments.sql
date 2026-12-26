-- Reconcile legacy Owner/Admin departments with the enforced account contract.
-- The sync_chat_contact_directory trigger mirrors the corrected department to chat_contacts.
UPDATE public.app_users
   SET department = NULL,
       updated_at = pg_catalog.now()
 WHERE role IN ('owner', 'admin')
   AND department IS NOT NULL;
