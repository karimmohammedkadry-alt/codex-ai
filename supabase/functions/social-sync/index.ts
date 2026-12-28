import { withCodexCors } from "../_shared/cors.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { logSystemError } from "../_shared/system_logger.ts";

const cors = {  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...cors, "Content-Type": "application/json", "Cache-Control": "no-store" },
});

function cairoDate(value: Date): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "Africa/Cairo", year: "numeric", month: "2-digit", day: "2-digit",
  }).format(value);
}
function numberOrNull(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? Math.max(0, Math.round(value)) : null;
}
function sumKnown(values: Array<number | null>): number | null {
  const known = values.filter((value): value is number => value !== null);
  return known.length ? known.reduce((sum, value) => sum + value, 0) : null;
}
function safeMessage(error: unknown): string {
  const raw = error instanceof Error ? error.message : "Provider sync failed";
  return raw.replace(/https?:\/\/\S+/g, "[provider URL]").replace(/(access_token|refresh_token|client_secret|code_verifier)[^\s]*/gi, "[credential]").slice(0, 220);
}
async function requestJson(url: URL, init: RequestInit = {}): Promise<Record<string, any>> {
  let response: Response | null = null;
  for (let attempt = 0; attempt < 2; attempt++) {
    response = await fetch(url, { ...init, signal: AbortSignal.timeout(15000) });
    if (response.status !== 429 && response.status < 500) break;
    if (attempt === 0) await new Promise((resolve) => setTimeout(resolve, 900));
  }
  const body = await response!.json().catch(() => ({}));
  const providerError = body.error;
  const providerCode = providerError && typeof providerError === "object"
    ? String(providerError.code ?? "")
    : String(providerError ?? "");
  if (!response!.ok || body.error_description ||
      (providerError && !["ok", "0"].includes(providerCode))) {
    throw new Error("Provider API request failed");
  }
  return body;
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

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const isServiceCall = authorization === `Bearer ${serviceKey}`;
  let requester = admin;
  if (!isServiceCall) {
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
    });
    const { data: auth, error: authError } = await userClient.auth.getUser();
    if (authError || !auth.user) return json({ error: "Invalid session" }, 401);
    const { data: allowed, error: permissionError } = await userClient.rpc(
      "has_codex_permission", { p_permission_key: "social.manage" },
    );
    if (permissionError || allowed !== true) {
      return json({ error: "Permission social.manage is required" }, 403);
    }
    requester = userClient;
  }
  let accountId = "";
  let runId = "";
  try {
    const body = await req.json();
    accountId = typeof body.social_account_id === "string" ? body.social_account_id : "";
    if (!accountId) return json({ error: "social_account_id is required" }, 400);

    const { data: account, error: accountError } = await requester
      .from("social_accounts")
      .select("id,platform,display_name,handle,provider_account_id,profile_url,created_by_uid,connection_status,is_active")
      .eq("id", accountId).maybeSingle();
    if (accountError || !account) return json({ error: "Social account not found or not accessible" }, 404);
    if (account.is_active !== true) return json({ error: "This social account is inactive and cannot be synced." }, 409);
    if (!["facebook", "instagram", "tiktok"].includes(account.platform)) {
      return json({ error: "Unsupported social provider" }, 400);
    }

    const { data: connection, error: connectionError } = await admin
      .from("social_provider_connections")
      .select("provider,connection_status,token_expires_at,granted_scopes")
      .eq("social_account_id", accountId).maybeSingle();
    if (connectionError || !connection || connection.connection_status !== "connected") {
      return json({ error: "Connect this account through official OAuth before syncing." }, 409);
    }
    if (connection.provider !== account.platform) {
      return json({ error: "The stored provider connection does not match this social account." }, 409);
    }
    const tokenExpiry = connection.token_expires_at
      ? Date.parse(String(connection.token_expires_at))
      : Number.NaN;
    if (Number.isFinite(tokenExpiry) && tokenExpiry <= Date.now()) {
      const message = "The provider access token has expired. Reconnect the account through official OAuth.";
      await admin.from("social_provider_connections").update({
        connection_status: "needs_attention",
        last_sync_error: message,
        updated_at: new Date().toISOString(),
      }).eq("social_account_id", accountId);
      await admin.from("social_accounts").update({
        connection_status: "needs_attention",
        last_sync_error: message,
        updated_at: new Date().toISOString(),
      }).eq("id", accountId);
      return json({ error: message }, 409);
    }

    const requiredScopes = account.platform === "facebook"
      ? ["pages_show_list", "pages_read_engagement", "read_insights"]
      : account.platform === "instagram"
        ? ["pages_show_list", "pages_read_engagement", "instagram_basic", "instagram_manage_insights"]
        : ["user.info.basic", "user.info.profile", "user.info.stats", "video.list"];
    const grantedScopes = Array.isArray(connection.granted_scopes)
      ? connection.granted_scopes.map((scope: unknown) => String(scope))
      : [];
    const missingScopes = requiredScopes.filter((scope) => !grantedScopes.includes(scope));
    if (missingScopes.length) {
      const message = "Required read permissions are missing: " + missingScopes.join(", ");
      await admin.from("social_provider_connections").update({
        connection_status: "needs_attention",
        last_sync_error: message,
        updated_at: new Date().toISOString(),
      }).eq("social_account_id", accountId);
      await admin.from("social_accounts").update({
        connection_status: "needs_attention",
        last_sync_error: message,
        updated_at: new Date().toISOString(),
      }).eq("id", accountId);
      return json({ error: message }, 409);
    }

    const { data: tokenText, error: tokenError } = await admin.rpc(
      "get_social_provider_token", { p_social_account_id: accountId },
    );
    if (tokenError || typeof tokenText !== "string") {
      return json({ error: "Server-side provider credentials were not found." }, 409);
    }
    let credentials: Record<string, any>;
    try { credentials = JSON.parse(tokenText); } catch { return json({ error: "Stored provider credentials are invalid." }, 500); }
    if (credentials.provider !== account.platform || !credentials.access_token) {
      return json({ error: "Stored provider credentials do not match this account." }, 409);
    }

    const startedAt = new Date().toISOString();
    const { data: run, error: runError } = await admin.from("social_sync_runs").insert({
      social_account_id: accountId,
      provider: account.platform,
      status: "running",
      started_at: startedAt,
    }).select("id").single();
    if (runError || !run) throw new Error("Could not create sync history");
    runId = run.id;

    const metricDate = cairoDate(new Date());
    const counts = { accounts_updated: 0, posts_updated: 0, metrics_updated: 0 };
    const partialErrors: string[] = [];

    const upsertAccountMetrics = async (
      rows: Array<Record<string, unknown>>,
      basis: "daily_period" | "lifetime_snapshot",
    ) => {
      if (!rows.length) return;
      const normalized = rows.map((row) => ({
        social_account_id: accountId,
        metric_date: row.metric_date ?? metricDate,
        followers: row.followers ?? null,
        reach: row.reach ?? null,
        impressions: row.impressions ?? null,
        profile_visits: row.profile_visits ?? null,
        views: row.views ?? null,
        interactions: row.interactions ?? null,
        follows: row.follows ?? null,
        unfollows: row.unfollows ?? null,
        source: "platform_api",
        metrics_basis: basis,
        captured_at: new Date().toISOString(),
      }));
      const { error } = await admin.from("social_account_insights_daily")
        .upsert(normalized, { onConflict: "social_account_id,metric_date" });
      if (error) throw new Error("Could not save account insight snapshots");
      counts.metrics_updated += normalized.length;
    };

    const savePost = async (
      post: Record<string, any>,
      metrics: Record<string, number | null>,
      basis: "daily_period" | "lifetime_snapshot" = "lifetime_snapshot",
    ) => {
      const providerPostId = String(post.id ?? "");
      if (!providerPostId) return;
      const publishedAt = post.timestamp
        ? new Date(String(post.timestamp)).toISOString()
        : typeof post.create_time === "number"
          ? new Date(post.create_time * 1000).toISOString()
          : typeof post.created_time === "string"
            ? new Date(post.created_time).toISOString()
            : new Date().toISOString();
      const caption = String(post.caption ?? post.message ?? post.video_description ?? post.title ?? "");
      const contentType = account.platform === "tiktok"
        ? "video"
        : account.platform === "instagram"
          ? (String(post.media_product_type ?? "").toUpperCase() === "REELS" ? "reel" :
             String(post.media_type ?? "").toUpperCase() === "CAROUSEL_ALBUM" ? "carousel" :
             String(post.media_type ?? "").toUpperCase() === "VIDEO" ? "video" : "post")
          : (post.is_video ? "video" : "post");
      const permalink = String(post.permalink ?? post.permalink_url ?? post.share_url ?? "");
      const payload = {
        social_account_id: accountId,
        provider_post_id: providerPostId,
        provider_permalink: permalink || null,
        platform: account.platform,
        title: (String(post.title ?? "").trim() || caption.slice(0, 120) || "منشور بدون عنوان").slice(0, 180),
        caption: caption || null,
        content_type: contentType,
        status: "published",
        published_at: publishedAt,
        post_url: permalink || null,
        created_by_uid: account.created_by_uid,
      };
      const { data: saved, error: postError } = await admin.from("social_posts")
        .upsert(payload, { onConflict: "social_account_id,provider_post_id" })
        .select("id").single();
      if (postError || !saved) throw new Error("Could not save a provider post");
      counts.posts_updated++;

      const interactions = metrics.interactions ?? sumKnown([metrics.likes, metrics.comments, metrics.shares]);
      const postReach = metrics.reach;
      const engagementRate = postReach && postReach > 0 && interactions !== null
        ? Number((interactions / postReach * 100).toFixed(4))
        : null;
      const { error: metricError } = await admin.from("social_post_metrics_daily").upsert({
        social_post_id: saved.id,
        social_account_id: accountId,
        metric_date: metricDate,
        views: metrics.views,
        reach: metrics.reach,
        impressions: metrics.impressions,
        likes: metrics.likes,
        comments: metrics.comments,
        shares: metrics.shares,
        saves: metrics.saves,
        interactions,
        engagement_rate: engagementRate,
        source: "platform_api",
        metrics_basis: basis,
        captured_at: new Date().toISOString(),
      }, { onConflict: "social_post_id,metric_date" });
      if (metricError) throw new Error("Could not save post metric snapshot");
      counts.metrics_updated++;
    };

    if (account.platform === "facebook" || account.platform === "instagram") {
      const version = Deno.env.get("META_GRAPH_API_VERSION");
      if (!version || !/^v\d+\.\d+$/.test(version)) throw new Error("META_GRAPH_API_VERSION is not configured");
      const graph = async (path: string, params: Record<string, string> = {}) => {
        const url = new URL(`https://graph.facebook.com/${version}/${path.replace(/^\//, "")}`);
        for (const [key, value] of Object.entries(params)) url.searchParams.set(key, value);
        url.searchParams.set("access_token", String(credentials.access_token));
        return await requestJson(url);
      };

      const graphPaginated = async (
        path: string,
        params: Record<string, string> = {},
        maxPages = 3,
      ): Promise<{ data: Array<Record<string, any>>; has_more: boolean }> => {
        const firstUrl = new URL(`https://graph.facebook.com/${version}/${path.replace(/^\//, "")}`);
        for (const [key, value] of Object.entries(params)) firstUrl.searchParams.set(key, value);
        firstUrl.searchParams.set("access_token", String(credentials.access_token));
        const data: Array<Record<string, any>> = [];
        let nextUrl: URL | null = firstUrl;
        let pages = 0;
        while (nextUrl && pages < maxPages) {
          if (nextUrl.protocol !== "https:" || nextUrl.hostname !== "graph.facebook.com") {
            throw new Error("Meta pagination returned an unexpected host.");
          }
          const page = await requestJson(nextUrl);
          if (Array.isArray(page.data)) data.push(...page.data);
          const next = page.paging?.next;
          if (typeof next === "string" && next.trim()) {
            const candidate = new URL(next);
            if (candidate.protocol !== "https:" || candidate.hostname !== "graph.facebook.com") {
              throw new Error("Meta pagination returned an unexpected host.");
            }
            nextUrl = candidate;
          } else {
            nextUrl = null;
          }
          pages++;
        }
        return { data, has_more: nextUrl !== null };
      };

      if (account.platform === "facebook") {
        const pageId = String(credentials.page_id ?? credentials.provider_account_id ?? account.provider_account_id ?? "");
        if (!pageId) throw new Error("Facebook Page ID is missing");
        const since = Math.floor(Date.now() / 1000) - 90 * 86400;
        const until = Math.floor(Date.now() / 1000);
        try {
          const insights = await graph(`${pageId}/insights`, {
            metric: "page_impressions,page_post_engagements,page_follows,page_views_total",
            period: "day",
            since: String(since),
            until: String(until),
          });
          const byDate = new Map<string, Record<string, unknown>>();
          for (const item of insights.data ?? []) {
            for (const point of item.values ?? []) {
              if (!point.end_time) continue;
              const date = cairoDate(new Date(point.end_time));
              const row = byDate.get(date) ?? { metric_date: date };
              const value = numberOrNull(point.value);
              if (item.name === "page_impressions") row.impressions = value;
              if (item.name === "page_post_engagements") row.interactions = value;
              if (item.name === "page_follows") row.followers = value;
              if (item.name === "page_views_total") row.profile_visits = value;
              byDate.set(date, row);
            }
          }
          await upsertAccountMetrics([...byDate.values()], "daily_period");
          if (byDate.size) counts.accounts_updated++;
        } catch {
          partialErrors.push("Facebook Page Insights were unavailable for this Page or permission set.");
        }

        const postData = await graphPaginated(`${pageId}/posts`, {
          fields: "id,message,permalink_url,created_time,shares,reactions.limit(0).summary(true),comments.limit(0).summary(true)",
          limit: "100",
        });
        if (postData.has_more) partialErrors.push("Facebook returned more posts than the current three-page sync limit; remaining posts will be collected on a later sync.");
        for (const post of postData.data) {
          const likes = numberOrNull(post.reactions?.summary?.total_count);
          const comments = numberOrNull(post.comments?.summary?.total_count);
          const shares = numberOrNull(post.shares?.count);
          await savePost(post, {
            views: null, reach: null, impressions: null, likes, comments, shares, saves: null,
          });
        }
      } else {
        const igId = String(credentials.instagram_account_id ?? credentials.provider_account_id ?? account.provider_account_id ?? "");
        if (!igId) throw new Error("Instagram Professional account ID is missing");
        const since = Math.floor(Date.now() / 1000) - 90 * 86400;
        const until = Math.floor(Date.now() / 1000);
        try {
          const insights = await graph(`${igId}/insights`, {
            metric: "reach,follower_count,profile_views,total_interactions,views",
            period: "day",
            since: String(since),
            until: String(until),
          });
          const byDate = new Map<string, Record<string, unknown>>();
          for (const item of insights.data ?? []) {
            for (const point of item.values ?? []) {
              if (!point.end_time) continue;
              const date = cairoDate(new Date(point.end_time));
              const row = byDate.get(date) ?? { metric_date: date };
              const value = numberOrNull(point.value);
              if (item.name === "reach") row.reach = value;
              if (item.name === "follower_count") row.followers = value;
              if (item.name === "profile_views") row.profile_visits = value;
              if (item.name === "total_interactions") row.interactions = value;
              if (item.name === "views") row.views = value;
              byDate.set(date, row);
            }
          }
          await upsertAccountMetrics([...byDate.values()], "daily_period");
          if (byDate.size) counts.accounts_updated++;
        } catch {
          partialErrors.push("Instagram account insights were unavailable for one or more requested metrics.");
        }

        const mediaData = await graphPaginated(`${igId}/media`, {
          fields: "id,caption,media_type,media_product_type,permalink,timestamp,like_count,comments_count",
          limit: "100",
        });
        if (mediaData.has_more) partialErrors.push("Instagram returned more media than the current three-page sync limit; remaining media will be collected on a later sync.");
        for (let index = 0; index < mediaData.data.length; index += 4) {
          const batch = mediaData.data.slice(index, index + 4);
          await Promise.all(batch.map(async (media) => {
            let insights: Record<string, number | null> = {
              views: null, reach: null, impressions: null,
              likes: numberOrNull(media.like_count),
              comments: numberOrNull(media.comments_count),
              shares: null, saves: null,
            };
            try {
              const mediaInsights = await graph(`${media.id}/insights`, {
                metric: "reach,views,saved,shares,total_interactions",
              });
              for (const item of mediaInsights.data ?? []) {
                const value = numberOrNull(item.values?.[0]?.value ?? item.value);
                if (item.name === "reach") insights.reach = value;
                if (item.name === "views") insights.views = value;
                if (item.name === "saved") insights.saves = value;
                if (item.name === "shares") insights.shares = value;
                if (item.name === "total_interactions") insights.interactions = value;
              }
            } catch {
              partialErrors.push("Some Instagram media insights were not available.");
            }
            await savePost(media, insights);
          }));
        }
      }
    } else {
      const clientKey = Deno.env.get("TIKTOK_CLIENT_KEY");
      const clientSecret = Deno.env.get("TIKTOK_CLIENT_SECRET");
      if (!clientKey || !clientSecret) throw new Error("TikTok OAuth client credentials are not configured");

      if (credentials.token_expires_at &&
          new Date(String(credentials.token_expires_at)).getTime() < Date.now() + 5 * 60 * 1000) {
        if (!credentials.refresh_token) throw new Error("TikTok authorization expired; reconnect the account");
        const form = new URLSearchParams({
          client_key: clientKey,
          client_secret: clientSecret,
          grant_type: "refresh_token",
          refresh_token: String(credentials.refresh_token),
        });
        const refreshed = await requestJson(new URL("https://open.tiktokapis.com/v2/oauth/token/"), {
          method: "POST",
          headers: { "Content-Type": "application/x-www-form-urlencoded" },
          body: form,
        });
        const token = refreshed.data ?? refreshed;
        credentials = {
          ...credentials,
          access_token: token.access_token,
          refresh_token: token.refresh_token ?? credentials.refresh_token,
          token_expires_at: typeof token.expires_in === "number"
            ? new Date(Date.now() + token.expires_in * 1000).toISOString()
            : credentials.token_expires_at,
        };
        const { error: refreshStoreError } = await admin.rpc("store_social_provider_token", {
          p_social_account_id: accountId,
          p_provider: "tiktok",
          p_secret: JSON.stringify(credentials),
        });
        if (refreshStoreError) throw new Error("TikTok token refresh could not be stored securely");
      }

      const accessToken = String(credentials.access_token);
      const userUrl = new URL("https://open.tiktokapis.com/v2/user/info/");
      userUrl.searchParams.set("fields", "open_id,display_name,username,follower_count,following_count,likes_count,video_count");
      const userData = await requestJson(userUrl, {
        headers: { Authorization: `Bearer ${accessToken}` },
      });
      const user = userData.data?.user ?? {};
      const followers = numberOrNull(user.follower_count);
      await upsertAccountMetrics([{
        metric_date: metricDate,
        followers,
        reach: null,
        impressions: null,
        profile_visits: null,
        views: null,
        interactions: numberOrNull(user.likes_count),
        follows: null,
        unfollows: null,
      }], "lifetime_snapshot");
      counts.accounts_updated++;

      let cursor = 0;
      let hasMore = true;
      let pageCount = 0;
      while (hasMore && pageCount < 5) {
        const videoUrl = new URL("https://open.tiktokapis.com/v2/video/list/");
        videoUrl.searchParams.set("fields", "id,create_time,share_url,video_description,title,like_count,comment_count,share_count,view_count");
        const videoData = await requestJson(videoUrl, {
          method: "POST",
          headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({ max_count: 20, ...(cursor ? { cursor } : {}) }),
        });
        const data = videoData.data ?? {};
        for (const video of data.videos ?? data.video_list ?? []) {
          await savePost(video, {
            views: numberOrNull(video.view_count),
            reach: null,
            impressions: null,
            likes: numberOrNull(video.like_count),
            comments: numberOrNull(video.comment_count),
            shares: numberOrNull(video.share_count),
            saves: null,
          });
        }
        hasMore = data.has_more === true;
        cursor = Number(data.cursor ?? 0);
        pageCount++;
      }
      if (hasMore) partialErrors.push("TikTok returned more videos than the current five-page sync limit; remaining videos will be collected on a later sync.");
    }

    const finishedAt = new Date().toISOString();
    const status = partialErrors.length ? "partial" : "succeeded";
    const sanitizedError = partialErrors.length ? partialErrors.join(" ").slice(0, 500) : null;
    await admin.from("social_accounts").update({
      last_synced_at: finishedAt,
      last_sync_error: sanitizedError,
      updated_at: finishedAt,
    }).eq("id", accountId);
    await admin.from("social_provider_connections").update({
      last_synced_at: finishedAt,
      last_sync_error: sanitizedError,
      updated_at: finishedAt,
    }).eq("social_account_id", accountId);
    await admin.from("social_sync_runs").update({
      status,
      finished_at: finishedAt,
      accounts_updated: counts.accounts_updated,
      posts_updated: counts.posts_updated,
      metrics_updated: counts.metrics_updated,
      sanitized_error: sanitizedError,
    }).eq("id", runId);

    return json({
      success: true,
      status,
      provider: account.platform,
      captured_date: metricDate,
      counts,
      message: status === "partial"
        ? "تمت المزامنة جزئيًا. بعض المؤشرات لم توفرها المنصة أو لم تسمح بها الصلاحيات."
        : "تمت مزامنة البيانات المتاحة من المنصة.",
      warnings: partialErrors,
    });
  } catch (error) {
    logSystemError("social-sync", "sync_failed", error);
    const message = safeMessage(error);
    if (accountId) {
      const timestamp = new Date().toISOString();
      const expired = message.toLowerCase().includes("expired") ||
        message.toLowerCase().includes("authorization");
      const accountUpdate: Record<string, unknown> = {
        last_sync_error: message,
        updated_at: timestamp,
      };
      const connectionUpdate: Record<string, unknown> = {
        last_sync_error: message,
        updated_at: timestamp,
      };
      if (expired) {
        accountUpdate.connection_status = "needs_attention";
        connectionUpdate.connection_status = "needs_attention";
      }
      await admin.from("social_accounts").update(accountUpdate).eq("id", accountId);
      await admin.from("social_provider_connections").update(connectionUpdate)
        .eq("social_account_id", accountId);
    }
    if (runId) {
      await admin.from("social_sync_runs").update({
        status: "failed",
        finished_at: new Date().toISOString(),
        sanitized_error: message,
      }).eq("id", runId);
    }
    return json({ error: "SOCIAL_SYNC_FAILED", message }, 502);
  }
}));
