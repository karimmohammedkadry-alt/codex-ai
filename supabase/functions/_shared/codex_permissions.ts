import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

export type CodexPermissionResult =
  | { status: "allowed"; userId: string }
  | { status: "denied" | "unauthenticated" | "error" };

/**
 * Resolves a CODEX permission using a verified Supabase access token and the
 * same precedence as private.has_codex_permission:
 * active account -> Owner-only users.manage -> Owner bypass -> user override
 * -> role default. The admin client is server-only and must never reach a
 * browser or user-controlled context.
 */
export async function checkActiveCodexPermission(
  admin: SupabaseClient,
  accessToken: string,
  permissionKey: string,
): Promise<CodexPermissionResult> {
  const { data: authData, error: authError } = await admin.auth.getUser(accessToken);
  if (authError) return { status: "error" };
  if (!authData.user) return { status: "unauthenticated" };

  const userId = authData.user.id;
  const { data: account, error: accountError } = await admin
    .from("app_users")
    .select("role,is_active")
    .eq("firebase_uid", userId)
    .maybeSingle();

  if (accountError) return { status: "error" };
  if (!account || account.is_active !== true || typeof account.role !== "string") {
    return { status: "denied" };
  }

  if (permissionKey === "users.manage") {
    return account.role === "owner"
      ? { status: "allowed", userId }
      : { status: "denied" };
  }
  if (account.role === "owner") return { status: "allowed", userId };

  const { data: override, error: overrideError } = await admin
    .from("user_permission_overrides")
    .select("is_allowed")
    .eq("firebase_uid", userId)
    .eq("permission_key", permissionKey)
    .maybeSingle();

  if (overrideError) return { status: "error" };
  if (override) {
    return override.is_allowed === true
      ? { status: "allowed", userId }
      : { status: "denied" };
  }

  const { data: rolePermission, error: rolePermissionError } = await admin
    .from("role_permissions")
    .select("is_allowed")
    .eq("role_key", account.role)
    .eq("permission_key", permissionKey)
    .maybeSingle();

  if (rolePermissionError) return { status: "error" };
  return rolePermission?.is_allowed === true
    ? { status: "allowed", userId }
    : { status: "denied" };
}
