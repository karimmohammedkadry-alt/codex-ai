import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-cron-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function isPrivateIp(ip: string): boolean {
  if (ip.includes(":")) {
    const value = ip.toLowerCase();
    return value === "::1" || value === "::" || value.startsWith("fc") ||
      value.startsWith("fd") || value.startsWith("fe80:") ||
      value.startsWith("::ffff:") || value.startsWith("2001:db8:");
  }
  const p = ip.split(".").map(Number);
  if (p.length !== 4 || p.some((v) => !Number.isInteger(v) || v < 0 || v > 255)) return true;
  return p[0] === 0 || p[0] === 10 || p[0] === 127 ||
    (p[0] === 169 && p[1] === 254) ||
    (p[0] === 172 && p[1] >= 16 && p[1] <= 31) ||
    (p[0] === 192 && p[1] === 168) ||
    (p[0] === 100 && p[1] >= 64 && p[1] <= 127) ||
    (p[0] === 198 && (p[1] === 18 || p[1] === 19)) ||
    p[0] >= 224;
}

async function validatePublicHttps(raw: string): Promise<URL> {
  const url = new URL(raw);
  if (url.protocol !== "https:" || url.username || url.password ||
      (url.port && url.port !== "443")) {
    throw new Error("Only public HTTPS targets on port 443 are allowed.");
  }
  const host = url.hostname.toLowerCase().replace(/^\[|\]$/g, "");
  if (!host.includes(".") || host === "localhost" ||
      /\.(localhost|local|internal|test|invalid|example)$/.test(host) ||
      /^\d{1,3}(\.\d{1,3}){3}$/.test(host) || host.includes(":")) {
    throw new Error("The monitor host is not an allowed public DNS hostname.");
  }
  const answers: string[] = [];
  for (const type of ["A", "AAAA"]) {
    const response = await fetch(
      `https://dns.google/resolve?name=${encodeURIComponent(host)}&type=${type}`,
      { signal: AbortSignal.timeout(4000) },
    );
    if (!response.ok) continue;
    const data = await response.json();
    for (const answer of data.Answer ?? []) {
      if (answer.type === (type === "A" ? 1 : 28)) answers.push(String(answer.data).replace(/^\[|\]$/g, ""));
    }
  }
  if (answers.length === 0 || answers.some(isPrivateIp)) {
    throw new Error("The monitor host does not resolve exclusively to public IP addresses.");
  }
  return url;
}

async function checkTarget(raw: string, expectedStatus: number | null) {
  let url = await validatePublicHttps(raw);
  const started = Date.now();
  let response: Response | null = null;
  for (let redirects = 0; redirects <= 3; redirects++) {
    response = await fetch(url, {
      method: "HEAD",
      redirect: "manual",
      signal: AbortSignal.timeout(8000),
      headers: { "User-Agent": "CODEX-Infrastructure-Monitor/1.0" },
    });
    if ([301, 302, 303, 307, 308].includes(response.status)) {
      const location = response.headers.get("location");
      await response.body?.cancel();
      if (!location || redirects === 3) throw new Error("Too many or invalid redirects.");
      url = await validatePublicHttps(new URL(location, url).toString());
      continue;
    }
    if (response.status === 405) {
      await response.body?.cancel();
      response = await fetch(url, {
        method: "GET",
        redirect: "manual",
        signal: AbortSignal.timeout(8000),
        headers: { "User-Agent": "CODEX-Infrastructure-Monitor/1.0", "Range": "bytes=0-0" },
      });
    }
    break;
  }
  const elapsed = Date.now() - started;
  const statusCode = response?.status ?? 0;
  await response?.body?.cancel();
  const up = expectedStatus !== null
    ? statusCode === expectedStatus
    : statusCode >= 200 && statusCode < 400;
  return { status: up ? "up" : "down", response_ms: elapsed, status_code: statusCode };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405, headers: { ...cors, "Content-Type": "application/json" },
    });
  }
  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anonKey || !serviceKey) {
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
    const userClient = createClient(url, anonKey, { global: { headers: { Authorization: authorization } } });
    const { data: canManage, error: permissionError } = await userClient.rpc(
      "has_codex_permission",
      { p_permission_key: "infrastructure.manage" },
    );
    if (permissionError || canManage !== true) {
      return new Response(JSON.stringify({ error: "You do not have permission to run infrastructure checks." }), {
        status: 403, headers: { ...cors, "Content-Type": "application/json" },
      });
    }
  }

  try {
    const body = await req.json().catch(() => ({}));
    let query = admin.from("infrastructure_monitors")
      .select("id,name,target_url,expected_status,is_active,interval_minutes,last_checked_at,last_status")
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
        const result = await checkTarget(monitor.target_url, monitor.expected_status);
        await admin.from("infrastructure_checks").insert({
          monitor_id: monitor.id, checked_at: checkedAt, ...result,
        });
        await admin.from("infrastructure_monitors").update({
          last_checked_at: checkedAt, last_status: result.status,
          last_response_ms: result.response_ms, last_error: null,
        }).eq("id", monitor.id);
        const shouldNotifyFailure = result.status !== "up" && monitor.last_status !== result.status;
        const shouldNotifyRecovery = result.status === "up" && ["down", "error"].includes(monitor.last_status ?? "");
        if (shouldNotifyFailure || shouldNotifyRecovery) {
          const { data: owners } = await admin.from("app_users")
            .select("firebase_uid").eq("role", "owner").eq("is_active", true);
          if (owners?.length) {
            const isFailure = shouldNotifyFailure;
            await admin.from("notifications").insert(owners.map((owner) => ({
              recipient_uid: owner.firebase_uid,
              title: isFailure ? "تنبيه: خدمة غير متاحة" : "تمت استعادة الخدمة",
              body: isFailure
                ? `${monitor.name} أصبحت ${result.status} (HTTP ${result.status_code}).`
                : `${monitor.name} عادت للعمل بشكل طبيعي.`,
              category: "infrastructure",
              related_entity_type: "infrastructure_monitor",
              related_entity_id: monitor.id,
            })));
          }
        }
        results.push({ id: monitor.id, name: monitor.name, ...result });
      } catch (error) {
        const message = String(error).slice(0, 800);
        await admin.from("infrastructure_checks").insert({
          monitor_id: monitor.id, checked_at: checkedAt, status: "error", error_message: message,
        });
        await admin.from("infrastructure_monitors").update({
          last_checked_at: checkedAt, last_status: "error", last_error: message,
        }).eq("id", monitor.id);
        if (monitor.last_status !== "error") {
          const { data: owners } = await admin.from("app_users")
            .select("firebase_uid").eq("role", "owner").eq("is_active", true);
          if (owners?.length) {
            await admin.from("notifications").insert(owners.map((owner) => ({
              recipient_uid: owner.firebase_uid,
              title: "تعذر فحص خدمة",
              body: `${monitor.name}: ${message.slice(0, 220)}`,
              category: "infrastructure",
              related_entity_type: "infrastructure_monitor",
              related_entity_id: monitor.id,
            })));
          }
        }
        results.push({ id: monitor.id, name: monitor.name, status: "error", error: message });
      }
    }
    return new Response(JSON.stringify({ checked: results.length, results }), {
      status: 200, headers: { ...cors, "Content-Type": "application/json" },
    });
  } catch (error) {
    return new Response(JSON.stringify({ error: String(error) }), {
      status: 500, headers: { ...cors, "Content-Type": "application/json" },
    });
  }
});
