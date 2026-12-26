import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const allowedOrigins = new Set([
  'https://codex-system-three.vercel.app',
  'https://codex-system-git-codex-phase1-core-redesign-a-8301ec-codex-7d26.vercel.app',
  'https://codex-system-codex-7d26.vercel.app',
  'https://codex-system-git-main-codex-7d26.vercel.app',
  'https://codex-system-git-design-d9-visual-update-cent-7e2a56-codex-7d26.vercel.app',
  'https://codex-system-o6qd3p9p6-codex-7d26.vercel.app',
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
  try { input = await req.json(); } catch { return json({ error: 'Invalid request' }, 400, origin); }

  const username = String(input.username ?? '').trim();
  const password = String(input.password ?? '');
  if (!/^[a-zA-Z0-9._-]{3,40}$/.test(username) || password.length < 1 || password.length > 1024) {
    return json({ error: 'Invalid username or password' }, 400, origin);
  }

  // Distributed limits run before username lookup so missing, disabled, and
  // valid usernames share the same throttling path. Only SHA-256 keys are stored.
  const forwardedFor = req.headers.get('cf-connecting-ip')
    ?? req.headers.get('x-real-ip')
    ?? req.headers.get('x-forwarded-for')?.split(',')[0]?.trim()
    ?? 'unknown';
  const clientIp = forwardedFor.slice(0, 128);
  // HMAC-SHA-256 prevents offline guessing of username/IP keys if the
  // rate-limit table is ever exposed. The service-role key remains server-only.
  const hmacKey = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(serviceRoleKey),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const hashKey = async (value: string) => {
    const digest = await crypto.subtle.sign('HMAC', hmacKey, new TextEncoder().encode(value));
    return [...new Uint8Array(digest)].map((v) => v.toString(16).padStart(2, '0')).join('');
  };
  const ipKey = await hashKey(`codex-login:ip:${clientIp}`);
  const usernameIpKey = await hashKey(`codex-login:user-ip:${username.toLowerCase()}:${clientIp}`);
  const admin = createClient(url, serviceRoleKey, { auth: { autoRefreshToken: false, persistSession: false } });
  const { data: ipAllowed, error: ipLimitError } = await admin.rpc('consume_codex_login_attempt', {
    p_key_hash: ipKey, p_limit: 30, p_window_seconds: 900,
  });
  const { data: userAllowed, error: userLimitError } = await admin.rpc('consume_codex_login_attempt', {
    p_key_hash: usernameIpKey, p_limit: 5, p_window_seconds: 900,
  });
  if (ipLimitError || userLimitError) {
    console.error('Login rate-limit check failed');
    return json({ error: 'Authentication service unavailable' }, 503, origin);
  }
  if (ipAllowed !== true || userAllowed !== true) {
    return json({ error: 'Too many login attempts. Try again later.' }, 429, origin);
  }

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
