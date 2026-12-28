import { createClient } from "npm:@supabase/supabase-js@2";

function html(message: string, success = false, status = 200): Response {
  const escapeMap: Record<string, string> = {
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;",
  };
  const safe = message.replace(/[&<>"]/g, (char) => escapeMap[char] ?? char);
  return new Response(`<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <title>CODEX Social Connection</title>
    <body style="margin:0;background:#f4f6fa;font-family:Arial,sans-serif;color:#15233b;display:grid;min-height:100vh;place-items:center">
    <main style="max-width:520px;margin:24px;padding:32px;background:white;border-radius:18px;box-shadow:0 12px 40px #15233b18">
    <div style="font-size:14px;font-weight:700;color:#2563eb">CODEX SOCIAL INTELLIGENCE</div>
    <h2>${success ? "تم ربط الحساب" : "تعذر إكمال الربط"}</h2>
    <p style="line-height:1.8">${safe}</p>
    <p style="font-size:13px;color:#64748b">ارجع إلى CODEX وحدّث صفحة الحساب لمراجعة حالة الاتصال.</p>
    </main></body></html>`, {
    status,
    headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" },
  });
}

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((v) => v.toString(16).padStart(2, "0")).join("");
}

async function readJson(response: Response): Promise<Record<string, any>> {
  const body = await response.json().catch(() => ({}));
  const providerError = body.error;
  const providerErrorCode = providerError && typeof providerError === "object"
    ? String(providerError.code ?? "")
    : String(providerError ?? "");
  if (!response.ok || body.error_description ||
      (providerError && providerErrorCode !== "ok")) {
    throw new Error("Provider authorization or token exchange failed");
  }
  return body;
}

function normalizedHandle(value: unknown): string {
  return String(value ?? "").trim().replace(/^@/, "").toLowerCase();
}

Deno.serve(async (req: Request) => {
  if (req.method !== "GET") return html("طريقة الطلب غير مدعومة.", false, 405);
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceKey) return html("إعدادات الخادم غير مكتملة.", false, 500);

  const requestUrl = new URL(req.url);
  const state = requestUrl.searchParams.get("state") ?? "";
  const code = requestUrl.searchParams.get("code") ?? "";
  const providerError = requestUrl.searchParams.get("error");
  if (!state || state.length > 256) return html("طلب الربط غير صالح أو انتهت صلاحيته.", false, 400);

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const stateHash = await sha256(state);
  const now = new Date().toISOString();
  const { data: oauthState, error: stateError } = await admin
    .from("social_oauth_states")
    .update({ consumed_at: now })
    .eq("state_hash", stateHash)
    .is("consumed_at", null)
    .gt("expires_at", now)
    .select("social_account_id,provider,owner_uid,redirect_uri,code_verifier")
    .maybeSingle();

  if (stateError || !oauthState) {
    return html("رابط الأمان غير صالح أو انتهت صلاحيته. ارجع إلى CODEX وابدأ عملية الربط من جديد.", false, 400);
  }

  const accountId = oauthState.social_account_id as string;
  const provider = oauthState.provider as string;

  // Revalidate the initiating CODEX user after the OAuth round-trip and before
  // exchanging or persisting provider credentials. Permission may have changed
  // while the user was at the provider consent screen.
  const { data: ownerStillAuthorized, error: ownerAuthorizationError } = await admin.rpc(
    "is_codex_user_authorized",
    {
      p_firebase_uid: String(oauthState.owner_uid ?? ""),
      p_permission_key: "social.manage",
    },
  );
  if (ownerAuthorizationError || ownerStillAuthorized !== true) {
    return html("تم إلغاء صلاحية ربط الحساب أو تعطيل المستخدم الذي بدأ العملية. ابدأ الربط من جديد بعد مراجعة صلاحيات الحساب.", false, 403);
  }
  const fail = async (message: string, status = 400) => {
    await admin.from("social_accounts").update({
      connection_status: "needs_attention",
      last_sync_error: message,
      updated_at: new Date().toISOString(),
    }).eq("id", accountId);
    await admin.from("social_provider_connections").upsert({
      social_account_id: accountId,
      provider,
      connection_status: "needs_attention",
      last_sync_error: message,
      updated_at: new Date().toISOString(),
    }, { onConflict: "social_account_id" });
    return html(message, false, status);
  };

  if (providerError || !code) {
    return await fail("تم إلغاء التفويض أو رفضت المنصة الصلاحيات المطلوبة.");
  }

  try {
    const { data: account, error: accountError } = await admin
      .from("social_accounts")
      .select("id,platform,handle,provider_account_id,is_active")
      .eq("id", accountId)
      .maybeSingle();
    if (accountError || !account || account.platform !== provider || account.is_active !== true) {
      return await fail("تعذر مطابقة الحساب المطلوب مع المنصة.");
    }

    let tokenPayload: Record<string, unknown>;
    let providerAccountId = "";
    let displayName = "";
    let handle = "";
    let grantedScopes: string[] = [];
    let expiresAt: string | null = null;

    if (provider === "facebook" || provider === "instagram") {
      const appId = Deno.env.get("META_APP_ID");
      const appSecret = Deno.env.get("META_APP_SECRET");
      const version = Deno.env.get("META_GRAPH_API_VERSION");
      if (!appId || !appSecret || !version || !/^v\d+\.\d+$/.test(version)) {
        return await fail("إعدادات Meta OAuth غير مكتملة في Supabase Secrets.", 503);
      }

      const tokenUrl = new URL(`https://graph.facebook.com/${version}/oauth/access_token`);
      tokenUrl.searchParams.set("client_id", appId);
      tokenUrl.searchParams.set("client_secret", appSecret);
      tokenUrl.searchParams.set("redirect_uri", oauthState.redirect_uri);
      tokenUrl.searchParams.set("code", code);
      const shortToken = await readJson(await fetch(tokenUrl, { signal: AbortSignal.timeout(12000) }));
      const exchangeUrl = new URL(`https://graph.facebook.com/${version}/oauth/access_token`);
      exchangeUrl.searchParams.set("grant_type", "fb_exchange_token");
      exchangeUrl.searchParams.set("client_id", appId);
      exchangeUrl.searchParams.set("client_secret", appSecret);
      exchangeUrl.searchParams.set("fb_exchange_token", String(shortToken.access_token));
      const longToken = await readJson(await fetch(exchangeUrl, { signal: AbortSignal.timeout(12000) }));
      const userAccessToken = String(longToken.access_token ?? shortToken.access_token);

      // Read the permissions actually granted by the account owner. A successful
      // token exchange alone does not prove that the read scopes CODEX needs exist.
      const permissionsUrl = new URL(`https://graph.facebook.com/${version}/me/permissions`);
      permissionsUrl.searchParams.set("access_token", userAccessToken);
      const permissionData = await readJson(await fetch(permissionsUrl, { signal: AbortSignal.timeout(12000) }));
      const permissionRows = Array.isArray(permissionData.data) ? permissionData.data : [];
      grantedScopes = permissionRows
        .filter((item: Record<string, unknown>) => item.status === "granted")
        .map((item: Record<string, unknown>) => String(item.permission ?? ""))
        .filter((value: string) => value.length > 0);
      const requiredScopes = provider === "facebook"
        ? ["pages_show_list", "pages_read_engagement", "read_insights"]
        : ["pages_show_list", "pages_read_engagement", "instagram_basic", "instagram_manage_insights"];
      const missingScopes = requiredScopes.filter((scope) => !grantedScopes.includes(scope));
      if (missingScopes.length) {
        return await fail(`لم تمنح المنصة كل صلاحيات القراءة المطلوبة. الصلاحيات الناقصة: ${missingScopes.join(", ")}.`);
      }

      const pagesUrl = new URL(`https://graph.facebook.com/${version}/me/accounts`);
      pagesUrl.searchParams.set("fields", "id,name,username,access_token,instagram_business_account{id,username}");
      pagesUrl.searchParams.set("access_token", userAccessToken);
      const pageData = await readJson(await fetch(pagesUrl, { signal: AbortSignal.timeout(12000) }));
      const pages = Array.isArray(pageData.data) ? pageData.data : [];
      const targetHandle = normalizedHandle(account.handle);
      let selectedPage: Record<string, any> | undefined;
      let selectedInstagram: Record<string, any> | undefined;

      for (const page of pages) {
        const pageMatches = (account.provider_account_id && String(page.id) === account.provider_account_id) ||
          (targetHandle && (
            normalizedHandle(page.username) === targetHandle ||
            normalizedHandle(page.name) === targetHandle ||
            String(page.id) === targetHandle
          ));
        const ig = page.instagram_business_account && typeof page.instagram_business_account === "object"
          ? page.instagram_business_account : null;
        const instagramMatches = ig && (
          (account.provider_account_id && String(ig.id) === account.provider_account_id) ||
          (targetHandle && normalizedHandle(ig.username) === targetHandle)
        );
        if (provider === "facebook" && pageMatches) selectedPage = page;
        if (provider === "instagram" && instagramMatches) {
          selectedPage = page;
          selectedInstagram = ig;
        }
      }

      if (!selectedPage) {
        return await fail(provider === "instagram"
          ? "لم يتم العثور على حساب Instagram Professional المطابق ضمن صفحات Meta المصرح بها. تأكد من ربط Instagram بصفحة Facebook ومن نوع الحساب والصلاحيات."
          : "لم يتم العثور على صفحة Facebook المطابقة ضمن الصفحات التي وافقت على ربطها.");
      }

      providerAccountId = provider === "instagram"
        ? String(selectedInstagram?.id ?? "")
        : String(selectedPage.id);
      displayName = provider === "instagram"
        ? String(selectedInstagram?.username ?? selectedPage.name ?? account.handle ?? "Instagram")
        : String(selectedPage.name ?? account.handle ?? "Facebook");
      handle = provider === "instagram"
        ? String(selectedInstagram?.username ?? account.handle ?? "")
        : String(selectedPage.username ?? account.handle ?? "");
      const pageAccessToken = String(selectedPage.access_token ?? "");
      if (!providerAccountId || !pageAccessToken) {
        return await fail("لم تُرجع Meta بيانات الحساب أو Page Access Token المطلوبة.");
      }

      expiresAt = typeof longToken.expires_in === "number"
        ? new Date(Date.now() + longToken.expires_in * 1000).toISOString()
        : null;
      tokenPayload = {
        provider,
        access_token: pageAccessToken,
        user_access_token: userAccessToken,
        provider_account_id: providerAccountId,
        page_id: String(selectedPage.id),
        instagram_account_id: selectedInstagram?.id ?? null,
        token_type: "page_access_token",
        token_expires_at: expiresAt,
      };
    } else if (provider === "tiktok") {
      const clientKey = Deno.env.get("TIKTOK_CLIENT_KEY");
      const clientSecret = Deno.env.get("TIKTOK_CLIENT_SECRET");
      if (!clientKey || !clientSecret || !oauthState.code_verifier) {
        return await fail("إعدادات TikTok OAuth غير مكتملة في Supabase Secrets.", 503);
      }

      const form = new URLSearchParams({
        client_key: clientKey,
        client_secret: clientSecret,
        code,
        grant_type: "authorization_code",
        redirect_uri: oauthState.redirect_uri,
        code_verifier: oauthState.code_verifier,
      });
      const tokenResponse = await fetch("https://open.tiktokapis.com/v2/oauth/token/", {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: form,
        signal: AbortSignal.timeout(12000),
      });
      const tokenData = await readJson(tokenResponse);
      const token = tokenData.data && typeof tokenData.data === "object" ? tokenData.data : tokenData;
      const accessToken = String(token.access_token ?? "");
      if (!accessToken) return await fail("لم تُرجع TikTok رمز وصول صالحًا.");

      const userUrl = new URL("https://open.tiktokapis.com/v2/user/info/");
      userUrl.searchParams.set("fields", "open_id,display_name,username,avatar_url,follower_count,following_count,likes_count,video_count");
      const userResponse = await fetch(userUrl, {
        headers: { Authorization: `Bearer ${accessToken}` },
        signal: AbortSignal.timeout(12000),
      });
      const userData = await readJson(userResponse);
      const user = userData.data?.user ?? userData.user ?? {};
      providerAccountId = String(user.open_id ?? token.open_id ?? "");
      handle = String(user.username ?? "");
      displayName = String(user.display_name ?? handle ?? "TikTok");
      const expectedHandle = normalizedHandle(account.handle);
      if (!providerAccountId || (expectedHandle && normalizedHandle(handle) !== expectedHandle)) {
        return await fail("حساب TikTok الذي تمت الموافقة عليه لا يطابق الرابط المضاف في CODEX.");
      }
      grantedScopes = typeof token.scope === "string"
        ? token.scope.split(/[,,\\s]+/).map((s: string) => s.trim()).filter(Boolean)
        : [];
      const requiredScopes = ["user.info.basic", "user.info.profile", "user.info.stats", "video.list"];
      const missingScopes = requiredScopes.filter((scope) => !grantedScopes.includes(scope));
      if (missingScopes.length) {
        return await fail(`لم تمنح TikTok كل صلاحيات القراءة المطلوبة. الصلاحيات الناقصة: ${missingScopes.join(", ")}.`);
      }
      expiresAt = typeof token.expires_in === "number"
        ? new Date(Date.now() + token.expires_in * 1000).toISOString()
        : null;
      tokenPayload = {
        provider,
        access_token: accessToken,
        refresh_token: token.refresh_token ?? null,
        provider_account_id: providerAccountId,
        token_type: token.token_type ?? "Bearer",
        token_expires_at: expiresAt,
        refresh_expires_in: token.refresh_expires_in ?? null,
      };
    } else {
      return await fail("المنصة غير مدعومة.", 400);
    }

    const { error: storeError } = await admin.rpc("store_social_provider_token", {
      p_social_account_id: accountId,
      p_provider: provider,
      p_secret: JSON.stringify(tokenPayload),
    });
    if (storeError) throw new Error("تعذر حفظ بيانات الربط في المخزن السري.");

    const connectedAt = new Date().toISOString();
    const { error: connectionError } = await admin.from("social_provider_connections").upsert({
      social_account_id: accountId,
      provider,
      provider_account_id: providerAccountId,
      connection_status: "connected",
      granted_scopes: grantedScopes,
      token_expires_at: expiresAt,
      connected_at: connectedAt,
      last_sync_error: null,
      updated_at: connectedAt,
    }, { onConflict: "social_account_id" });
    if (connectionError) throw new Error("تم التفويض لكن تعذر تحديث حالة الاتصال.");

    const { error: accountUpdateError } = await admin.from("social_accounts").update({
      provider_account_id: providerAccountId,
      display_name: displayName,
      handle,
      connection_status: "oauth_connected",
      last_sync_error: null,
      updated_at: connectedAt,
    }).eq("id", accountId);
    if (accountUpdateError) throw new Error("تم التفويض لكن تعذر تحديث سجل الحساب.");

    return html(`تم ربط ${provider === "facebook" ? "Facebook" : provider === "instagram" ? "Instagram" : "TikTok"} بنجاح. ارجع إلى CODEX لتحديث الحساب وبدء المزامنة.`, true);
  } catch (error) {
    console.error("Social OAuth callback failed", error instanceof Error ? error.message : "unknown");
    return await fail("تعذر إكمال الربط مع المنصة. راجع إعدادات التطبيق والصلاحيات ثم أعد المحاولة.", 502);
  }
});
