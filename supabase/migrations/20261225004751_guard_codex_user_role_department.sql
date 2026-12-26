-- Enforce the account role/department contract at the database boundary.
-- Existing legacy rows are not rewritten by this migration. New Member inserts
-- must carry a supported department; an Admin-to-Member promotion may be
-- temporarily department-less so the Owner can assign it in the next step.

CREATE OR REPLACE FUNCTION private.guard_codex_user_role_department()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
BEGIN
  IF NEW.role IN ('owner', 'admin') AND NEW.department IS NOT NULL THEN
    RAISE EXCEPTION 'Owner and Admin accounts cannot have an employee department.'
      USING ERRCODE = '23514';
  END IF;

  IF NEW.role = 'member' THEN
    IF TG_OP = 'INSERT' THEN
      IF NEW.department IS NULL
         OR NEW.department NOT IN ('sales', 'marketing', 'social') THEN
        RAISE EXCEPTION 'New Member accounts require a department: sales, marketing, or social.'
          USING ERRCODE = '23514';
      END IF;
    ELSIF NEW.department IS NULL AND OLD.role = 'admin' THEN
      -- Allow role promotion first; department assignment is a separate Owner RPC.
      NULL;
    ELSIF NEW.department IS NULL
       OR NEW.department NOT IN ('sales', 'marketing', 'social') THEN
      RAISE EXCEPTION 'Member department must be sales, marketing, or social.'
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.guard_codex_user_role_department() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_guard_codex_user_role_department ON public.app_users;
CREATE TRIGGER trg_guard_codex_user_role_department
BEFORE INSERT OR UPDATE OF role, department ON public.app_users
FOR EACH ROW EXECUTE FUNCTION private.guard_codex_user_role_department();
