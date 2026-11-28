import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
});

function cairoDateParts(date: Date): { year: number; month: number; day: number } {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Africa/Cairo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(date);
  const value = (type: string) => Number(parts.find((part) => part.type === type)?.value);
  return { year: value('year'), month: value('month'), day: value('day') };
}

function isoDate(parts: { year: number; month: number; day: number }): string {
  return [
    String(parts.year).padStart(4, '0'),
    String(parts.month).padStart(2, '0'),
    String(parts.day).padStart(2, '0'),
  ].join('-');
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405);

  const url = Deno.env.get('SUPABASE_URL');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !serviceKey) return json({ error: 'Server configuration is incomplete' }, 500);

  // This endpoint is scheduler-only. A user access token is never accepted.
  if (req.headers.get('Authorization') !== 'Bearer ' + serviceKey) {
    return json({ error: 'Unauthorized' }, 401);
  }

  const today = cairoDateParts(new Date());
  const todayUtc = new Date(Date.UTC(today.year, today.month - 1, today.day));
  const yesterday = new Date(todayUtc);
  yesterday.setUTCDate(yesterday.getUTCDate() - 1);
  let workDate = yesterday.toISOString().slice(0, 10);

  try {
    const input = await req.json();
    if (input && typeof input.work_date === 'string') {
      if (!/^\d{4}-\d{2}-\d{2}$/.test(input.work_date)) {
        return json({ error: 'work_date must use YYYY-MM-DD' }, 400);
      }
      const parsed = new Date(input.work_date + 'T00:00:00Z');
      if (!Number.isFinite(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== input.work_date) {
        return json({ error: 'work_date is invalid' }, 400);
      }
      if (input.work_date >= isoDate(today)) {
        return json({ error: 'Only completed Cairo dates can be processed' }, 400);
      }
      workDate = input.work_date;
    }
  } catch {
    // Empty body is expected for the daily scheduled invocation.
  }

  const admin = createClient(url, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const { data, error } = await admin.rpc('hr_emit_workday_deficit_notifications', {
    p_work_date: workDate,
  });
  if (error) {
    return json({ error: 'HR deficit notification dispatch failed', details: error.message, work_date: workDate }, 500);
  }
  return json({ ok: true, work_date: workDate, notifications_created: data ?? 0 });
});
