import { withCodexCors } from "../_shared/cors.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { isPublicIpAddress, pinnedHttpsRequest } from "../_shared/pinned_https.ts";
import { resolveValidatedRedirect } from "../_shared/https_redirect.ts";

const cors = {  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...cors, "Content-Type": "application/json", "Cache-Control": "no-store" },
});

async function validatePublicUrl(raw: string): Promise<{ url: URL; host: string; addresses: string[] }> {
  const url = new URL(raw);
  if (url.protocol !== "https:" || url.username || url.password || url.search || url.hash ||
      (url.port && url.port !== "443")) throw new Error("استخدم رابط HTTPS عام بدون بيانات دخول أو query tokens.");
  const host = url.hostname.toLowerCase().replace(/^\[|\]$/g, "");
  if (!host.includes(".") || host === "localhost" ||
      /\.(localhost|local|internal|test|invalid|example)$/.test(host) ||
      /^\d{1,3}(\.\d{1,3}){3}$/.test(host) || host.includes(":")) {
    throw new Error("اسم المضيف غير مسموح به.");
  }
  const addresses: string[] = [];
  for (const type of ["A", "AAAA"]) {
    const response = await fetch(`https://dns.google/resolve?name=${encodeURIComponent(host)}&type=${type}`, {
      signal: AbortSignal.timeout(4000),
    });
    if (!response.ok) continue;
    const data = await response.json();
    for (const answer of data.Answer ?? []) {
      if (answer.type === (type === "A" ? 1 : 28)) addresses.push(String(answer.data));
    }
  }
  if (!addresses.length || addresses.some((address) => !isPublicIpAddress(address))) throw new Error("الرابط لا يشير حصريًا إلى عنوان IP عام.");
  return { url, host, addresses };
}

async function requestHealth(
  target: { url: URL; host: string; addresses: string[] },
  headers: Headers,
  expectedStatus: number | null,
  checkMode: string,
  integration: { id: string; provider_key: string; display_name: string },
) {
  let current = target;
  let response: Response | null = null;
  for (let redirects = 0; redirects <= 3; redirects++) {
    response = await pinnedHttpsRequest(current.url, current.addresses, {
      method: checkMode === "webhook" ? "POST" : "HEAD",
      headers: checkMode === "webhook"
        ? new Headers([...headers.entries(), ["Content-Type", "application/json"]])
        : headers,
      ...(checkMode === "webhook" ? {
        body: JSON.stringify({
          event: "codex.integration.test",
          test: true,
          source: "CODEX",
          integration: { id: integration.id, provider_key: integration.provider_key, display_name: integration.display_name },
          sent_at: new Date().toISOString(),
        }),
      } : {}),
    }, 9000);
    if ([301, 302, 303, 307, 308].includes(response.status)) {
      const location = response.headers.get("location");
      await response.body?.cancel();
      if (!location || redirects === 3) throw new Error("عدد التحويلات أكبر من المسموح.");
      current = await resolveValidatedRedirect(
        current.url,
        location,
        validatePublicUrl,
        { sameOrigin: true },
      );
      continue;
    }
    if (checkMode === "health" && response.status === 405) {
      await response.body?.cancel();
      response = await pinnedHttpsRequest(current.url, current.addresses, {
        method: "GET",
        headers: { ...Object.fromEntries(headers.entries()), Range: "bytes=0-0" },
      }, 9000);
    }
    break;
  }
  const statusCode = response?.status ?? 0;
  await response?.body?.cancel();
  const connected = expectedStatus !== null
    ? statusCode === expectedStatus
    : checkMode === "webhook" ? statusCode >= 200 && statusCode < 300 : statusCode >= 200 && statusCode < 400;
  return { connected, status_code: statusCode };
}

