import { createClient } from "npm:@supabase/supabase-js@2";

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const cronSecret = req.headers.get("x-cron-secret");
  if (!supabaseUrl || !serviceKey || !cronSecret) {
    return json({ error: "Scheduled authorization required" }, 401);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authorized, error: authorizationError } = await admin.rpc(
    "verify_social_sync_cron_secret",
    { p_candidate: cronSecret },
  );
  if (authorizationError || authorized !== true) {
    return json({ error: "Invalid scheduled authorization" }, 401);
  }

  const activeAccountIds: string[] = [];
  const accountPageSize = 500;
  for (let offset = 0; ; offset += accountPageSize) {
    const { data: page, error: activeAccountsError } = await admin
      .from("social_accounts")
      .select("id")
      .eq("is_active", true)
      .order("id")
      .range(offset, offset + accountPageSize - 1);
    if (activeAccountsError) return json({ error: "Could not load active social accounts" }, 500);
    activeAccountIds.push(...(page ?? []).map((account) => String(account.id)));
    if (!page || page.length < accountPageSize) break;
  }
  if (!activeAccountIds.length) {
    return json({ success: true, processed: 0, succeeded: 0, partial: 0, failed: 0, results: [] });
  }

  // Keep each IN filter bounded and avoid Supabase's default row cap silently
  // skipping connected accounts when the workspace grows.
  const connections: Array<{ social_account_id: string; provider: string }> = [];
  for (let offset = 0; offset < activeAccountIds.length; offset += 200) {
    const accountBatch = activeAccountIds.slice(offset, offset + 200);
    const { data: rows, error } = await admin
      .from("social_provider_connections")
      .select("social_account_id,provider")
      .eq("connection_status", "connected")
      .in("social_account_id", accountBatch)
      .order("social_account_id");
    if (error) return json({ error: "Could not load connected social accounts" }, 500);
    connections.push(...(rows ?? []));
  }

  // Run a small bounded pool instead of waiting for every account serially.
  // This keeps provider requests concurrent without creating an unbounded burst.
  const results: Array<Record<string, unknown>> = [];
  const pending = [...connections];
  const concurrency = Math.min(4, pending.length);
  const syncOne = async (connection: (typeof pending)[number]) => {
    try {
      const response = await fetch(`${supabaseUrl.replace(/\/$/, "")}/functions/v1/social-sync`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${serviceKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ social_account_id: connection.social_account_id }),
        signal: AbortSignal.timeout(60000),
      });
      const result = await response.json().catch(() => ({}));
      results.push({
        social_account_id: connection.social_account_id,
        provider: connection.provider,
        status: response.ok ? (result.status ?? "succeeded") : "failed",
        message: response.ok ? (result.message ?? "Sync complete") : "Sync failed",
      });
    } catch {
      results.push({
        social_account_id: connection.social_account_id,
        provider: connection.provider,
        status: "failed",
        message: "Sync request failed; check the individual sync history.",
      });
    }
  };
  await Promise.all(Array.from({ length: concurrency }, async () => {
    while (pending.length > 0) {
      const connection = pending.shift();
      if (connection) await syncOne(connection);
    }
  }));

  const succeeded = results.filter((r) => r.status === "succeeded").length;
  const partial = results.filter((r) => r.status === "partial").length;
  const failed = results.filter((r) => r.status === "failed").length;
  return json({
    success: failed === 0 && partial === 0,
    processed: results.length,
    succeeded,
    partial,
    failed,
    results,
  }, failed > 0 ? 500 : partial > 0 ? 207 : 200);
});
