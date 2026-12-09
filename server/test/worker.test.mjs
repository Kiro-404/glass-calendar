import { test, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import nodeCrypto from 'node:crypto';
import worker from '../worker.js';

// Cloudflare's runtime has crypto.subtle.timingSafeEqual; Node does not.
if (!crypto.subtle.timingSafeEqual) {
  crypto.subtle.timingSafeEqual = (a, b) =>
    nodeCrypto.timingSafeEqual(Buffer.from(a), Buffer.from(b));
}

class FakeKV {
  constructor() { this.m = new Map(); }
  async get(k) { return this.m.has(k) ? this.m.get(k) : null; }
  async put(k, v) { this.m.set(k, v); }
  async delete(k) { this.m.delete(k); }
}

const TOKEN = 'app-token-0123456789-abcdef';
const SECRET_A = 'A'.repeat(24) + 'aaaa';
const SECRET_B = 'B'.repeat(24) + 'bbbb';
const GOOD = JSON.stringify({ app: 'glass_calendar', version: 1, events: [] });

const mkEnv = (over = {}) => ({
  APP_TOKEN: TOKEN,
  GEMINI_API_KEY: 'SERVER-SIDE-GEMINI-KEY',
  STORE: new FakeKV(),
  ...over,
});

const call = (env, method, path, { token = TOKEN, secret, body, headers = {} } = {}) =>
  worker.fetch(
    new Request('https://x.test' + path, {
      method,
      body,
      headers: {
        ...(token === null ? {} : { 'x-app-token': token }),
        ...(secret ? { 'x-backup-secret': secret } : {}),
        ...headers,
      },
    }),
    env,
  );

const realFetch = globalThis.fetch;
afterEach(() => { globalThis.fetch = realFetch; });

test('health is public and leaks nothing', async () => {
  const r = await call(mkEnv(), 'GET', '/health', { token: null });
  assert.equal(r.status, 200);
  assert.deepEqual(await r.json(), { ok: true });
});

test('fails closed when APP_TOKEN is missing or weak', async () => {
  for (const env of [mkEnv({ APP_TOKEN: undefined }), mkEnv({ APP_TOKEN: 'short' })]) {
    const r = await call(env, 'GET', '/backup', { token: 'short', secret: SECRET_A });
    assert.equal(r.status, 503);
  }
});

test('requests without a valid app token are rejected on every route', async () => {
  const env = mkEnv();
  for (const [m, path, extra] of [
    ['GET', '/backup', { secret: SECRET_A }],
    ['PUT', '/backup', { secret: SECRET_A, body: GOOD }],
    ['DELETE', '/backup', { secret: SECRET_A }],
    ['POST', '/v1/generate', { body: '{}' }],
  ]) {
    for (const token of [null, '', 'wrong-token-wrong-token']) {
      const r = await call(env, m, path, { ...extra, token });
      assert.equal(r.status, 401, `${m} ${path} token=${token}`);
    }
  }
  assert.equal(env.STORE.m.size, 0, 'nothing may be written by unauthorised calls');
});

test('backup secret must be well-formed (no guessable/short codes)', async () => {
  const env = mkEnv();
  for (const secret of ['short', 'has spaces in it 1234567890123', 'x'.repeat(100)]) {
    const r = await call(env, 'GET', '/backup', { secret });
    assert.equal(r.status, 400);
  }
  const none = await call(env, 'GET', '/backup', {});
  assert.equal(none.status, 400);
});

test('one backup secret can never read, replace or delete another backup', async () => {
  const env = mkEnv();
  assert.equal((await call(env, 'PUT', '/backup', { secret: SECRET_A, body: GOOD })).status, 200);

  // B sees nothing of A's
  assert.equal((await call(env, 'GET', '/backup', { secret: SECRET_B })).status, 404);

  // B writes its own; A's is untouched
  const bBody = JSON.stringify({ app: 'glass_calendar', version: 1, notes: [{ id: 1 }] });
  assert.equal((await call(env, 'PUT', '/backup', { secret: SECRET_B, body: bBody })).status, 200);
  const a = await call(env, 'GET', '/backup', { secret: SECRET_A });
  assert.equal(await a.text(), GOOD);

  // B deleting "its" backup does not delete A's
  assert.equal((await call(env, 'DELETE', '/backup', { secret: SECRET_B })).status, 200);
  assert.equal((await call(env, 'GET', '/backup', { secret: SECRET_A })).status, 200);
});

test('the stored key is a hash: the secret is not recoverable from KV', async () => {
  const env = mkEnv();
  await call(env, 'PUT', '/backup', { secret: SECRET_A, body: GOOD });
  const keys = [...env.STORE.m.keys()];
  assert.equal(keys.length, 1);
  assert.match(keys[0], /^backup:[0-9a-f]{64}$/);
  assert.ok(!keys[0].includes(SECRET_A));
});

test('backup size and shape limits', async () => {
  const env = mkEnv();
  const big = JSON.stringify({ app: 'glass_calendar', version: 1, pad: 'x'.repeat(2 * 1024 * 1024) });
  assert.equal((await call(env, 'PUT', '/backup', { secret: SECRET_A, body: big })).status, 413);
  for (const body of ['not json', '{"app":"other","version":1}', '{"app":"glass_calendar","version":"1"}']) {
    assert.equal((await call(env, 'PUT', '/backup', { secret: SECRET_A, body })).status, 400, body);
  }
  assert.equal(env.STORE.m.size, 0);
});

test('no CORS: browsers get no permissive headers', async () => {
  const env = mkEnv();
  const pre = await call(env, 'OPTIONS', '/backup', { token: null, headers: { Origin: 'https://evil.test' } });
  assert.equal(pre.status, 204);
  for (const r of [pre, await call(env, 'GET', '/health', { token: null }),
                   await call(env, 'GET', '/backup', { secret: SECRET_A })]) {
    assert.equal(r.headers.get('access-control-allow-origin'), null);
  }
});

test('rate limiter binding is enforced when present', async () => {
  const env = mkEnv({ RATE_LIMITER: { limit: async () => ({ success: false }) } });
  const r = await call(env, 'GET', '/backup', { secret: SECRET_A });
  assert.equal(r.status, 429);
});

test('Gemini proxy: validates model, strips unknown fields, never exposes the key', async () => {
  const env = mkEnv();
  let seen;
  globalThis.fetch = async (url, init) => {
    seen = { url: String(url), init };
    return new Response(JSON.stringify({ candidates: [] }), { status: 200 });
  };
  const bad = await call(env, 'POST', '/v1/generate', { body: JSON.stringify({ model: '../../etc', body: {} }) });
  assert.equal(bad.status, 400);
  assert.equal(seen, undefined, 'must not call upstream for an invalid model');

  const ok = await call(env, 'POST', '/v1/generate', {
    body: JSON.stringify({
      model: 'gemini-3.8-flash',
      body: { contents: [], cachedContent: 'x', evil: 1 },
    }),
  });
  assert.equal(ok.status, 200);
  assert.match(seen.url, /models\/gemini-3\.8-flash:generateContent$/);
  assert.equal(seen.init.headers['x-goog-api-key'], 'SERVER-SIDE-GEMINI-KEY');
  const forwarded = JSON.parse(seen.init.body);
  assert.deepEqual(Object.keys(forwarded), ['contents']);
  assert.ok(!(await ok.text()).includes('SERVER-SIDE-GEMINI-KEY'));
});

test('ALLOWED_MODELS restricts the proxy', async () => {
  const env = mkEnv({ ALLOWED_MODELS: 'gemini-3.8-flash' });
  globalThis.fetch = async () => new Response('{}');
  const r = await call(env, 'POST', '/v1/generate', {
    body: JSON.stringify({ model: 'gemini-9-ultra', body: { contents: [] } }),
  });
  assert.equal(r.status, 400);
});

test('error responses do not echo secrets', async () => {
  const env = mkEnv();
  const r = await call(env, 'GET', '/backup', { secret: 'bad secret' });
  const text = await r.text();
  assert.ok(!text.includes(TOKEN));
  assert.ok(!text.includes('SERVER-SIDE-GEMINI-KEY'));
});
