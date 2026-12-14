import { createClient } from "npm:@supabase/supabase-js@2";
import { readJsonObject } from "../_shared/request.ts";
import { pinnedHttpsRequest } from "../_shared/pinned_https.ts";
import { isPublicIpAddress } from "../_shared/public_ip.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-cron-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};


async function validatePublicHttps(raw: string): Promise<{ url: URL; host: string; addresses: string[] }> {
  const url = new URL(raw);
  if (url.protocol !== "https:" || url.username || url.password || (url.port && url.port !== "443")) throw new Error("Only public HTTPS targets on port 443 are allowed.");
  const host = url.hostname.toLowerCase().replace(/^\[|\]$/g, "");
  if (!host.includes(".") || host === "localhost" || /\.(localhost|local|internal|test|invalid|example)$/.test(host) || /^\d{1,3}(\.\d{1,3}){3}$/.test(host) || host.includes(":")) throw new Error("The monitor host is not an allowed public DNS hostname.");
  const answers: string[] = [];
  for (const type of ["A", "AAAA"]) {
    const response = await fetch(`https://dns.google/resolve?name=${encodeURIComponent(host)}&type=${type}`, { signal: AbortSignal.timeout(4000) });
    if (!response.ok) throw new Error("Public DNS resolution failed.");
    const dnsText = await response.text();
    if (dnsText.length > 64 * 1024) throw new Error("Public DNS response exceeded the allowed size.");
    const data = JSON.parse(dnsText);
    if (data.Status !== 0 || data.TC === true || !Array.isArray(data.Answer ?? [])) throw new Error("Public DNS resolution was incomplete or unsuccessful.");
    if ((data.Answer ?? []).length > 64) throw new Error("Public DNS returned too many records.");
    for (const answer of data.Answer ?? []) if (answer.type === (type === "A" ? 1 : 28)) answers.push(String(answer.data).replace(/^\[|\]$/g, ""));
  }
  if (answers.length === 0 || answers.some((address) => !isPublicIpAddress(address))) throw new Error("The monitor host does not resolve exclusively to public IP addresses.");
  return { url, host, addresses: [...new Set(answers)] };
}

async function getDomainRegistration(host: string) {
  try {
    const response = await fetch(`https://rdap.org/domain/${encodeURIComponent(host)}`, { signal: AbortSignal.timeout(6000), headers: { "Accept": "application/rdap+json, application/json" } });
    if (!response.ok) return { status: "unknown", http_status: response.status };
    const data = await response.json();
    const expirations = (data.events ?? []).filter((event: any) => ["expiration", "registration expiration"].includes(String(event.eventAction).toLowerCase())).map((event: any) => Date.parse(event.eventDate)).filter((value: number) => Number.isFinite(value));
    if (!expirations.length) return { status: "unknown", source: "RDAP", reason: "No expiration event returned" };
    const expiresAt = new Date(Math.min(...expirations)).toISOString();
    const daysRemaining = Math.ceil((Date.parse(expiresAt) - Date.now()) / 86400000);
    return { status: "known", source: "RDAP", expires_at: expiresAt, days_remaining: daysRemaining };
  } catch (error) {
    console.error("RDAP lookup failed", error);
    return { status: "unknown", source: "RDAP", reason: "Lookup unavailable" };
  }
}

async function getCertificateTransparency(host: string) {
  try {
    const response = await fetch(`https://crt.sh/?q=${encodeURIComponent(host)}&output=json`, { signal: AbortSignal.timeout(8000), headers: { "Accept": "application/json" } });
    if (!response.ok) return { status: "unknown", source: "crt.sh", http_status: response.status };
    const raw = await response.text();
    if (raw.length > 1500000) return { status: "unknown", source: "crt.sh", reason: "Response exceeded size limit", advisory_only: true };
    const records = JSON.parse(raw);
    if (!Array.isArray(records) || records.length === 0) return { status: "unknown", source: "crt.sh", reason: "No certificate records found", advisory_only: true };
    const expirations = records.map((record: any) => Date.parse(record.not_after)).filter((value: number) => Number.isFinite(value));
    if (!expirations.length) return { status: "unknown", source: "crt.sh", reason: "No valid expiry dates returned", advisory_only: true };
    const expiresAt = new Date(Math.max(...expirations)).toISOString();
    const daysRemaining = Math.ceil((Date.parse(expiresAt) - Date.now()) / 86400000);
    return { status: "known", source: "Certificate Transparency (crt.sh)", expires_at: expiresAt, days_remaining: daysRemaining, records_found: records.length, advisory_only: true };
  } catch (error) {
    console.error("Certificate transparency lookup failed", error);
    return { status: "unknown", source: "crt.sh", reason: "Lookup unavailable", advisory_only: true };
  }
}

