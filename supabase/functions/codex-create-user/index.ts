import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const allowedOrigins = new Set([
  // Preserve the exact Production allowlist currently deployed (v4).
  'https://codex-system-three.vercel.app',
  'https://codex-system-codex-7d26.vercel.app',
  'https://codex-system-git-main-codex-7d26.vercel.app',
  // Include the current reviewed Preview origin without removing Production.
  'https://codex-system-git-codex-phase1-core-redesign-a-8301ec-codex-7d26.vercel.app',
]);
const corsHeaders = (origin: string | null) => {
  const headers = new Headers({
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Vary': 'Origin',
  });
  if (origin && allowedOrigins.has(origin)) {
    headers.set('Access-Control-Allow-Origin', origin);
  }
  return headers;
};
const json = (body: unknown, status = 200, origin: string | null = null) => {
  const headers = corsHeaders(origin);
  headers.set('Content-Type', 'application/json');
  return new Response(JSON.stringify(body), { status, headers });
};

async function isPwnedPassword(password: string): Promise<boolean> {
  const digest = await crypto.subtle.digest('SHA-1', new TextEncoder().encode(password));
  const fullHash = Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('')
    .toUpperCase();
  const prefix = fullHash.slice(0, 5);
  const suffix = fullHash.slice(5);
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 6000);
  try {
    const response = await fetch(`https://api.pwnedpasswords.com/range/${prefix}`, {
      headers: { 'Add-Padding': 'true' },
      signal: controller.signal,
    });
    if (!response.ok) throw new Error('Password screening service unavailable');
    const ranges = await response.text();
    return ranges.split(/\\r?\\n/).some((line) => {
      const [candidate, countText] = line.split(':');
      return candidate?.trim().toUpperCase() === suffix && Number(countText) > 0;
    });
  } finally {
    clearTimeout(timeout);
  }
}

Deno.serve(async (req) => {
  const origin = req.headers.get('Origin');
  if (origin && !allowedOrigins.has(origin)) {
    return json({ error: 'Origin not allowed' }, 403, null);
  }
  if (req.method === 'OPTIONS') {
    return new Response(null, { status: 204, headers: corsHeaders(origin) });
  }
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405, origin);

  const url = Deno.env.get('SUPABASE_URL')!;
  const anon = Deno.env.get('SUPABASE_ANON_KEY')!;
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const authHeader = req.headers.get('Authorization');
  if (!authHeader) return json({ error: 'Unauthorized' }, 401, origin);

  const callerClient = createClient(url, anon, { global: { headers: { Authorization: authHeader } } });
  const { data: { user: caller }, error: authError } = await callerClient.auth.getUser();
  if (authError || !caller) return json({ error: 'Unauthorized' }, 401, origin);

  const admin = createClient(url, serviceKey, { auth: { autoRefreshToken: false, persistSession: false } });
  const { data: callerRow, error: callerLookupError } = await admin
    .from('app_users').select('role,is_active').eq('firebase_uid', caller.id).maybeSingle();
  if (callerLookupError || callerRow?.role !== 'owner' || callerRow?.is_active !== true) {
    return json({ error: 'Only an active Owner can create accounts' }, 403, origin);
  }

  let input: Record<string, unknown>;
  try { input = await req.json(); } catch { return json({ error: 'Invalid JSON' }, 400, origin); }
  const username = String(input.username ?? '').trim().toLowerCase();
  const fullName = String(input.full_name ?? '').trim();
  const password = String(input.password ?? '');
  const role = String(input.role ?? 'member');
  const department = input.department ? String(input.department).trim() : null;
  const jobTitle = input.job_title ? String(input.job_title).trim() : null;

  if (!/^[a-z0-9._-]{3,40}$/.test(username)) return json({ error: 'Username must be 3-40 chars: a-z, 0-9, dot, underscore, hyphen' }, 400, origin);
  if (fullName.length < 2 || fullName.length > 100) return json({ error: 'Full name is required' }, 400, origin);
  if (password.length < 12) return json({ error: 'Password must contain at least 12 characters' }, 400, origin);
  try {
    if (await isPwnedPassword(password)) {
      return json({ error: 'This password has appeared in known data breaches. Choose a different password.' }, 400, origin);
    }
  } catch {
    return json({ error: 'Password safety screening is temporarily unavailable. Try again shortly.' }, 503, origin);
  }
  if (!['admin', 'member'].includes(role)) return json({ error: 'Only Admin or Member can be created; Owners are provisioned separately' }, 400, origin);
  if (role === 'member' && !['sales', 'marketing', 'social'].includes(department ?? '')) {
    return json({ error: 'Member department must be sales, marketing, or social' }, 400, origin);
  }
  if (role === 'admin' && department !== null) {
    return json({ error: 'Admin accounts do not use employee department profiles' }, 400, origin);
  }

  const identityEmail = `${username}@codex.invalid`;
  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email: identityEmail,
    password,
    email_confirm: true,
    user_metadata: { username, full_name: fullName },
    app_metadata: { provider: 'codex_username_password' },
  });
  if (createError || !created.user) return json({ error: createError?.message ?? 'Could not create account' }, 400, origin);

  const { error: insertError } = await admin.from('app_users').insert({
    firebase_uid: created.user.id,
    username,
    full_name: fullName,
    role,
    is_active: true,
    department,
    job_title: jobTitle,
  });
  if (insertError) {
    await admin.auth.admin.deleteUser(created.user.id);
    return json({ error: insertError.message }, 400, origin);
  }
  const { error: auditError } = await admin.from('audit_logs').insert({
    actor_uid: caller.id,
    action: 'user.created',
    entity_type: 'app_user',
    entity_id: created.user.id,
    after_data: { username, full_name: fullName, role, department, job_title: jobTitle },
  });
  if (auditError) {
    await admin.from('app_users').delete().eq('firebase_uid', created.user.id);
    await admin.auth.admin.deleteUser(created.user.id);
    return json({ error: 'Could not write the audit record; account creation was rolled back' }, 500, origin);
  }
  return json({ id: created.user.id, username, role, is_active: true }, 201, origin);
});
