import { withCodexCors } from "../_shared/cors.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { isPublicIpAddress } from "../_shared/pinned_https.ts";

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});

async function validatePublicHealthUrl(raw: unknown): Promise<string> {
  if (typeof raw !== "string" || raw.length > 2048) {
    throw new Error("رابط Health Check غير صالح.");
  }
  const url = new URL(raw.trim());
  if (
    url.protocol !== "https:" || url.username || url.password ||
    url.search || url.hash || (url.port && url.port !== "443")
  ) {
    throw new Error("استخدم رابط HTTPS عام بدون بيانات دخول أو query tokens.");
  }
  const host = url.hostname.toLowerCase().replace(/^\[|\]$/g, "");
  if (
    !host.includes(".") || host === "localhost" ||
    /\.(localhost|local|internal|test|invalid|example)$/.test(host) ||
    /^\d{1,3}(\.\d{1,3}){3}$/.test(host) || host.includes(":")
  ) {
    throw new Error("اسم المضيف غير مسموح به.");
  }

  const addresses: string[] = [];
  for (const type of ["A", "AAAA"]) {
    const response = await fetch(
      `https://dns.google/resolve?name=${encodeURIComponent(host)}&type=${type}`,
      { signal: AbortSignal.timeout(4000) },
    );
    if (!response.ok) continue;
    const data = await response.json();
    for (const answer of data.Answer ?? []) {
      if (answer.type === (type === "A" ? 1 : 28)) {
        addresses.push(String(answer.data).replace(/^\[|\]$/g, ""));
      }
    }
  }
  if (!addresses.length || addresses.some((address) => !isPublicIpAddress(address))) {
    throw new Error("الرابط لا يشير حصريًا إلى عناوين IP عامة.");
  }
  return url.toString();
}

Deno.serve((req: Request) => withCodexCors(req, async () => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = req.headers.get("Authorization");
  if (!supabaseUrl || !anonKey || !serviceKey || !authorization?.startsWith("Bearer ")) {
    return json({ error: "Authentication required" }, 401);
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authorization } },
  });
  const { data: authData, error: authError } = await userClient.auth.getUser();
  if (authError || !authData.user) return json({ error: "Invalid session" }, 401);

  const { data: actor, error: actorError } = await userClient
    .from("app_users")
    .select("role,is_active,deleted_at")
    .eq("firebase_uid", authData.user.id)
    .maybeSingle();
  if (
    actorError || !actor || actor.role !== "owner" ||
    actor.is_active !== true || actor.deleted_at !== null
  ) {
    return json({ error: "Owner access is required." }, 403);
  }

  const { data: canManage, error: permissionError } = await userClient.rpc(
    "has_codex_permission",
    { p_permission_key: "integrations.manage" },
  );
  if (permissionError || canManage !== true) {
    return json({ error: "Permission integrations.manage is required." }, 403);
  }

  try {
    const body = await req.json();
    const integrationId = typeof body.integration_id === "string" ? body.integration_id.trim() : "";
    const displayName = typeof body.display_name === "string" ? body.display_name.trim() : "";
    if (!integrationId || displayName.length < 2 || displayName.length > 100) {
      return json({ error: "بيانات التكامل غير مكتملة أو غير صالحة." }, 400);
    }

    const healthUrl = await validatePublicHealthUrl(body.health_url);
    const authMode = body.auth_mode;
    const checkMode = body.check_mode;
    if (!["none", "bearer", "api_key_header", "basic"].includes(authMode)) {
      return json({ error: "طريقة المصادقة غير مدعومة." }, 400);
    }
    if (!["health", "webhook"].includes(checkMode)) {
      return json({ error: "نوع الاختبار غير مدعوم." }, 400);
    }

    const headerName = typeof body.header_name === "string" ? body.header_name.trim() : "x-api-key";
    if (
      authMode === "api_key_header" &&
      (!/^[A-Za-z0-9-]{1,64}$/.test(headerName) ||
        ["host", "cookie", "set-cookie", "content-length", "connection", "origin", "referer"].includes(headerName.toLowerCase()))
    ) {
      return json({ error: "اسم Header غير صالح." }, 400);
    }

    const expectedStatus = body.expected_status === null || body.expected_status === ""
      ? null : Number(body.expected_status);
    if (
      expectedStatus !== null &&
      (!Number.isInteger(expectedStatus) || expectedStatus < 100 || expectedStatus > 599)
    ) {
      return json({ error: "HTTP Status المتوقع يجب أن يكون بين 100 و599." }, 400);
    }

    const admin = createClient(supabaseUrl, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: existing, error: loadError } = await admin
      .from("api_integrations")
      .select("id,secret_reference,public_config")
      .eq("id", integrationId)
      .maybeSingle();
    if (loadError) throw loadError;
    if (!existing) return json({ error: "Integration not found." }, 404);

    const previousConfig = (existing.public_config ?? {}) as Record<string, unknown>;
    let previousOrigin: string | null = null;
    if (typeof previousConfig.health_url === "string") {
      try {
        previousOrigin = new URL(previousConfig.health_url).origin;
      } catch {
        previousOrigin = null;
      }
    }
    const nextOrigin = new URL(healthUrl).origin;
    const previousAuthMode = typeof previousConfig.auth_mode === "string"
      ? previousConfig.auth_mode : "none";
    const originChanged = previousOrigin !== nextOrigin;
    const credentialsMustBeRotated = authMode !== "none" && (
      previousAuthMode !== authMode ||
      originChanged ||
      !existing.secret_reference
    );
    const shouldDetachOldSecret = Boolean(existing.secret_reference) && (
      authMode === "none" ||
      previousAuthMode !== authMode ||
      originChanged
    );
    const checkedAt = new Date().toISOString();
    const updatePayload: Record<string, unknown> = {
        display_name: displayName,
        public_config: {
          health_url: healthUrl,
          auth_mode: authMode,
          check_mode: checkMode,
          header_name: authMode === "api_key_header" ? headerName : "x-api-key",
          expected_status: expectedStatus,
        },
        connection_status: "pending",
        last_checked_at: null,
        last_error: null,
        last_response_ms: null,
        last_status_code: null,
        last_result_details: {},
        updated_at: checkedAt,
      };
    if (shouldDetachOldSecret) {
      // Detach the old Vault reference so credentials are never reused against a new host or auth scheme.
      updatePayload.secret_reference = null;
    }
    const { data: updated, error: updateError } = await admin
      .from("api_integrations")
      .update(updatePayload)
      .eq("id", integrationId)
      .select("id,display_name,connection_status,public_config,updated_at")
      .single();
    if (updateError) throw updateError;

    return json({
      success: true,
      credentials_must_be_rotated: credentialsMustBeRotated,
      integration: updated,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Integration update failed.";
    return json({ error: message.slice(0, 400) }, 400);
  }
}));
