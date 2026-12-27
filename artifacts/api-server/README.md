# Beckify API (`api.beckify.com`)

Express vision + review service.

**Production path:** [Fly.io](https://fly.io) (`artifacts/api-server/fly.toml`). Vercel config is kept for rollback but is no longer the intended host for `api.beckify.com`.

Registered POST routes (must be present after every production deploy):

- `/api/analyze-nameplate`
- `/api/analyze-panel`
- `/api/analyze-tdr`
- `/api/review-calculation`
- `/api/translate`
- `/api/speak`
- `POST /api/rooms`, `POST /api/rooms/:code/join`, `GET /api/rooms/:code/events`, `POST /api/rooms/:code/messages`, `POST /api/rooms/:code/leave` — Crew Talk device linking
- `POST /api/share` and `GET /api/share/:token` — hosted Voltage Drop or Conduit Fill snapshot (HMAC token, no database)

`GET /api/healthz` returns `status: "ok"` plus that route list.

GitHub Pages (`https://beckify.com`) cannot accept these POSTs (`405`). Clients must use `https://api.beckify.com`.

### `POST /api/translate`

Text translation for the Toolbox **Spanish Translator** tool. Omitting languages stays **English → Spanish** (`sourceLanguage` defaults to `en`, `targetLanguage` defaults to `es`). Optional `voiceMode`: `jobsite` or `clean`.

- **en → es** (default): Jobsite is rough banter (short attention seeds lean oye/mira/espérate); Clean is polished. Body: `{ "text": "…", "sourceLanguage": "en", "targetLanguage": "es", "voiceMode": "jobsite" }`. Success `targetLanguage` is `es`.
- **es → en**: spoken Spanish (including Cuban / Florida LatAm / jobsite) into English. Jobsite English is blunt and matches the energy without adding hate speech. Clean English is clear and does not amplify cussing. Body: `{ "text": "…", "sourceLanguage": "es", "targetLanguage": "en", "voiceMode": "jobsite" }`. `es-US` / `en-US` are accepted. Success `targetLanguage` is `en` and `dialect` is `english_jobsite` or `english_clean` (no geographic branding).

Same JSON shape either way: `translation`, `dialect`, `notes`, `voiceMode`, `sourceText`, `sourceLanguage`, `targetLanguage`. Uses `OPENAI_API_KEY` (optional `TRANSLATE_MODEL`, defaults to `REVIEW_MODEL` or `gpt-4o-mini`). Empty body → **400**. Any other pair (for example `fr`, or Spanish → Spanish) → **400**.

### `POST /api/speak`

Short text → OpenAI neural TTS audio (`audio/mpeg` by default, or `audio/wav`). Body: `{ "text": "…", "voice": "onyx", "format": "mp3", "language": "es" }`. `language` defaults to **es** (Spanish delivery). Pass `"language": "en"` (or `en-*`) for California English on **echo** (Clean is warm, Jobsite is louder — same character, not Deep South). `voiceMode` `deepSouth` (or `deep-south`) speaks English on **ballad** with its own instructions and does not rewrite the words. Omitted or Spanish tags keep Spanish instructions: Jobsite **onyx** is a gravelly Cuban / South American tradesman; Clean **nova** stays polished. Defaults: model **gpt-4o-mini-tts** (override with `TTS_MODEL=tts-1` for cheaper clips without instructions). Caps input at **500** characters for every voice (over → **413**). Crew Talk characters use allowlisted ElevenLabs voice ids on model `eleven_v4` (shipped builds may still send `eleven_v3`; the server upgrades it) (the **default** provider; key in `ELEVENLABS_API_KEY`, never sent to the app). Server-side Bodie/Junie voice settings and Sloane's seed apply; client voice knobs are ignored. The character may also be named with `crew` (e.g. `bodieHale`) or `crew:<key>`. Unknown crew or ElevenLabs-shaped ids → **400** `Unknown voice.` before any provider call. A free, self-hosted Kokoro-82M engine (`voice-engine/`, see `docs/crew-voice-engine.md`) is in the code but **off by default** after a listening test: it needs `CREW_VOICE_PROVIDER=kokoro`, `VOICE_ENGINE_LOCAL=1`, and the `voice-runtime` Docker target. Translator presets stay on OpenAI unless `TRANSLATOR_VOICE_PROVIDER=kokoro` (English and Spanish only). Empty body → **400**. Used by Spanish Translator loud playback and Crew Talk; Apple AVSpeech remains the on-device fallback for the translator (Spanish voice for es, English voice for en).

### Crew Talk rooms (`/api/rooms`)

Device linking for Crew Talk **Conversation**: two people, two languages (`en` or `es`), text only. Rooms live in server memory and nothing is stored.

- `POST /api/rooms` `{ "language": "en" }` → `201 { code, pid }`. `code` is six characters (no 0/O/1/I). `pid` is that person's secret; the app keeps it in memory.
- `POST /api/rooms/:code/join` `{ "language": "es" }` → `{ pid, partnerLanguage }`. **404** unknown code, **409** room full or both people picked the same language.
- `GET /api/rooms/:code/events?pid=…` → Server-Sent Events. One `data: {json}` line per event: `ready`, `peer`, `message`, `closed`. A `: ping` comment every 15 s keeps proxies open. Reconnecting with the same `pid` replaces the old stream, and up to 20 messages missed while offline are delivered on reconnect.
- `POST /api/rooms/:code/messages` `{ "pid": "…", "text": "…" }` → **202** `{ id, delivered }`. 500 characters max, 20 per 10 s per person. The sender posts its own words. The receiving app translates and speaks them with the character that person picked, so this route never calls a provider.
- `POST /api/rooms/:code/leave` `{ "pid": "…" }` → **204**.

Limits: 300 rooms, 12 room creates and 40 join attempts per 15 min per IP, 4 open streams per IP, idle rooms drop after 30 min, and a participant who never reconnects drops after 2 min. The `pid` query parameter is stripped from request logs.

**Run one machine.** Rooms are in process memory, so a second machine would split a pair across two processes. Keep `fly scale count 1 -a beckify-api` (check with `fly status -a beckify-api`). While a stream is open Fly keeps the machine running. Vercel serverless cannot hold these streams, so rooms are Fly-only.

### `POST /api/share` and `GET /api/share/:token`

Creates and reads a hosted Voltage Drop or Conduit Fill snapshot. The token is HMAC-SHA256 over the JSON payload using `SHARE_HMAC_SECRET` (at least 16 characters). Fly scale-to-zero does not drop existing links because nothing is stored in memory or on a volume. `POST` body: `{ "tool": "voltage-drop" | "conduit-fill", "contractor": "…", "fields": [{ "label": "…", "value": "…" }] }`. Success: `{ "url": "https://beckify.com/share/…", "tool", "title" }`. Missing secret → **503**. Bad payload → **400**. Bad or tampered token → **404**. Create is capped at 20 per 15 minutes per IP; reads at 120. No API key in the client. This does not meter translate, speak, or the vision routes.

## Local

```bash
pnpm --filter @workspace/api-server run typecheck
pnpm --filter @workspace/api-server run smoke
PORT=5000 pnpm --filter @workspace/api-server run dev
```

`smoke` starts the bundled app and dry-POSTs `{}` to each vision route. Pass = **400** (missing image), fail = Express **Cannot POST**.

Vision keys (`OPENAI_API_KEY` or `ANTHROPIC_API_KEY`) are optional for the 400 smoke. A real photo without a key returns **503** with an honest missing-key message.

## Production: Fly.io (new path for `api.beckify.com`)

Cheap shared-CPU Machines with scale-to-zero. Config lives next to this package:

- `Dockerfile` — multi-stage Node 20 build → `dist/index.mjs`
- `fly.toml` — app name **`beckify-api`**, region `iad`, internal port `8080`, health check `GET /api/healthz`
- `.github/workflows/fly-api-deploy.yml` — **Deploy API to Fly**. Manual only (`workflow_dispatch`). Runs `flyctl deploy --remote-only` from this directory, using `fly.toml` and app **`beckify-api`**, with repository secret `FLY_API_TOKEN`. Start it with `gh workflow run "Deploy API to Fly" --ref main`. The older template at `ci/fly-api-server.yml` is unused.

### One-time setup (Trevor)

1. Install the Fly CLI and log in: https://fly.io/docs/hands-on/install-flyctl/
2. Create the app (name must match `fly.toml`):

   ```bash
   fly apps create beckify-api
   ```

3. From `artifacts/api-server`, set runtime secrets (never commit these):

   ```bash
   cd artifacts/api-server
   fly secrets set OPENAI_API_KEY=sk-...
   # optional:
   # fly secrets set ANTHROPIC_API_KEY=...
   # fly secrets set CORS_ORIGINS=https://beckify.com,https://www.beckify.com
   # fly secrets set TRANSLATE_MODEL=gpt-4o-mini
   # fly secrets set REVIEW_MODEL=gpt-4o-mini
   # Required before hosted share links work (scale-to-zero safe; not a database):
   # fly secrets set SHARE_HMAC_SECRET="$(openssl rand -base64 32)"
   ```

4. First deploy can be a local `fly deploy --remote-only` from this directory, or the Actions workflow once the secret is set.

5. The deploy workflow is already in the repo at `.github/workflows/fly-api-deploy.yml`. It is manual only. After the secret below is set, run:

   ```bash
   gh workflow run "Deploy API to Fly" --ref main
   ```

6. Add the GitHub Actions secret (repo Settings → Secrets and variables → Actions):

   - Name: **`FLY_API_TOKEN`**
   - Value: output of `fly tokens create deploy -x 999999h` (include the `FlyV1 ` prefix)
   - Do **not** paste the token into the PR or commit it

7. Point DNS **`api.beckify.com`** at Fly (see root `README.md` cutover). Verify:

   ```bash
   curl -sS https://api.beckify.com/api/healthz
   curl -sS -D - -X POST https://api.beckify.com/api/analyze-nameplate \
     -H 'Content-Type: application/json' -d '{}'
   ```

   Expected healthz: `status: "ok"` and `routes.post` includes `/api/analyze-nameplate`.  
   Expected empty nameplate POST: **400** JSON (not HTML `Cannot POST`).

### Environment variables

| Variable | Required | Notes |
|---|---|---|
| `OPENAI_API_KEY` | Yes (for vision / translate / speak / review) | Set via `fly secrets set` |
| `ANTHROPIC_API_KEY` | Optional | Alternate vision provider |
| `CORS_ORIGINS` | Optional | Comma-separated; defaults include `https://beckify.com` |
| `TRANSLATE_MODEL` | Optional | Defaults to `REVIEW_MODEL` or `gpt-4o-mini` |
| `REVIEW_MODEL` | Optional | Defaults to `gpt-4o-mini` |
| `PORT` | Set by Fly | `8080` in `fly.toml`; do not override unless you change the service port |
| `NODE_ENV` | Set by Fly | `production` |
| `NAMEPLATE_VISION_PROVIDER` / `NAMEPLATE_VISION_MODEL` | Optional | Nameplate route |
| `TDR_VISION_PROVIDER` / `TDR_VISION_MODEL` | Optional | TDR route |
| `LOG_LEVEL` | Optional | Defaults to `info` |
| `AI_BUDGET_VISION` | Optional | Shared image analyses per client per 15 min. Default **5**. |
| `VOICE_ENGINE_LOCAL` | Optional | `1` starts the free voice engine, only in the `voice-runtime` image target (not the default image; needs about 700 MB more RAM). |
| `VOICE_ENGINE_URL` | Optional | Where the voice engine listens. Default `http://127.0.0.1:8090`. |
| `VOICE_ENGINE_TOKEN` | Optional | Bearer token, only if the engine runs on another host. |
| `VOICE_ENGINE_THREADS` | Optional | onnxruntime threads for the engine. Default: all CPUs. |
| `CREW_VOICE_PROVIDER` | Optional | `elevenlabs` (default, `eleven_v4`) or `kokoro` (free engine, opt-in; off after a listening test). |
| `CREW_VOICE_FALLBACK` | Optional | Only with `CREW_VOICE_PROVIDER=kokoro`: `elevenlabs` retries a failed engine call on ElevenLabs. |
| `TRANSLATOR_VOICE_PROVIDER` | Optional | `openai` (default) or `kokoro` (free; English and Spanish). |
| `AI_BUDGET_VOICE_CHARS` | Optional | Free voice engine characters per client per 15 min (CPU guard). Default **12000**. |
| `ELEVENLABS_API_KEY` | Yes for Crew Talk voices | Default Crew Talk provider. Set via `fly secrets set`. |
| `AI_BUDGET_ELEVEN_CHARS` | Optional | ElevenLabs characters per client per 15 min. Default **8000**. |
| `AI_BUDGET_OPENAI` | Optional | OpenAI speech requests per client per 15 min. Default **20**. |
| `AI_BUDGET_TEXT` | Optional | Text completions (translate, review) per client per 15 min. Default **30**. |
| `AI_TEXT_MAX_OUTPUT_TOKENS` | Optional | Ceiling for text completions. Default **1800**. |
| `AI_VISION_MAX_OUTPUT_TOKENS` | Optional | Ceiling for image completions. Default **8192**. |
| `AI_PANEL_MAX_OUTPUT_TOKENS` | Optional | Panel directory output tokens. Default **8192**. |

Speak is also capped at **20** requests per 15 minutes. Translate is capped at **30**. IPv6 clients share a **/64** budget. Toolbox math is not metered. There is no login.

`FLY_APP_NAME` is injected by Fly. It sets `trust proxy` to 2, because Fly ends `X-Forwarded-For` with the client's address and then this app's own address.

### Vercel (kept for rollback — not the new production path)

Vercel project docs stay so we can roll back if needed. **Do not delete `vercel.json` yet.**

1. Open the Vercel project that previously served `https://api.beckify.com`.
2. Settings → General:
   - **Root Directory** = `artifacts/api-server`
   - Framework = Other / Express
   - Production branch = `main`
3. Settings → Environment Variables (Production): same keys as the Fly table above.
4. After DNS cutover to Fly, leave the Vercel project idle (or disconnect the custom domain) so it does not fight Fly for `api.beckify.com`.

### Replit (legacy only)

If a Replit Autoscale service is still pointed at this package:

1. Pull `main`.
2. `pnpm --filter @workspace/api-server run build`
3. Run `node --enable-source-maps artifacts/api-server/dist/index.mjs` with `PORT` and the vision keys.
4. Repeat the same `curl` checks.

`.replit-artifact/artifact.toml` already builds this package and health-checks `/api/healthz`.

## Build-page comments (`/api/comments`)

Reader comments for the `/projects/*` build pages (`<BuildComments pageKey="slug" />` in the site).
No accounts, cookies, emails or raw IPs. Comments are **pending until approved**.

**Storage ($0):** one `comments.json` in a *private* GitHub repo through the contents API (git history is the
backup). Fly volumes are not free ($0.15/GB-month, no free allowance for new orgs, verified against
docs.fly.io/about/pricing), so SQLite-on-volume was rejected. Rate limits are in memory only.

**Secrets (Fly):**
- `COMMENTS_GH_TOKEN`: fine-grained PAT, only the comments repo, Contents: read/write.
- `COMMENTS_ADMIN_TOKEN`: 16+ random characters; the moderation password.
- `COMMENTS_GH_REPO` (optional, default `becktj90/beckify-comments`).

`fly secrets set COMMENTS_GH_TOKEN=... COMMENTS_ADMIN_TOKEN=... -a beckify-api`

**Moderation:** open `https://api.beckify.com/api/comments/admin`, enter the admin token (kept in that tab's
sessionStorage only), tap Approve or Delete. There are no notification emails; check the page.

**Spam defenses:** honeypot field, signed time-to-submit token (>= 4 s, <= 24 h), 1000/40 character caps, at
most one link, URL-in-name rejected, profanity/spam word list, repeat-character and duplicate checks, 3
comments per hashed IP per hour (daily-rotating salt, memory only), 300 pending cap, 25 page-key cap.
