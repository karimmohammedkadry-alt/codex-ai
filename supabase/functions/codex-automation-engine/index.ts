import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...corsHeaders, "Content-Type": "application/json" },
});

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = req.headers.get("Authorization");
  if (!url || !anonKey || !serviceKey || !authorization) return json({ error: "Missing server configuration or authorization" }, 500);

  const token = authorization.replace(/^Bearer\s+/i, "");
  const userClient = createClient(url, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await userClient.auth.getUser(token);
  if (authError || !authData.user) return json({ error: "Authentication required" }, 401);

  const { data: canManage, error: permissionError } = await userClient.rpc("has_codex_permission", {
    p_permission_key: "automation.manage",
  });
  if (permissionError || canManage !== true) return json({ error: "Owner permission automation.manage is required" }, 403);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  let requestedLimit = 20;
  const body = await req.json().catch(() => ({}));
  if (Number.isInteger(body?.limit)) requestedLimit = body.limit;
  const limit = Math.max(1, Math.min(50, requestedLimit));

  const { data: queued, error: queueError } = await admin.from("automation_runs")
    .select("id,rule_id,trigger_event,event_payload")
    .eq("status", "queued").order("started_at", { ascending: true }).limit(limit);
  if (queueError) return json({ error: "Could not load automation queue", detail: queueError.message }, 500);

  const summary = { claimed: 0, succeeded: 0, failed: 0, skipped: 0, results: [] as unknown[] };
  for (const candidate of queued ?? []) {
    const { data: run, error: claimError } = await admin.from("automation_runs")
      .update({ status: "running", error_message: null, completed_at: null })
      .eq("id", candidate.id).eq("status", "queued")
      .select("id,rule_id,trigger_event,event_payload").maybeSingle();
    if (claimError || !run) continue;
    summary.claimed++;

    try {
      const { data: rule, error: ruleError } = await admin.from("automation_rules")
        .select("id,name,created_by_uid,is_active,trigger_event,conditions,actions")
        .eq("id", run.rule_id).maybeSingle();
      if (ruleError) throw new Error(ruleError.message);
      if (!rule || !rule.is_active || rule.trigger_event !== run.trigger_event) {
        await admin.from("automation_runs").update({
          status: "skipped",
          result: { reason: "Rule is missing, inactive, or no longer matches the event" },
          completed_at: new Date().toISOString(),
        }).eq("id", run.id);
        summary.skipped++;
        continue;
      }

      const conditions = rule.conditions ?? {};
      if (typeof conditions !== "object" || Array.isArray(conditions) || Object.keys(conditions).length > 0) {
        throw new Error("Conditions are not supported by this engine version");
      }
      const actions = Array.isArray(rule.actions) ? rule.actions : [];
      if (actions.length < 1 || actions.length > 5) throw new Error("A rule must contain between 1 and 5 actions");

      const payload = (run.event_payload ?? {}) as Record<string, unknown>;
      const actionResults: unknown[] = [];
      for (const action of actions) {
        if (!action || typeof action !== "object" || typeof action.type !== "string") throw new Error("Invalid action configuration");

        if (action.type === "notify_owner" || action.type === "notify_user") {
          let recipients: string[] = [];
          if (action.type === "notify_owner") {
            const { data, error } = await admin.from("app_users").select("firebase_uid").eq("role", "owner").eq("is_active", true);
            if (error) throw new Error(error.message);
            recipients = (data ?? []).map((u) => u.firebase_uid as string);
          } else {
            const recipient = typeof payload.actor_uid === "string" && payload.actor_uid ? payload.actor_uid : rule.created_by_uid;
            const { data, error } = await admin.from("app_users").select("firebase_uid")
              .eq("firebase_uid", recipient).eq("is_active", true).maybeSingle();
            if (error) throw new Error(error.message);
            if (data?.firebase_uid) recipients = [data.firebase_uid as string];
          }
          if (!recipients.length) {
            actionResults.push({ type: action.type, status: "skipped", reason: "No active recipient" });
            continue;
          }
          const title = typeof action.title === "string" && action.title.trim() ? action.title.trim() : rule.name;
          const message = typeof action.body === "string" && action.body.trim()
            ? action.body.trim()
            : `حدث تلقائي: ${String(payload.entity_title ?? run.trigger_event)}`;
          const { error } = await admin.from("notifications").insert(recipients.map((recipient_uid) => ({
            recipient_uid, title, body: message, category: "automation",
            related_entity_type: typeof payload.entity_type === "string" ? payload.entity_type : null,
            related_entity_id: typeof payload.entity_id === "string" ? payload.entity_id : null,
          })));
          if (error) throw new Error(error.message);
          actionResults.push({ type: action.type, status: "succeeded", recipients: recipients.length });
          continue;
        }

        if (action.type === "create_task") {
          const title = typeof action.title === "string" && action.title.trim()
            ? action.title.trim()
            : `متابعة: ${String(payload.entity_title ?? rule.name)}`;
          const actorUid = typeof payload.actor_uid === "string" && payload.actor_uid ? payload.actor_uid : rule.created_by_uid;
          const task = {
            title,
            description: typeof action.description === "string" ? action.description : null,
            status: "todo",
            priority: ["low", "medium", "high", "urgent"].includes(action.priority) ? action.priority : "medium",
            assigned_to_uid: typeof payload.assigned_to_uid === "string" ? payload.assigned_to_uid : null,
            created_by_uid: actorUid,
            client_id: typeof payload.client_id === "string" ? payload.client_id : null,
            project_id: typeof payload.project_id === "string" ? payload.project_id : null,
            automation_generated: true,
            automation_run_id: run.id,
          };
          const { data, error } = await admin.from("tasks").insert(task).select("id,title").single();
          if (error) throw new Error(error.message);
          actionResults.push({ type: action.type, status: "succeeded", task_id: data.id, title: data.title });
          continue;
        }
        throw new Error(`Unsupported action type: ${action.type}`);
      }

      const { error: finishError } = await admin.from("automation_runs").update({
        status: "succeeded", result: { actions: actionResults }, completed_at: new Date().toISOString(),
      }).eq("id", run.id);
      if (finishError) throw new Error(finishError.message);
      summary.succeeded++;
      summary.results.push({ run_id: run.id, status: "succeeded", actions: actionResults });
    } catch (error) {
      const message = error instanceof Error ? error.message : "Unknown automation error";
      await admin.from("automation_runs").update({
        status: "failed", error_message: message.slice(0, 2000), completed_at: new Date().toISOString(),
      }).eq("id", run.id);
      summary.failed++;
      summary.results.push({ run_id: run.id, status: "failed", error: message });
    }
  }
  return json(summary);
});