Deno.serve((req: Request) => withCodexCors(req, async () => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = req.headers.get("Authorization");
  if (!url || !anonKey || !serviceKey || !authorization?.startsWith("Bearer ")) return json({ error: "Authentication required" }, 401);

  const userClient = createClient(url, anonKey, { global: { headers: { Authorization: authorization } } });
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

  const { data: canManage, error: permissionError } = await userClient.rpc("has_codex_permission", {
    p_permission_key: "integrations.test",
  });
  if (permissionError || canManage !== true) return json({ error: "Permission integrations.test is required" }, 403);
  const { data: canView, error: viewPermissionError } = await userClient.rpc("has_codex_permission", {
    p_permission_key: "integrations.view",
  });
  if (viewPermissionError || canView !== true) return json({ error: "Permission integrations.view is required" }, 403);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  let integrationId: string | null = null;
  let checkMode = "health";
  let checkedAt = new Date().toISOString();
  try {
    const body = await req.json();
    integrationId = typeof body.integration_id === "string" ? body.integration_id : null;
    if (!integrationId) return json({ error: "integration_id is required" }, 400);

    const { data: integration, error: loadError } = await admin.from("api_integrations")
      .select("id,provider_key,display_name,connection_status,secret_reference,public_config")
      .eq("id", integrationId).maybeSingle();
    if (loadError) throw loadError;
    if (!integration) return json({ error: "Integration not found" }, 404);

    if (typeof body.secret === "string" && body.secret.length > 0) {
      if (body.secret.length > 4096) return json({ error: "Secret is too long" }, 400);
      const { error: storeError } = await admin.rpc("store_codex_api_integration_secret", {
        p_integration_id: integration.id,
        p_secret: body.secret,
        p_actor_uid: authData.user.id,
      });
      if (storeError) throw new Error("Could not store the integration secret securely");
    }

    const config = (integration.public_config ?? {}) as Record<string, unknown>;
    if (body.store_secret_only === true) {
      if (typeof body.secret !== "string" || body.secret.length === 0) {
        return json({ error: "A secret is required for storage." }, 400);
      }
      if (config.auth_mode === "none") {
        return json({ error: "This integration does not require credentials." }, 400);
      }
      config.credentials_required = false;
      const { error: configError } = await admin.from("api_integrations")
        .update({
          public_config: config,
          connection_status: "pending",
          last_error: null,
          updated_at: new Date().toISOString(),
        })
        .eq("id", integration.id);
      if (configError) throw new Error("تعذر تحديث حالة بيانات المصادقة.");
      return json({ success: true, secret_saved: true, checked: false });
    }
    if (config.credentials_required === true && !(typeof body.secret === "string" && body.secret.length > 0)) {
      return json({ connected: false, status: "not_configured", message: "أدخل مفتاحًا جديدًا قبل اختبار الاتصال." }, 400);
    }
    if (typeof body.secret === "string" && body.secret.length > 0 && config.credentials_required === true) {
      config.credentials_required = false;
      const { error: configError } = await admin.from("api_integrations")
        .update({ public_config: config, updated_at: new Date().toISOString() })
        .eq("id", integration.id);
      if (configError) throw new Error("تعذر تحديث حالة بيانات المصادقة.");
    }
    const healthUrl = typeof config.health_url === "string" ? config.health_url : "";
    const authMode = typeof config.auth_mode === "string" ? config.auth_mode : "none";
    checkMode = typeof config.check_mode === "string" ? config.check_mode : "health";
    if (!["health", "webhook"].includes(checkMode)) throw new Error("نوع اختبار التكامل غير مدعوم.");
    if (!healthUrl) throw new Error("أضف Health Check URL أولًا.");
    if (!["none", "bearer", "api_key_header", "basic"].includes(authMode)) throw new Error("نوع المصادقة غير مدعوم.");

    let secret: string | null = null;
    if (authMode !== "none") {
      const { data, error } = await admin.rpc("get_codex_api_integration_secret", { p_integration_id: integration.id });
      if (error) throw new Error("تعذر استرجاع السر من المخزن الآمن.");
      secret = typeof data === "string" ? data : null;
      if (!secret) {
        await admin.from("api_integrations").update({
          connection_status: "not_configured", last_error: "Credential is required for this authentication mode.",
          last_checked_at: checkedAt, updated_at: checkedAt,
        }).eq("id", integration.id);
        return json({ connected: false, status: "not_configured", message: "أدخل بيانات المصادقة لاختبار الاتصال." }, 400);
      }
    }

    const validated = await validatePublicUrl(healthUrl);
    const headers = new Headers({ "User-Agent": "CODEX-API-Integration-Check/1.0", "Accept": "application/json, */*" });
    if (authMode === "bearer" && secret) headers.set("Authorization", `Bearer ${secret}`);
    if (authMode === "api_key_header" && secret) {
      const headerName = typeof config.header_name === "string" ? config.header_name : "x-api-key";
      if (!/^[A-Za-z0-9-]{1,64}$/.test(headerName) || ["host","cookie","set-cookie","content-length","connection","origin","referer"].includes(headerName.toLowerCase())) throw new Error("اسم Header غير صالح.");
      headers.set(headerName, secret);
    }
    if (authMode === "basic" && secret) {
      const encoded = btoa(String.fromCharCode(...new TextEncoder().encode(secret)));
      headers.set("Authorization", `Basic ${encoded}`);
    }

    const expectedStatus = Number.isInteger(config.expected_status) && Number(config.expected_status) >= 100 && Number(config.expected_status) <= 599
      ? Number(config.expected_status) : null;
    const started = Date.now();
    const result = await requestHealth(validated, headers, expectedStatus, checkMode, integration);
    checkedAt = new Date().toISOString();
    const connectionStatus = result.connected ? "connected" : "error";
    const lastError = result.connected ? null : `Unexpected HTTP status ${result.status_code}`;
    const { error: updateError } = await admin.from("api_integrations").update({
      connection_status: connectionStatus,
      last_checked_at: checkedAt,
      last_error: lastError,
      last_response_ms: Date.now() - started,
      last_status_code: result.status_code,
      last_result_details: { host: validated.host, auth_mode: authMode, check_mode: checkMode, expected_status: expectedStatus, status_code: result.status_code },
      updated_at: checkedAt,
    }).eq("id", integration.id);
    if (updateError) throw updateError;
    const { error: historyError } = await admin.from("api_integration_checks").insert({
      integration_id: integration.id,
      checked_at: checkedAt,
      check_mode: checkMode,
      status: connectionStatus,
      http_status: result.status_code,
      response_ms: Date.now() - started,
      error_message: lastError,
      details: { host: validated.host, auth_mode: authMode, expected_status: expectedStatus },
    });
    if (historyError) throw historyError;

    return json({
      connected: result.connected,
      status: connectionStatus,
      http_status: result.status_code,
      response_ms: Date.now() - started,
      message: lastError,
      checked_at: checkedAt,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Integration check failed";
    if (integrationId) {
      await admin.from("api_integrations").update({
        connection_status: "error", last_checked_at: checkedAt,
        last_error: message.slice(0, 300), last_response_ms: null, last_status_code: null,
        last_result_details: { check_failed: true, check_mode: checkMode }, updated_at: checkedAt,
      }).eq("id", integrationId);
      await admin.from("api_integration_checks").insert({
        integration_id: integrationId,
        checked_at: checkedAt,
        check_mode: checkMode,
        status: "error",
        error_message: message.slice(0, 300),
        details: { check_failed: true },
      });
    }
    return json({ connected: false, status: "error", message: message.slice(0, 500), checked_at: checkedAt }, 200);
  }
}));
