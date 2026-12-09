# Glass Calendar server (Cloudflare Worker)

Keeps your Gemini key off phones and stores optional private cloud backups.
Runs on the free Cloudflare plan. No accounts or third-party services.

```bash
npm i -g wrangler
wrangler login
wrangler kv namespace create STORE        # copy the id into wrangler.toml
wrangler secret put GEMINI_API_KEY        # your Google AI Studio key
wrangler secret put APP_TOKEN             # REQUIRED: 32+ random chars, e.g.  openssl rand -base64 32
wrangler deploy
```

In the app: Settings -> AI -> **Server URL** = your `https://glass-calendar-api.<you>.workers.dev`,
**App token** = the same APP_TOKEN. Leave the Gemini key empty.

## Security model
- The worker refuses every request until APP_TOKEN is set (fail closed).
- Backups are addressed by a 24+ char random secret sent in the `x-backup-secret` header
  (never in the URL). KV stores them under SHA-256 of that secret, so the secret cannot be
  recovered from storage and nobody can read another secret's backup.
- No CORS headers (browsers are refused). Only whitelisted Gemini fields are forwarded.
- Rate limit: Cloudflare Rate Limiting binding, 30 req/min per IP, no KV writes used.
- Optional `ALLOWED_MODELS` var to pin the models the proxy will call.

## Tests
`npm test` (Node 22) runs authorization, backup isolation, CORS, size-limit and proxy tests against the worker with a fake KV.

## Known limits
- APP_TOKEN is shared by all installs of YOUR app, so for a public app anyone who extracts it
  can use your Gemini quota (rate-limited per IP). It is meant for personal / small-group use.
  Before a public launch add per-user sign-in and per-user quotas.
- Backups are not end-to-end encrypted: whoever controls the Cloudflare account can read them.
- Free KV allows ~1000 writes/day: one backup upload = 1 write.
