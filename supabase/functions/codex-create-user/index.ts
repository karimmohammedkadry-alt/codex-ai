import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { readJsonObject } from '../_shared/request.ts';

const allowedOrigins = new Set([
  'https://codex-system-three.vercel.app',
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

async function recordProvisioningReconciliation(
  admin: ReturnType<typeof createClient>,
  actorUid: string,
  userId: string,
  stage: 'profile_insert_failed' | 'audit_insert_failed',
  cleanup: { profileRemoved: boolean; authUserRemoved: boolean },
): Promise<void> {
  try {
    const { error } = await admin.from('audit_logs').insert({
      actor_uid: actorUid,
      action: 'user.provisioning.reconciliation_required',
      entity_type: 'app_user',
      entity_id: userId,
      after_data: {
        stage,
        profile_removed: cleanup.profileRemoved,
        auth_user_removed: cleanup.authUserRemoved,
        reconciliation_required: true,
      },
    });
    if (error) {
      console.error('Could not persist account reconciliation marker', {
        userId,
        stage,
        profileRemoved: cleanup.profileRemoved,
        authUserRemoved: cleanup.authUserRemoved,
      });
    }
  } catch {
    console.error('Could not persist account reconciliation marker', {
      userId,
      stage,
      profileRemoved: cleanup.profileRemoved,
      authUserRemoved: cleanup.authUserRemoved,
    });
  }
}

async function rollbackCreatedAccount(
  admin: ReturnType<typeof createClient>,
  userId: string,
  removeProfile: boolean,
): Promise<{ profileRemoved: boolean; authUserRemoved: boolean }> {
  let profileRemoved = !removeProfile;
  let authUserRemoved = false;

  if (removeProfile) {
    const { error } = await admin.from('app_users').delete().eq('firebase_uid', userId);
    profileRemoved = !error;
    if (error) {
      console.error('Account rollback could not remove app_users profile', {
        userId,
        error: error.message,
      });
    }
  }

  const { error: authDeleteError } = await admin.auth.admin.deleteUser(userId);
  authUserRemoved = !authDeleteError;
  if (authDeleteError) {
    console.error('Account rollback could not remove Auth user', {
      userId,
      profileRemoved,
      error: authDeleteError.message,
    });
  }

  return { profileRemoved, authUserRemoved };
}

Deno.serve(async (req) => {
  const origin = req.headers.get('Origin');
  if (origin && !allowedOrigins.has(origin)) {
    return json({ error: 'Origin not allowed' }, 403, null);
  }
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders(origin) });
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
  try {
    input = await readJsonObject(req, 8 * 1024);
  } catch (error) {
    return json({ error: error instanceof RangeError ? 'Request body is too large' : 'Invalid JSON' }, error instanceof RangeError ? 413 : 400, origin);
  }
  const allowedFields = new Set(['username', 'full_name', 'password', 'role', 'department', 'job_title']);
  if (Object.keys(input).some((key) => !allowedFields.has(key))) {
    return json({ error: 'Unexpected account fields were supplied' }, 400, origin);
  }
  const isString = (value: unknown): value is string => typeof value === 'string';
  if (!isString(input.username) || !isString(input.full_name) || !isString(input.password) ||
      (input.role !== undefined && !isString(input.role)) ||
      (input.department !== undefined && input.department !== null && !isString(input.department)) ||
      (input.job_title !== undefined && input.job_title !== null && !isString(input.job_title))) {
    return json({ error: 'Invalid account data' }, 400, origin);
  }

  const username = input.username.trim().toLowerCase();
  const fullName = input.full_name.trim();
  const password = input.password;
  const role = input.role === undefined ? 'member' : input.role;
  const department = typeof input.department === 'string' ? input.department.trim() || null : null;
  const jobTitle = typeof input.job_title === 'string' ? input.job_title.trim() || null : null;

  if (!/^[a-z0-9._-]{3,40}$/.test(username)) return json({ error: 'Username must be 3-40 chars: a-z, 0-9, dot, underscore, hyphen' }, 400, origin);
  if (fullName.length < 2 || fullName.length > 100) return json({ error: 'Full name must contain 2-100 characters' }, 400, origin);
  if (password.length < 10 || password.length > 1024) return json({ error: 'Password must contain 10-1024 characters' }, 400, origin);
  if (department !== null && department.length > 80) return json({ error: 'Department must not exceed 80 characters' }, 400, origin);
  if (jobTitle !== null && jobTitle.length > 100) return json({ error: 'Job title must not exceed 100 characters' }, 400, origin);
  if (!['admin', 'member'].includes(role)) return json({ error: 'Only Admin or Member can be created; Owners are provisioned separately' }, 400, origin);

  const identityEmail = `${username}@codex.invalid`;
  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email: identityEmail,
    password,
    email_confirm: true,
    user_metadata: { username, full_name: fullName },
    app_metadata: { provider: 'codex_username_password' },
  });
  if (createError || !created.user) return json({ error: 'تعذر إنشاء الحساب. راجع البيانات وحاول مرة أخرى.' }, 400, origin);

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
    const cleanup = await rollbackCreatedAccount(admin, created.user.id, false);
    if (!cleanup.authUserRemoved) {
      console.error('Account creation left an Auth user requiring reconciliation', {
        userId: created.user.id,
        stage: 'profile_insert_failed',
      });
      await recordProvisioningReconciliation(
        admin, caller.id, created.user.id, 'profile_insert_failed', cleanup,
      );
    }
    return json({ error: 'تعذر حفظ بيانات الحساب. لم يكتمل إنشاء الحساب.' }, 400, origin);
  }
  const { error: auditError } = await admin.from('audit_logs').insert({
    actor_uid: caller.id,
    action: 'user.created',
    entity_type: 'app_user',
    entity_id: created.user.id,
    after_data: { username, full_name: fullName, role, department, job_title: jobTitle },
  });
  if (auditError) {
    const cleanup = await rollbackCreatedAccount(admin, created.user.id, true);
    if (!cleanup.profileRemoved || !cleanup.authUserRemoved) {
      console.error('Account creation rollback incomplete; manual reconciliation required', {
        userId: created.user.id,
        stage: 'audit_insert_failed',
        profileRemoved: cleanup.profileRemoved,
        authUserRemoved: cleanup.authUserRemoved,
      });
      await recordProvisioningReconciliation(
        admin, caller.id, created.user.id, 'audit_insert_failed', cleanup,
      );
    }
    return json({ error: 'تعذر إكمال تسجيل العملية. جارٍ التحقق من حالة الحساب.' }, 500, origin);
  }
  return json({ id: created.user.id, username, role, is_active: true }, 201, origin);
});
