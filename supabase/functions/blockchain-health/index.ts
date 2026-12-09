// Edge Function `blockchain-health`: the admin app's "Check now" button.
// Admin only. Read-only: asks the blockchain REST API for its health and returns it. Writes nothing.
// Same answer shape as `blockchain-sync` with {"check": true}:
//   { check: 'ok' | 'failed', blockchainHttpStatus, blockchain, error? }
// Secrets (already set for blockchain-sync): BLOCKCHAIN_API_URL, BLOCKCHAIN_API_KEY.

const CHAIN_TIMEOUT_MS = 25_000;
const DB_TIMEOUT_MS = 10_000;

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
  if (req.method !== 'POST' && req.method !== 'GET') return json({ error: 'use POST' }, 405);

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const chainUrl = (Deno.env.get('BLOCKCHAIN_API_URL') ?? '').replace(/\/+$/, '');
  const chainKey = Deno.env.get('BLOCKCHAIN_API_KEY') ?? '';
  if (!supabaseUrl || !serviceKey || !chainUrl || !chainKey) {
    return json({ check: 'failed', error: 'not configured: set BLOCKCHAIN_API_URL and BLOCKCHAIN_API_KEY' }, 500);
  }

  // ---- who is calling? must be a signed-in, active admin
  const token = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  if (!token) return json({ error: 'sign in required' }, 401);
  let userId = '';
  try {
    const r = await fetch(`${supabaseUrl}/auth/v1/user`, {
      headers: { apikey: serviceKey, Authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(DB_TIMEOUT_MS),
    });
    if (!r.ok) return json({ error: 'sign in required' }, 401);
    userId = (await r.json())?.id ?? '';
  } catch {
    return json({ error: 'could not verify the session' }, 502);
  }
  if (!userId) return json({ error: 'sign in required' }, 401);

  try {
    const r = await fetch(
      `${supabaseUrl}/rest/v1/users?id=eq.${encodeURIComponent(userId)}&select=role,deleted_at`,
      { headers: { apikey: serviceKey, Authorization: `Bearer ${serviceKey}` }, signal: AbortSignal.timeout(DB_TIMEOUT_MS) },
    );
    const rows = r.ok ? await r.json() : [];
    const u = Array.isArray(rows) ? rows[0] : null;
    if (!u || u.role !== 'admin' || u.deleted_at) return json({ error: 'admins only' }, 403);
  } catch {
    return json({ error: 'could not verify the role' }, 502);
  }

  // ---- ask the blockchain server for its health (read only)
  try {
    const res = await fetch(`${chainUrl}/health`, {
      method: 'GET',
      headers: { Authorization: `Bearer ${chainKey}`, 'X-Org': 'platform' },
      redirect: 'error',
      signal: AbortSignal.timeout(CHAIN_TIMEOUT_MS),
    });
    let payload: unknown = null;
    try { payload = await res.json(); } catch { /* no body */ }
    return json(
      { check: res.status === 200 ? 'ok' : 'failed', blockchainHttpStatus: res.status, blockchain: payload },
      res.status === 200 ? 200 : 502,
    );
  } catch {
    return json({ check: 'failed', error: 'the blockchain server is not reachable' }, 502);
  }
});
