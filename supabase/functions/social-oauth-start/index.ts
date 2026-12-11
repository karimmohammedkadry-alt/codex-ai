import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { ...cors, "Content-Type": "application/json", "Cache-Control": "no-store" },
});

function base64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}
function randomToken(size = 32): string {
  const bytes = new Uint8Array(size);
  crypto.getRandomValues(bytes);
  return base64Url(bytes);
}
async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((v) => v.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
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
  const { data: auth, error: authError } = await userClient.auth.getUser();
  if (authError || !auth.user) return json({ error: "Invalid session" }, 401);

  const { data: allowed, error: permissionError } = await userClient.rpc(
    "has_codex_permission",
    { p_permission_key: "social.manage" },
  );
  if (permissionError || allowed !== true) {
    return json({ error: "Permission social.manage is required" }, 403);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  try {
    const body = await req.json();
    const accountId = typeof body.social_account_id === "string" ? body.social_account_id : "";
    if (!accountId) return json({ error: "social_account_id is required" }, 400);

    const { data: account, error: accountError } = await userClient
      .from("social_accounts")
      .select("id,platform,handle,profile_url,connection_status")
      .eq("id", accountId)
      .maybeSingle();
    if (accountError || !account) return json({ error: "Social account not found or not accessible" }, 404);

    const provider = account.platform;
    if (!["facebook", "instagram", "tiktok"].includes(provider)) {
      return json({ error: "Only Facebook, Instagram and TikTok OAuth are supported" }, 400);
    }

    const callbackUrl = `${supabaseUrl.replace(/\/$/, "")}/functions/v1/social-oauth-callback`;
    const state = randomToken(32);
    const stateHash = await sha256(state);
    const verifier = provider === "tiktok" ? randomToken(48) : null;
    const challenge = verifier
      ? base64Url(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verifier))))
      : null;

    const expiresAt = new Date(Date.now() + 10 * 60 * 1000).toISOString();
    await admin.from("social_oauth_states").delete().lt("expires_at", new Date().toISOString());
    const { error: stateError } = await admin.from("social_oauth_states").insert({
      state_hash: stateHash,
      social_account_id: account.id,
      provider,
      owner_uid: auth.user.id,
      redirect_uri: callbackUrl,
      code_verifier: verifier,
      expires_at: expiresAt,
    });
    if (stateError) throw new Error("Could not create a secure OAuth state");

    let authorizationUrl: URL;
    let requiredScopes: string[];
    if (provider === "facebook" || provider === "instagram") {
      const appId = Deno.env.get("META_APP_ID");
      const version = Deno.env.get("META_GRAPH_API_VERSION");
      if (!appId || !version || !/^v\d+\.\d+$/.test(version)) {
        await admin.from("social_oauth_states").delete().eq("state_hash", stateHash);
        return json({
          error: "META_OAUTH_NOT_CONFIGURED",
          message: "Meta OAuth is not configured. Set META_APP_ID, META_APP_SECRET and META_GRAPH_API_VERSION in Supabase Edge Function Secrets.",
        }, 503);
      }
      requiredScopes = provider === "facebook"
        ? ["pages_show_list", "pages_read_engagement", "read_insights"]
        : ["pages_show_list", "pages_read_engagement", "instagram_basic", "instagram_manage_insights"];
      authorizationUrl = new URL(`https://www.facebook.com/${version}/dialog/oauth`);
      authorizationUrl.searchParams.set("client_id", appId);
      authorizationUrl.searchParams.set("redirect_uri", callbackUrl);
      authorizationUrl.searchParams.set("response_type", "code");
      authorizationUrl.searchParams.set("state", state);
      authorizationUrl.searchParams.set("scope", requiredScopes.join(","));
    } else {
      const clientKey = Deno.env.get("TIKTOK_CLIENT_KEY");
      if (!clientKey || !Deno.env.get("TIKTOK_CLIENT_SECRET")) {
        await admin.from("social_oauth_states").delete().eq("state_hash", stateHash);
        return json({
          error: "TIKTOK_OAUTH_NOT_CONFIGURED",
          message: "TikTok OAuth is not configured. Set TIKTOK_CLIENT_KEY and TIKTOK_CLIENT_SECRET in Supabase Edge Function Secrets.",
        }, 503);
      }
      requiredScopes = ["user.info.basic", "user.info.profile", "user.info.stats", "video.list"];
      authorizationUrl = new URL("https://www.tiktok.com/v2/auth/authorize/");
      authorizationUrl.searchParams.set("client_key", clientKey);
      authorizationUrl.searchParams.set("response_type", "code");
      authorizationUrl.searchParams.set("scope", requiredScopes.join(","));
      authorizationUrl.searchParams.set("redirect_uri", callbackUrl);
      authorizationUrl.searchParams.set("state", state);
      authorizationUrl.searchParams.set("code_challenge", challenge!);
      authorizationUrl.searchParams.set("code_challenge_method", "S256");
    }

    return json({
      authorization_url: authorizationUrl.toString(),
      provider,
      expires_at: expiresAt,
      required_scopes: requiredScopes,
      note: "OAuth state expires in 10 minutes and can be used once. Tokens are stored server-side only.",
    });
  } catch (error) {
    return json({
      error: "SOCIAL_OAUTH_START_FAILED",
      message: error instanceof Error ? error.message : "Could not start OAuth",
    }, 500);
  }
});
