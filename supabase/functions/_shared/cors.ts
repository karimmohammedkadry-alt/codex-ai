const allowedOrigins = new Set([
  "https://codex-system-three.vercel.app",
  "https://codex-system-git-codex-phase1-core-redesign-a-8301ec-codex-7d26.vercel.app",
  "https://codex-system-codex-7d26.vercel.app",
  "https://codex-system-git-main-codex-7d26.vercel.app",
  "https://codex-system-git-design-d9-visual-update-cent-7e2a56-codex-7d26.vercel.app",
  "https://codex-system-o6qd3p9p6-codex-7d26.vercel.app",
]);

export function isAllowedCodexOrigin(origin: string | null): boolean {
  return !origin || allowedOrigins.has(origin);
}

export function codexCorsHeaders(
  origin: string | null,
  extraHeaders: string[] = [],
): Headers {
  const allowedHeaders = [
    "authorization",
    "x-client-info",
    "apikey",
    "content-type",
    ...extraHeaders.map((header) => header.toLowerCase()),
  ];
  const headers = new Headers({
    "Access-Control-Allow-Headers": [...new Set(allowedHeaders)].join(", "),
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
    "Cache-Control": "no-store",
  });
  if (origin && allowedOrigins.has(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
  }
  return headers;
}

export async function withCodexCors(
  req: Request,
  handler: () => Promise<Response>,
  extraHeaders: string[] = [],
): Promise<Response> {
  const origin = req.headers.get("Origin");
  if (!isAllowedCodexOrigin(origin)) {
    const headers = codexCorsHeaders(null, extraHeaders);
    headers.set("Content-Type", "application/json");
    return new Response(JSON.stringify({ error: "Origin not allowed." }), {
      status: 403,
      headers,
    });
  }
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: codexCorsHeaders(origin, extraHeaders) });
  }

  const response = await handler();
  const headers = new Headers(response.headers);
  codexCorsHeaders(origin, extraHeaders).forEach((value, key) => headers.set(key, value));
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}