async function checkTarget(raw: string, expectedStatus: number | null, monitorType: string) {
  let validated = await validatePublicHttps(raw);
  let url = validated.url, host = validated.host, addresses = validated.addresses;
  const started = Date.now();
  if (monitorType === "domain") {
    const registration = await getDomainRegistration(host);
    const details = { monitor_type: monitorType, host, resolved_addresses: addresses, domain_registration: registration, domain_warning: registration.status === "known" && registration.days_remaining <= 30 };
    return { status: "up", response_ms: Date.now() - started, status_code: null, details };
  }
  let certificate: any = null, registration: any = null;
  if (monitorType === "ssl") [registration, certificate] = await Promise.all([getDomainRegistration(host), getCertificateTransparency(host)]);
  let statusCode = 0;
  for (let redirects = 0; redirects <= 3; redirects++) {
    const response = await pinnedHttpsRequest({
      url, addresses, method: "HEAD",
      headers: new Headers({ "User-Agent": "CODEX-Infrastructure-Monitor/1.0" }),
      timeoutMs: 8000,
    });
    statusCode = response.status;
    if ([301,302,303,307,308].includes(statusCode)) {
      if (!response.location || redirects === 3) throw new Error("Too many or invalid redirects.");
      validated = await validatePublicHttps(new URL(response.location, url).toString());
      url = validated.url; host = validated.host; addresses = validated.addresses; continue;
    }
    break;
  }
  const elapsed = Date.now() - started;
  const up = expectedStatus !== null ? statusCode === expectedStatus : statusCode >= 200 && statusCode < 400;
  const details: Record<string, unknown> = { monitor_type: monitorType, host, resolved_addresses: addresses };
  if (monitorType === "ssl") {
    details.domain_registration = registration; details.certificate_transparency = certificate;
    details.domain_warning = registration?.status === "known" && registration.days_remaining <= 30;
    details.ssl_warning = certificate?.status === "known" && certificate.days_remaining <= 14;
    details.ssl_expiry_source_is_advisory = true;
  }
  return { status: up ? "up" : "down", response_ms: elapsed, status_code: statusCode, details };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405, headers: { ...cors, "Content-Type": "application/json" },
    });
  }
  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceKey) {
    return new Response(JSON.stringify({ error: "Server configuration is incomplete." }), {
      status: 500, headers: { ...cors, "Content-Type": "application/json" },
    });
  }
  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  let isScheduled = false;
  const cronSecret = req.headers.get("x-cron-secret");
  if (cronSecret) {
    const { data: validCronSecret, error: cronError } = await admin.rpc(
      "verify_codex_infrastructure_cron_secret",
      { p_secret: cronSecret },
    );
    isScheduled = !cronError && validCronSecret === true;
  }
  if (!isScheduled) {
    const authorization = req.headers.get("Authorization");
    if (!authorization?.startsWith("Bearer ")) {
      return new Response(JSON.stringify({ error: "Authentication required." }), {
        status: 401, headers: { ...cors, "Content-Type": "application/json" },
      });
    }
    const token = authorization.slice("Bearer ".length);
    const { data: authData, error: authError } = await admin.auth.getUser(token);
    if (authError || !authData.user) {
      return new Response(JSON.stringify({ error: "Invalid session." }), {
        status: 401, headers: { ...cors, "Content-Type": "application/json" },
      });
    }

    const actorUid = authData.user.id;
    const { data: account, error: accountError } = await admin
      .from("app_users")
      .select("role,is_active")
      .eq("firebase_uid", actorUid)
      .maybeSingle();
    if (accountError) {
      console.error("Infrastructure account lookup failed", accountError);
      return new Response(JSON.stringify({ error: "Unable to verify account permissions." }), {
        status: 503, headers: { ...cors, "Content-Type": "application/json" },
      });
    }
    if (!account || account.is_active !== true) {
      return new Response(JSON.stringify({ error: "You do not have permission to run infrastructure checks." }), {
        status: 403, headers: { ...cors, "Content-Type": "application/json" },
      });
    }

    // Match private.has_codex_permission: Owner is always allowed; otherwise
    // an explicit per-user override takes precedence over the role default.
    let canManage = account.role === "owner";
    if (!canManage) {
      const { data: override, error: overrideError } = await admin
        .from("user_permission_overrides")
        .select("is_allowed")
        .eq("firebase_uid", actorUid)
        .eq("permission_key", "infrastructure.manage")
        .maybeSingle();
      if (overrideError) {
        console.error("Infrastructure permission override lookup failed", overrideError);
        return new Response(JSON.stringify({ error: "Unable to verify account permissions." }), {
          status: 503, headers: { ...cors, "Content-Type": "application/json" },
        });
      }

      if (override) {
        canManage = override.is_allowed === true;
      } else {
        const { data: rolePermission, error: rolePermissionError } = await admin
          .from("role_permissions")
          .select("is_allowed")
          .eq("role_key", account.role)
          .eq("permission_key", "infrastructure.manage")
          .maybeSingle();
        if (rolePermissionError) {
          console.error("Infrastructure role permission lookup failed", rolePermissionError);
          return new Response(JSON.stringify({ error: "Unable to verify account permissions." }), {
            status: 503, headers: { ...cors, "Content-Type": "application/json" },
          });
        }
        canManage = rolePermission?.is_allowed === true;
      }
    }

    if (!canManage) {
      return new Response(JSON.stringify({ error: "You do not have permission to run infrastructure checks." }), {
        status: 403, headers: { ...cors, "Content-Type": "application/json" },
      });
    }
  }

  try {
    let body: Record<string, unknown>;
    try {
      body = await readJsonObject(req, 2 * 1024);
    } catch (error) {
      return new Response(JSON.stringify({ error: error instanceof RangeError ? "Request body is too large" : "Invalid request body" }), {
        status: error instanceof RangeError ? 413 : 400,
        headers: { ...cors, "Content-Type": "application/json" },
      });
    }
    let query = admin.from("infrastructure_monitors")
      .select("id,name,monitor_type,target_url,expected_status,is_active,interval_minutes,last_checked_at,last_status,last_details")
      .eq("is_active", true)
      .limit(200);
    if (typeof body.monitor_id === "string") query = query.eq("id", body.monitor_id);
    const { data: loadedMonitors, error } = await query;
    if (error) throw error;
    const now = Date.now();
    const monitors = (loadedMonitors ?? []).filter((monitor) => {
      if (typeof body.monitor_id === "string") return true;
      if (body.scheduled !== true) return true;
      const last = monitor.last_checked_at ? new Date(monitor.last_checked_at).getTime() : 0;
      const intervalMs = Math.max(1, Number(monitor.interval_minutes) || 5) * 60_000;
      return now - last >= intervalMs;
    }).slice(0, 20);
    const results = [];
    for (const monitor of monitors) {
      const checkedAt = new Date().toISOString();
      try {
        const result = await checkTarget(monitor.target_url, monitor.expected_status, monitor.monitor_type);
        await admin.from("infrastructure_checks").insert({
          monitor_id: monitor.id, checked_at: checkedAt, ...result,
        });
        await admin.from("infrastructure_monitors").update({
          last_checked_at: checkedAt, last_status: result.status,
          last_response_ms: result.response_ms, last_error: null, last_details: result.details,
        }).eq("id", monitor.id);
        const details = result.details as Record<string, any>;
        const previousDetails = (monitor.last_details ?? {}) as Record<string, any>;
        const shouldNotifyFailure = result.status !== "up" && monitor.last_status !== result.status;
        const shouldNotifyRecovery = result.status === "up" && ["down", "error"].includes(monitor.last_status ?? "");
        const shouldNotifyDomainWarning = details.domain_warning === true && previousDetails.domain_warning !== true;
        const shouldNotifySslWarning = details.ssl_warning === true && previousDetails.ssl_warning !== true;
        if (shouldNotifyFailure || shouldNotifyRecovery || shouldNotifyDomainWarning || shouldNotifySslWarning) {
          const { data: owners } = await admin.from("app_users")
            .select("firebase_uid").eq("role", "owner").eq("is_active", true);
          if (owners?.length) {
            const isFailure = shouldNotifyFailure;
            await admin.from("notifications").insert(owners.map((owner) => ({
              recipient_uid: owner.firebase_uid,
              title: isFailure ? "تنبيه: خدمة غير متاحة"
                : shouldNotifySslWarning ? "تنبيه: شهادة SSL تقترب من الانتهاء"
                : shouldNotifyDomainWarning ? "تنبيه: الدومين يقترب من الانتهاء"
                : "تمت استعادة الخدمة",
              body: isFailure
                ? `${monitor.name} أصبحت ${result.status} (HTTP ${result.status_code}).`
                : shouldNotifySslWarning
                  ? `${monitor.name}: سجل شهادة في Certificate Transparency يشير إلى انتهاء خلال ${details.certificate_transparency?.days_remaining} يومًا. هذا مؤشر إرشادي وليس قراءة مباشرة للشهادة الحالية.`
                  : shouldNotifyDomainWarning
                    ? `${monitor.name}: تاريخ انتهاء تسجيل الدومين ${details.domain_registration?.expires_at}.`
                    : `${monitor.name} عادت للعمل بشكل طبيعي.`,
              category: "infrastructure",
              related_entity_type: "infrastructure_monitor",
              related_entity_id: monitor.id,
            })));
          }
        }
        results.push({ id: monitor.id, name: monitor.name, ...result });
      } catch (error) {
        console.error("Infrastructure monitor check failed", { monitorId: monitor.id, error });
        const safeMessage = "تعذر فحص الخدمة. راجع سجل الخادم للتفاصيل.";
        await admin.from("infrastructure_checks").insert({
          monitor_id: monitor.id, checked_at: checkedAt, status: "error", error_message: "Infrastructure check failed", details: { monitor_type: monitor.monitor_type, check_error: true },
        });
        await admin.from("infrastructure_monitors").update({
          last_checked_at: checkedAt, last_status: "error", last_error: "Infrastructure check failed", last_details: { monitor_type: monitor.monitor_type, check_error: true },
        }).eq("id", monitor.id);
        if (monitor.last_status !== "error") {
          const { data: owners } = await admin.from("app_users")
            .select("firebase_uid").eq("role", "owner").eq("is_active", true);
          if (owners?.length) {
            await admin.from("notifications").insert(owners.map((owner) => ({
              recipient_uid: owner.firebase_uid,
              title: "تعذر فحص خدمة",
              body: `${monitor.name}: ${safeMessage}`,
              category: "infrastructure",
              related_entity_type: "infrastructure_monitor",
              related_entity_id: monitor.id,
            })));
          }
        }
        results.push({ id: monitor.id, name: monitor.name, status: "error", error: safeMessage });
      }
    }
    return new Response(JSON.stringify({ checked: results.length, results }), {
      status: 200, headers: { ...cors, "Content-Type": "application/json" },
    });
  } catch (error) {
    console.error("check-infrastructure failed", error);
    return new Response(JSON.stringify({ error: "تعذر إكمال فحص البنية التحتية. راجع سجل النظام وحاول مرة أخرى." }), {
      status: 500, headers: { ...cors, "Content-Type": "application/json", "Cache-Control": "no-store" },
    });
  }
});
