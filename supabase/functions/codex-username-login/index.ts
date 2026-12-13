import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const allowedOrigins = new Set([
  'https://codex-system-three.vercel.app',
  'https://codex-system-codex-7d26.vercel.app',
  'https://codex-system-git-main-codex-7d26.vercel.app',
]);
const corsHeaders = (origin: string | null) => {
  const headers = new Headers({
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Vary': 'Origin',
    'Cache-Control': 'no-store',
  });
  if (origin && allowedOrigins.has(origin)) headers.set('Access-Control-Allow-Origin', origin);
  return headers;
};
const json = (body: unknown, status = 200, origin: string | null = null) => {
  const headers = corsHeaders(origin);
  headers.set('Content-Type', 'application/json');
  return new Response(JSON.stringify(body), { status, headers });
};

async function readJsonBody(req: Request, maxBytes: number): Promise<Record<string, unknown>> {
  const contentLength = req.headers.get('Content-Length');
  if (contentLength && (!/^\\d+$/.test(contentLength) || Number(contentLength) > maxBytes)) {
    throw new RangeError('Request body is too large');
  }

  const reader = req.body?.getReader();
  if (!reader) return {};
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) {
        await reader.cancel();
        throw new RangeError('Request body is too large');
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }

  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  const parsed: unknown = JSON.parse(new TextDecoder().decode(bytes));
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new TypeError('Invalid request body');
  }
  return parsed as Record<string, unknown>;
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get('Origin');
  if (origin && !allowedOrigins.has(origin)) return json({ error: 'Origin not allowed' }, 403);
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders(origin) });
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405, origin);

  const url = Deno.env.get('SUPABASE_URL');
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !anonKey || !serviceRoleKey) return json({ error: 'Authentication service unavailable' }, 500, origin);

  let input: Record<string, unknown>;
  try {
    input = await readJsonBody(req, 8 * 1024);
  } catch (error) {
    if (error instanceof RangeError) return json({ error: 'Request body is too large' }, 413, origin);
    return json({ error: 'Invalid request' }, 400, origin);
  }

  const username = String(input.username ?? '').trim();
  const password = String(input.password ?? '');
  if (!/^[a-zA-Z0-9._-]{3,40}$/.test(username) || password.length < 1 || password.length > 1024) {
    return json({ error: 'Invalid username or password' }, 400, origin);
  }

  const admin = createClient(url, serviceRoleKey, { auth: { autoRefreshToken: false, persistSession: false } });
  const escapedUsername = username.replaceAll('_', '\\_');
  const { data: profile, error: profileError } = await admin
    .from('app_users')
    .select('firebase_uid,is_active')
    .ilike('username', escapedUsername)
    .maybeSingle();

  // Do not reveal whether a username exists or whether its account is disabled.
  if (profileError || !profile || profile.is_active !== true || !profile.firebase_uid) {
    return json({ error: 'Invalid username or password' }, 401, origin);
  }

  const { data: authUser, error: authUserError } = await admin.auth.admin.getUserById(profile.firebase_uid);
  const email = authUser?.user?.email;
  if (authUserError || !email) return json({ error: 'Invalid username or password' }, 401, origin);

  const publicClient = createClient(url, anonKey, { auth: { autoRefreshToken: false, persistSession: false } });
  const { data: signInData, error: signInError } = await publicClient.auth.signInWithPassword({ email, password });
  if (signInError || !signInData.session || !signInData.user) {
    return json({ error: 'Invalid username or password' }, 401, origin);
  }

  return json({ user: signInData.user, session: signInData.session }, 200, origin);
});
