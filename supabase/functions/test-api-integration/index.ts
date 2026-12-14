import { createClient } from "npm:@supabase/supabase-js@2";
import { readJsonObject } from "../_shared/request.ts";
import { pinnedHttpsRequest } from "../_shared/pinned_https.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...cors, "Content-Type": "application/json", "Cache-Control": "no-store" },
});

function isPrivateIp(ip: string): boolean {
  if (ip.includes(":")) {
    const value = ip.toLowerCase();
    const parts = value.split(":");
    const first = Number.parseInt(parts[0] || "0", 16);
    const second = Number.parseInt(parts[1] || "0", 16);
    // Only allow global-unicast IPv6 (2000::/3); reject transition,
    // documentation, link-local, unique-local, site-local and multicast space.
    return !Number.isInteger(first) || first < 0x2000 || first > 0x3fff ||
      value.startsWith("2001:db8:") || value.startsWith("2002:") ||
      (first === 0x2001 && second <= 0x01ff) ||
      value.startsWith("3fff:") || value.startsWith("fc") ||
      value.startsWith("fd") || /^fe[89a-f]/.test(value) ||
      /^fe[c-f]/.test(value) || value.startsWith("ff") ||
      value.startsWith("::ffff:");
  }
  if (!/^\d{1,3}(\.\d{1,3}){3}$/.test(ip)) return true;
  const p = ip.split(".").map(Number);
  if (p.length !== 4 || p.some((v) => !Number.isInteger(v) || v < 0 || v > 255)) return true;
  return p[0] === 0 || p[0] === 10 || p[0] === 127 ||
    (p[0] === 169 && p[1] === 254) ||
    (p[0] === 172 && p[1] >= 16 && p[1] <= 31) ||
    (p[0] === 192 && (p[1] === 168 || (p[1] === 0) || (p[1] === 88 && p[2] === 99))) ||
    (p[0] === 198 && (p[1] === 18 || p[1] === 19 || (p[1] === 51 && p[2] === 100))) ||
    (p[0] === 203 && p[1] === 0 && p[2] === 113) ||
    (p[0] === 100 && p[1] >= 64 && p[1] <= 127) ||
    p[0] >= 224;
}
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
    if (!response.ok) throw new Error("Public DNS resolution failed.");
    const dnsText = await response.text();
    if (dnsText.length > 64 * 1024) throw new Error("Public DNS response exceeded the allowed size.");
    const data = JSON.parse(dnsText);
    if (data.Status !== 0 || data.TC === true || !Array.isArray(data.Answer ?? [])) throw new Error("Public DNS resolution was incomplete or unsuccessful.");
    if ((data.Answer ?? []).length > 64) throw new Error("Public DNS returned too many records.");
    for (const answer of data.Answer ?? []) {
      if (answer.type === (type === "A" ? 1 : 28)) addresses.push(String(answer.data));
    }
  }
  if (!addresses.length || addresses.some(isPrivateIp)) throw new Error("الرابط لا يشير حصريًا إلى عنوان IP عام.");
  return { url, host, addresses: [...new Set(addresses)] };
}

