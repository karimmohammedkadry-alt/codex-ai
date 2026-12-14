import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { readJsonObject } from '../_shared/request.ts';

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
    input = await readJsonObject(req, 8 * 1024);
  } catch (error) {
    if (error instanceof RangeError) return json({ error: 'Request body is too large' }, 413, origin);
    return json({ error: 'Invalid request' }, 400, origin);
  }

  if (Object.keys(input).some((key) => key !== 'username' && key !== 'password') ||
      typeof input.username !== 'string' || typeof input.password !== 'string') {
    return json({ error: 'Invalid username or password' }, 400, origin);
  }

  const username = input.username.trim().toLowerCase();
  const password = input.password;
  if (!/^[a-z0-9._-]{3,40}$/.test(username) || password.length < 1 || password.length > 1024) {
    return json({ error: 'Invalid username or password' }, 400, origin);
  }

  const admin = createClient(url, serviceRoleKey, { auth: { autoRefreshToken: false, persistSession: false } });
  // Usernames are case-insensitive and may contain underscores; escape the
  // PostgREST ILIKE wildcard before using the normalized value.
  const escapedUsername = username.replaceAll('_', '\\_');
  const { data: profile, error: profileError } = await admin
    .from('app_users')
    .select('firebase_uid,is_active')
    .ilike('username', escapedUsername)
    .maybeSingle();

  // Do not let unknown or disabled usernames bypass Supabase Auth's
  // IP-based sign-in throttling. Use a reserved, non-routable identity so the
  // submitted password is never checked against another real account.
  if (profileError) {
    return json({ error: 'Authentication service unavailable' }, 503, origin);
  }
  if (!profile || profile.is_active !== true || !profile.firebase_uid) {
    const publicClient = createClient(url, anonKey, { auth: { autoRefreshToken: false, persistSession: false } });
    const { error: dummySignInError } = await publicClient.auth.signInWithPassword({
      email: 'codex-invalid-login@invalid.example',
      password,
    });
    if (dummySignInError?.status === 429) {
      return json({ error: 'Too many login attempts. Please wait and try again.' }, 429, origin);
    }
    return json({ error: 'Invalid username or password' }, 401, origin);
  }

  const { data: authUser, error: authUserError } = await admin.auth.admin.getUserById(profile.firebase_uid);
  const email = authUser?.user?.email;
  if (authUserError || !email) return json({ error: 'Invalid username or password' }, 401, origin);

  const publicClient = createClient(url, anonKey, { auth: { autoRefreshToken: false, persistSession: false } });
  const { data: signInData, error: signInError } = await publicClient.auth.signInWithPassword({ email, password });
  if (signInError?.status === 429) {
    return json({ error: 'Too many login attempts. Please wait and try again.' }, 429, origin);
  }
  if (signInError || !signInData.session || !signInData.user) {
    return json({ error: 'Invalid username or password' }, 401, origin);
  }

  return json({ user: signInData.user, session: signInData.session }, 200, origin);
});
