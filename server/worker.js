// Cloudflare Worker: Gemini proxy + private cloud backup for Glass Calendar.
// Free-tier friendly: no accounts, no third-party services.
//
// Routes
//   POST /v1/generate   { model, body }  -> forwards to Gemini with YOUR key
//   PUT  /backup        JSON backup      -> stores it (max 2 MB)
//   GET  /backup                         -> returns it
//   DELETE /backup                       -> deletes it
//   GET  /health
//
// Security model
//   * APP_TOKEN is REQUIRED (fail closed). Sent as x-app-token.
//   * Backups are addressed by x-backup-secret (a long random secret that
//     never appears in the URL). The KV key is SHA-256("glasscal:v1:"+secret),
//     so the stored key cannot be turned back into the secret, and one
//     secret can never read another secret's backup.
//   * No CORS headers: the mobile app does not need them, browsers are refused.
//   * Rate limiting uses Cloudflare's Rate Limiting binding (RATE_LIMITER),
//     which does not consume KV writes. If it is not bound, no limit applies.
//
// Secrets / bindings (see README.md): GEMINI_API_KEY, APP_TOKEN,
// KV namespace STORE, optional RATE_LIMITER, optional ALLOWED_MODELS.

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), {
    status,
    headers: {
      'Content-Type': 'application/json',
      'Cache-Control': 'no-store',
      'X-Content-Type-Options': 'nosniff',
    },
  });

const enc = new TextEncoder();
const MODEL_RE = /^gemini-[a-z0-9.\-]+$/;
const SECRET_RE = /^[A-Za-z0-9_-]{24,64}$/;
const MAX_BACKUP_BYTES = 2 * 1024 * 1024;
const MAX_BODY_BYTES = 8 * 1024 * 1024;
// Only these top-level fields are forwarded to Gemini.
const ALLOWED_BODY_KEYS = new Set([
  'contents',
  'systemInstruction',
  'system_instruction',
  'tools',
  'toolConfig',
  'generationConfig',
  'safetySettings',
]);

async function sha256(text) {
  return new Uint8Array(await crypto.subtle.digest('SHA-256', enc.encode(text)));
}

async function sha256Hex(text) {
  return [...(await sha256(text))].map((b) => b.toString(16).padStart(2, '0')).join('');
}

// Constant-time comparison (hash both sides so lengths always match).
async function safeEqual(a, b) {
  const [ha, hb] = await Promise.all([sha256(a), sha256(b)]);
  return crypto.subtle.timingSafeEqual(ha, hb);
}

const byteLength = (s) => enc.encode(s).length;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (url.pathname === '/health') return json({ ok: true });

    // Browsers are not a supported client.
    if (request.method === 'OPTIONS') return new Response(null, { status: 204 });

    // Fail closed: a server without APP_TOKEN would be a free Gemini proxy.
    if (!env.APP_TOKEN || env.APP_TOKEN.length < 16) {
      return json({ error: 'server not configured: set APP_TOKEN (16+ chars)' }, 503);
    }
    const token = request.headers.get('x-app-token') || '';
    if (!(await safeEqual(token, env.APP_TOKEN))) {
      return json({ error: 'unauthorized' }, 401);
    }

    if (env.RATE_LIMITER) {
      const ip = request.headers.get('CF-Connecting-IP') || 'unknown';
      const { success } = await env.RATE_LIMITER.limit({ key: ip });
      if (!success) return json({ error: 'rate limit, slow down' }, 429);
    }

    // ---------------- Gemini proxy ----------------
    if (url.pathname === '/v1/generate' && request.method === 'POST') {
      if (!env.GEMINI_API_KEY) return json({ error: 'server has no GEMINI_API_KEY' }, 500);
      const declared = parseInt(request.headers.get('content-length') || '0', 10);
      if (declared > MAX_BODY_BYTES) return json({ error: 'request too large' }, 413);
      const text = await request.text();
      if (byteLength(text) > MAX_BODY_BYTES) return json({ error: 'request too large' }, 413);
      let payload;
      try {
        payload = JSON.parse(text);
      } catch (_) {
        return json({ error: 'invalid json' }, 400);
      }
      const model = payload && payload.model;
      if (typeof model !== 'string' || !MODEL_RE.test(model)) {
        return json({ error: 'invalid model' }, 400);
      }
      if (env.ALLOWED_MODELS) {
        const allowed = env.ALLOWED_MODELS.split(',').map((s) => s.trim());
        if (!allowed.includes(model)) return json({ error: 'model not allowed' }, 400);
      }
      const body = payload.body;
      if (!body || typeof body !== 'object' || Array.isArray(body)) {
        return json({ error: 'missing body' }, 400);
      }
      const clean = {};
      for (const k of Object.keys(body)) {
        if (ALLOWED_BODY_KEYS.has(k)) clean[k] = body[k];
      }
      let upstream;
      try {
        upstream = await fetch(
          `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
          {
            method: 'POST',
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': env.GEMINI_API_KEY,
            },
            body: JSON.stringify(clean),
            signal: AbortSignal.timeout(50000),
          },
        );
      } catch (_) {
        return json({ error: 'upstream timeout' }, 504);
      }
      return new Response(upstream.body, {
        status: upstream.status,
        headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
      });
    }

    // ---------------- Cloud backup ----------------
    if (url.pathname === '/backup') {
      if (!env.STORE) return json({ error: 'server has no KV namespace STORE' }, 500);
      const secret = request.headers.get('x-backup-secret') || '';
      if (!SECRET_RE.test(secret)) return json({ error: 'invalid backup secret' }, 400);
      const key = `backup:${await sha256Hex('glasscal:v1:' + secret)}`;

      if (request.method === 'PUT') {
        const declared = parseInt(request.headers.get('content-length') || '0', 10);
        if (declared > MAX_BACKUP_BYTES) return json({ error: 'backup too large' }, 413);
        const text = await request.text();
        if (byteLength(text) > MAX_BACKUP_BYTES) return json({ error: 'backup too large' }, 413);
        try {
          const j = JSON.parse(text);
          if (j.app !== 'glass_calendar' || !Number.isInteger(j.version)) {
            throw new Error('bad shape');
          }
        } catch (_) {
          return json({ error: 'not a Glass Calendar backup' }, 400);
        }
        await env.STORE.put(key, text);
        return json({ ok: true });
      }
      if (request.method === 'GET') {
        const value = await env.STORE.get(key);
        if (value === null) return json({ error: 'not found' }, 404);
        return new Response(value, {
          headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
        });
      }
      if (request.method === 'DELETE') {
        await env.STORE.delete(key);
        return json({ ok: true });
      }
    }

    return json({ error: 'not found' }, 404);
  },
};