async function requestHealth(
  url: URL,
  addresses: string[],
  headers: Headers,
  expectedStatus: number | null,
  checkMode: string,
  integration: { id: string; provider_key: string; display_name: string },
) {
  let current = url;
  let response: Response | null = null;
  for (let redirects = 0; redirects <= 3; redirects++) {
    const webhookBody = checkMode === "webhook" ? JSON.stringify({
      event: "codex.integration.test",
      test: true,
      source: "CODEX",
      integration: { id: integration.id, provider_key: integration.provider_key, display_name: integration.display_name },
      sent_at: new Date().toISOString(),
    }) : undefined;
    const outboundHeaders = new Headers(headers);
    if (checkMode === "webhook") outboundHeaders.set("Content-Type", "application/json");
    const pinned = await pinnedHttpsRequest({
      url: current, addresses, method: checkMode === "webhook" ? "POST" : "HEAD",
      headers: outboundHeaders, body: webhookBody, timeoutMs: 9000,
    });
    response = new Response(null, { status: pinned.status, headers: pinned.location ? { location: pinned.location } : {} });
    if ([301, 302, 303, 307, 308].includes(response.status)) {
      if (checkMode === "webhook") throw new Error("Webhook redirects are blocked to prevent duplicate deliveries.");
      const location = response.headers.get("location");
      await response.body?.cancel();
      if (!location || redirects === 3) throw new Error("عدد التحويلات أكبر من المسموح.");
      const nextUrl = new URL(location, current);
      if (nextUrl.origin !== current.origin) throw new Error("Cross-origin redirects are blocked to protect API credentials.");
      const next = await validatePublicUrl(nextUrl.toString());
      current = next.url;
      addresses = next.addresses;
      continue;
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

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = req.headers.get("Authorization");
  if (!url || !anonKey || !serviceKey || !authorization?.startsWith("Bearer ")) return json({ error: "Authentication required" }, 401);

  const userClient = createClient(url, anonKey, { global: { headers: { Authorization: authorization } } });
  const { data: authData, error: authError } = await userClient.auth.getUser();
  if (authError || !authData.user) return json({ error: "Invalid session" }, 401);
  const { data: canManage, error: permissionError } = await userClient.rpc("has_codex_permission", {
    p_permission_key: "integrations.manage",
  });
  if (permissionError || canManage !== true) return json({ error: "Permission integrations.manage is required" }, 403);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  let integrationId: string | null = null;
  let checkMode = "health";
  let checkedAt = new Date().toISOString();
  try {
    let body: Record<string, unknown>;
    try {
      body = await readJsonObject(req, 8 * 1024);
    } catch (error) {
      return json({ error: error instanceof RangeError ? "Request body is too large" : "Invalid request body" }, error instanceof RangeError ? 413 : 400);
    }
    integrationId = typeof body.integration_id === "string" ? body.integration_id : null;
    if (!integrationId) return json({ error: "integration_id is required" }, 400);

    const { data: integration, error: loadError } = await admin.from("api_integrations")
      .select("id,provider_key,display_name,connection_status,secret_reference,public_config")
      .eq("id", integrationId).maybeSingle();
    if (loadError) throw loadError;
    if (!integration) return json({ error: "Integration not found" }, 404);

    const config = (integration.public_config ?? {}) as Record<string, unknown>;
    const healthUrl = typeof config.health_url === "string" ? config.health_url : "";
    const authMode = typeof config.auth_mode === "string" ? config.auth_mode : "none";
    checkMode = typeof config.check_mode === "string" ? config.check_mode : "health";
    if (!["health", "webhook"].includes(checkMode)) throw new Error("نوع اختبار التكامل غير مدعوم.");
    if (checkMode === "webhook" && body.confirm_webhook_delivery !== true) {
      return json({
        error: "Webhook delivery requires explicit confirmation",
        message: "اختبار Webhook يرسل POST حقيقيًا إلى الخدمة الخارجية؛ قد ينفذ الطرف المستقبل إجراءً فعليًا رغم علامة test.",
      }, 409);
    }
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
    if (typeof body.secret === "string" && body.secret.length > 0) {
      if (body.secret.length > 4096) return json({ error: "Secret is too long" }, 400);
      const { error: storeError } = await admin.rpc("store_codex_api_integration_secret", {
        p_integration_id: integration.id,
        p_secret: body.secret,
        p_actor_uid: authData.user.id,
      });
      if (storeError) throw new Error("Could not store the integration secret securely");
      // Use the newly supplied credential for this same test request.
      secret = body.secret;
    }

    const headers = new Headers({ "User-Agent": "CODEX-API-Integration-Check/1.0", "Accept": "application/json, */*" });
    if (authMode === "bearer" && secret) headers.set("Authorization", `Bearer ${secret}`);
    if (authMode === "api_key_header" && secret) {
      const headerName = typeof config.header_name === "string" ? config.header_name : "x-api-key";
      if (!/^[A-Za-z0-9-]{1,64}$/.test(headerName) || ["host","cookie","set-cookie","content-length","connection","origin","referer","expect","transfer-encoding","upgrade","te","trailer","keep-alive","proxy-connection","proxy-authorization"].includes(headerName.toLowerCase())) throw new Error("اسم Header غير صالح.");
      headers.set(headerName, secret);
    }
    if (authMode === "basic" && secret) {
      const encoded = btoa(String.fromCharCode(...new TextEncoder().encode(secret)));
      headers.set("Authorization", `Basic ${encoded}`);
    }

    const expectedStatus = Number.isInteger(config.expected_status) && Number(config.expected_status) >= 100 && Number(config.expected_status) <= 599
      ? Number(config.expected_status) : null;
    const started = Date.now();
    const result = await requestHealth(validated.url, validated.addresses, headers, expectedStatus, checkMode, integration);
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
    console.error("API integration check failed", { integrationId, checkMode, error });
    const safeMessage = "Integration check failed";
    if (integrationId) {
      await admin.from("api_integrations").update({
        connection_status: "error", last_checked_at: checkedAt,
        last_error: safeMessage, last_response_ms: null, last_status_code: null,
        last_result_details: { check_failed: true, check_mode: checkMode }, updated_at: checkedAt,
      }).eq("id", integrationId);
      await admin.from("api_integration_checks").insert({
        integration_id: integrationId,
        checked_at: checkedAt,
        check_mode: checkMode,
        status: "error",
        error_message: safeMessage,
        details: { check_failed: true },
      });
    }
    return json({ connected: false, status: "error", message: "تعذر إتمام اختبار التكامل. راجع إعدادات الاتصال وسجل الفحص.", checked_at: checkedAt }, 200);
  }
});
