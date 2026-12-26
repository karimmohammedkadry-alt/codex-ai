import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// This is a public password-login endpoint (no cookie-based credentials).
// CORS is a browser policy, not an authentication boundary; Supabase Auth
// still verifies the submitted credentials and returns a user-scoped session.
const corsHeaders = (_origin: string | null) => new Headers({
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-supabase-api-version',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Max-Age': '86400',
  'Cache-Control': 'no-store',
});
const json = (body: unknown, status = 200, origin: string | null = null) => {
  const headers = corsHeaders(origin);
  headers.set('Content-Type', 'application/json');
  return new Response(JSON.stringify(body), { status, headers });
};

Deno.serve(async (req: Request) => {
  const origin = req.headers.get('Origin');
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: corsHeaders(origin) });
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
