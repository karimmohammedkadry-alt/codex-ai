import { checkActiveCodexPermission } from "./codex_permissions.ts";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

type FakeState = {
  userId?: string | null;
  authError?: boolean;
  account?: { role: string; is_active: boolean } | null;
  accountError?: boolean;
  override?: { is_allowed: boolean } | null;
  overrideError?: boolean;
  rolePermission?: { is_allowed: boolean } | null;
  rolePermissionError?: boolean;
};

function fakeAdmin(state: FakeState): SupabaseClient {
  const resultFor = (table: string) => {
    if (table === "app_users") return {
      data: state.account ?? null,
      error: state.accountError ? new Error("account lookup failed") : null,
    };
    if (table === "user_permission_overrides") return {
      data: state.override ?? null,
      error: state.overrideError ? new Error("override lookup failed") : null,
    };
    return {
      data: state.rolePermission ?? null,
      error: state.rolePermissionError ? new Error("role lookup failed") : null,
    };
  };

  const client = {
    auth: {
      getUser: async (_token: string) => ({
        data: { user: state.userId ? { id: state.userId } : null },
        error: state.authError ? new Error("auth lookup failed") : null,
      }),
    },
    from: (table: string) => {
      const query = {
        select: () => query,
        eq: () => query,
        maybeSingle: async () => resultFor(table),
      };
      return query;
    },
  };
  return client as unknown as SupabaseClient;
}

Deno.test("permission resolver rejects missing or inactive accounts", async () => {
  const missing = await checkActiveCodexPermission(fakeAdmin({ userId: "u1" }), "token", "ai.view");
  const inactive = await checkActiveCodexPermission(
    fakeAdmin({ userId: "u1", account: { role: "member", is_active: false } }),
    "token",
    "ai.view",
  );
  if (missing.status !== "denied" || inactive.status !== "denied") throw new Error("Inactive accounts must be denied");
});

Deno.test("permission resolver allows Owner and keeps users.manage Owner-only", async () => {
  const owner = await checkActiveCodexPermission(
    fakeAdmin({ userId: "owner", account: { role: "owner", is_active: true } }),
    "token",
    "ai.view",
  );
  const member = await checkActiveCodexPermission(
    fakeAdmin({
      userId: "member",
      account: { role: "member", is_active: true },
      override: { is_allowed: true },
    }),
    "token",
    "users.manage",
  );
  if (owner.status !== "allowed" || member.status !== "denied") throw new Error("Owner-only permission boundary failed");
});

Deno.test("permission resolver gives explicit user overrides precedence", async () => {
  const denied = await checkActiveCodexPermission(
    fakeAdmin({
      userId: "member",
      account: { role: "member", is_active: true },
      override: { is_allowed: false },
      rolePermission: { is_allowed: true },
    }),
    "token",
    "ai.view",
  );
  const allowed = await checkActiveCodexPermission(
    fakeAdmin({
      userId: "member",
      account: { role: "member", is_active: true },
      override: { is_allowed: true },
      rolePermission: { is_allowed: false },
    }),
    "token",
    "ai.view",
  );
  if (denied.status !== "denied" || allowed.status !== "allowed") throw new Error("User override precedence failed");
});

Deno.test("permission resolver falls back to role defaults and fails closed on lookup errors", async () => {
  const roleAllowed = await checkActiveCodexPermission(
    fakeAdmin({
      userId: "admin",
      account: { role: "admin", is_active: true },
      rolePermission: { is_allowed: true },
    }),
    "token",
    "integrations.manage",
  );
  const failedClosed = await checkActiveCodexPermission(
    fakeAdmin({
      userId: "admin",
      account: { role: "admin", is_active: true },
      overrideError: true,
    }),
    "token",
    "integrations.manage",
  );
  if (roleAllowed.status !== "allowed" || failedClosed.status !== "error") throw new Error("Role fallback or fail-closed behavior failed");
});
