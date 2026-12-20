import { Router, type IRouter } from "express";
import {
  TRANSLATE_MAX_OUTPUT_TOKENS,
  TRANSLATE_MAX_SOURCE_CHARS,
  englishResponseDialect,
  normalizeTranslateVoiceMode,
  resolveTranslateDirection,
  translateFallbackDialect,
  translateSystemPrompt,
  translateTargetLanguage,
  translateUserPrompt,
  crewPersonaSystemPrompt,
  normalizeSpanishCrew,
  normalizeFrenchCrew,
  TRANSLATE_VENEZUELAN_SYSTEM_PROMPT,
  normalizeEnglishCrew,
  AUTO_DETECT_LANGUAGE_SYSTEM_PROMPT,
  isAutoTranslateRequest,
  normalizePartnerLanguage,
  parseDetectedLanguageJSON,
  resolveAutoDirection,
  resolveTranslateCrews,
  type AutoDetectedLanguage,
  type TranslateDirection,
} from "../prompts/translatePrompt.js";
import { observeRouteTiming } from "../lib/logger.js";
import { MissingProviderKeyError, getClientKey } from "../lib/visionClient.js";
import { OutputTruncatedError, assertNotTruncated, chargeBudget, logAIUsage, refundBudget, textMaxOutputTokens } from "../lib/usageBudget.js";

interface TranslateBody {
  text?: unknown;
  sourceText?: unknown;
  sourceLanguage?: unknown;
  targetLanguage?: unknown;
  task?: unknown;
  dialect?: unknown;
  voiceMode?: unknown;
  mode?: unknown;
  style?: unknown;
  crew?: unknown;
  englishCrew?: unknown;
  spanishCrew?: unknown;
  frenchCrew?: unknown;
  partnerLanguage?: unknown;
  direction?: unknown;
}

interface TranscribeBody {
  audioBase64?: unknown;
  mimeType?: unknown;
  filename?: unknown;
}

const router: IRouter = Router();
const RATE_LIMIT_WINDOW_MS = 15 * 60 * 1000;
const MAX_REQUESTS_PER_WINDOW = 30;
const MAX_IN_FLIGHT_PER_CLIENT = 3;
const PROVIDER_TIMEOUT_MS = 25_000;
const TRANSCRIBE_TIMEOUT_MS = 30_000;
const TRANSCRIBE_MAX_AUDIO_BYTES = 4 * 1024 * 1024;
const TRANSCRIBE_ALLOWED_MIME = new Set([
  "audio/m4a", "audio/mp4", "audio/x-m4a", "audio/mpeg", "audio/wav", "audio/webm", "audio/ogg",
]);
const TRANSCRIBE_PROMPT = "English, Spanish, or Canadian French (Québécois) electrical jobsite speech.";
type RateBuckets = Map<string, { count: number; resetAt: number; inFlight: number }>;
const defaultRateBuckets: RateBuckets = new Map();
const transcribeBuckets: RateBuckets = new Map();

router.post("/translate", async (req, res) => {
  const startedAtMs = Date.now();
  observeRouteTiming(res, "/api/translate", startedAtMs);
  const body = (req.body || {}) as TranslateBody;
  const sourceText = pickText(body);
  if (!sourceText) {
    return res.status(400).json({
      error: "Provide text in `text` or `sourceText` (1–2000 characters).",
    });
  }
  if (sourceText.length > TRANSLATE_MAX_SOURCE_CHARS) {
    return res.status(413).json({
      error: `Text must be ${TRANSLATE_MAX_SOURCE_CHARS} characters or fewer.`,
    });
  }

  const sourceLanguage = asShortString(body.sourceLanguage, "en");
  const targetLanguage = asShortString(body.targetLanguage, "es");
  const autoRequested = isAutoTranslateRequest(sourceLanguage, body.direction);
  const partnerLanguage = normalizePartnerLanguage(body.partnerLanguage, body.targetLanguage);
  let direction: TranslateDirection | null = autoRequested ? null : resolveTranslateDirection(sourceLanguage, targetLanguage);
  if (!autoRequested && !direction) {
    return res.status(400).json({
      error: "This route translates English ↔ Spanish (`targetLanguage`/`sourceLanguage` es / es-*), English ↔ Japanese (ja / ja-*), English → French (fr / fr-CA), or Canadian French → English. Use `sourceLanguage: \"auto\"` to detect English, Spanish, or Canadian French.",
    });
  }

  const voiceMode = normalizeTranslateVoiceMode(body.voiceMode ?? body.mode ?? body.style ?? body.dialect);

  const clientKey = getClientKey(req);
  const textCharge = chargeBudget("text", clientKey, 1);
  if (!textCharge.allowed) {
    logAIUsage({ route: "/api/translate", kind: "text", outcome: "blocked", clientKey, units: 1, status: 429 });
    res.setHeader("Retry-After", String(textCharge.retryAfter));
    return res.status(429).json({
      error: "AI text budget exceeded. Please try again later.",
      retryAfter: textCharge.retryAfter,
    });
  }
  const bucket = consumeLocalRateLimit(clientKey);
  if (!bucket.allowed) {
    refundBudget("text", clientKey, 1);
    const retryAfter = Math.ceil((bucket.resetAt - Date.now()) / 1000);
    res.setHeader("Retry-After", String(Math.max(1, retryAfter)));
    return res.status(429).json({
      error: "Too many translations. Please try again later.",
      retryAfter: Math.max(1, retryAfter),
    });
  }
  if (bucket.inFlight >= MAX_IN_FLIGHT_PER_CLIENT) {
    refundBudget("text", clientKey, 1);
    logAIUsage({ route: "/api/translate", kind: "text", outcome: "refund", clientKey, units: 1, status: 429 });
    res.setHeader("Retry-After", "10");
    return res.status(429).json({ error: "Too many translations in progress.", retryAfter: 10 });
  }
  bucket.inFlight += 1;

  const model = process.env["TRANSLATE_MODEL"] ?? process.env["REVIEW_MODEL"] ?? "gpt-4o-mini";

  try {
    const apiKey = process.env["OPENAI_API_KEY"];
    if (!apiKey) throw new MissingProviderKeyError("OPENAI_API_KEY");

    const providerDeadlineAt = Date.now() + PROVIDER_TIMEOUT_MS;
    let detectedSource: AutoDetectedLanguage | null = null;
    if (autoRequested) {
      const detectTimeoutMs = Math.min(8_000, Math.max(1_000, providerDeadlineAt - Date.now()));
      detectedSource = await detectSourceLanguage(sourceText, apiKey, model, detectTimeoutMs);
      const resolved = detectedSource ? resolveAutoDirection(detectedSource, partnerLanguage) : null;
      if (!resolved) {
        refundBudget("text", clientKey, 1);
        logAIUsage({ route: "/api/translate", kind: "text", outcome: "refund", clientKey, units: 1, status: 502 });
        return res.status(502).json({ error: "Could not tell which language that was. Try again or pick a direction." });
      }
      direction = resolved.direction;
    }
    if (!direction) throw new Error("Translate direction was not resolved.");
    const { personaCrew, spanishCrew, frenchCrew, resolvedCrew } = resolveTranslateCrews(direction, body);
    const sourceTag = autoRequested ? (detectedSource as AutoDetectedLanguage) : sourceLanguage;

    const remainingTimeoutMs = providerDeadlineAt - Date.now();
    if (remainingTimeoutMs <= 0) {
      const err = new Error("The translation provider timed out.");
      err.name = "TimeoutError";
      throw err;
    }

    const response = await fetch("https://api.openai.com/v1/chat/completions", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${apiKey}`,
      },
      signal: AbortSignal.timeout(remainingTimeoutMs),
      body: JSON.stringify({
        model,
        temperature: personaCrew ? 0.6 : 0.75,
        response_format: { type: "json_object" },
        max_tokens: Math.min(TRANSLATE_MAX_OUTPUT_TOKENS, textMaxOutputTokens()),
        messages: [
          { role: "system", content: personaCrew ? crewPersonaSystemPrompt(personaCrew, direction === "fr-to-en" ? "fr" : "es", voiceMode) : spanishCrew === "humbertoArismendi" ? TRANSLATE_VENEZUELAN_SYSTEM_PROMPT : translateSystemPrompt(voiceMode, direction, frenchCrew) },
          { role: "user", content: translateUserPrompt(sourceText, sourceTag, voiceMode, direction, frenchCrew) },
        ],
      }),
    });

    if (!response.ok) {
      const errText = await response.text().catch(() => "");
      console.error("Translate provider HTTP", response.status, errText.slice(0, 400));
      refundBudget("text", clientKey, 1);
      logAIUsage({ route: "/api/translate", kind: "text", outcome: "refund", clientKey, units: 1, status: 502 });
      return res.status(502).json({ error: "The translation provider could not translate this text." });
    }

    const payload = (await response.json()) as {
      choices?: Array<{ finish_reason?: string | null; message?: { content?: string | null } }>;
    };
    assertNotTruncated(payload.choices?.[0]?.finish_reason);
    const content = payload.choices?.[0]?.message?.content;
    if (!content) {
      refundBudget("text", clientKey, 1);
      logAIUsage({ route: "/api/translate", kind: "text", outcome: "refund", clientKey, units: 1, status: 502 });
      return res.status(502).json({ error: "The translation provider returned no content." });
    }

    const parsed = parseTranslateJSON(content);
    if (!parsed) {
      refundBudget("text", clientKey, 1);
      logAIUsage({ route: "/api/translate", kind: "text", outcome: "refund", clientKey, units: 1, status: 502 });
      return res.status(502).json({ error: "The translation provider returned invalid JSON." });
    }

    const responseTarget = translateTargetLanguage(direction);
    const dialect = responseTarget === "en"
      ? englishResponseDialect(voiceMode, parsed.dialect)
      : (parsed.dialect || translateFallbackDialect(direction, voiceMode, frenchCrew));

    logAIUsage({ route: "/api/translate", kind: "text", outcome: "ok", clientKey, units: 1, model });
    return res.json({
      task: "translate",
      provider: "openai",
      model,
      sourceLanguage: sourceTag,
      targetLanguage: responseTarget,
      dialect,
      voiceMode,
      sourceText,
      translation: parsed.translation,
      notes: parsed.notes || undefined,
      ...(personaCrew && parsed.personaLine ? { personaLine: parsed.personaLine, personaCrew } : {}),
      ...(autoRequested
        ? { autoDetected: true, detectedSource, resolvedDirection: direction, ...(resolvedCrew ? { resolvedCrew } : {}) }
        : {}),
    });
  } catch (error) {
    if (error instanceof OutputTruncatedError) {
      logAIUsage({ route: "/api/translate", kind: "text", outcome: "error", clientKey, units: 1, status: 502 });
      return res.status(502).json({ error: error.message });
    }
    refundBudget("text", clientKey, 1);
    if (error instanceof MissingProviderKeyError) {
      logAIUsage({ route: "/api/translate", kind: "text", outcome: "refund", clientKey, units: 1, status: 503 });
      return res.status(503).json({ error: error.message });
    }
    if (error instanceof Error && (error.name === "TimeoutError" || error.name === "AbortError")) {
      logAIUsage({ route: "/api/translate", kind: "text", outcome: "refund", clientKey, units: 1, status: 504 });
      return res.status(504).json({ error: "The translation provider timed out. Please try again." });
    }
    logAIUsage({ route: "/api/translate", kind: "text", outcome: "refund", clientKey, units: 1, status: 502 });
    console.error("Translate provider request failed", error);
    return res.status(502).json({ error: "The translation provider could not translate this text." });
  } finally {
    bucket.inFlight -= 1;
  }
});

router.post("/translate/transcribe", async (req, res) => {
  const startedAtMs = Date.now();
  observeRouteTiming(res, "/api/translate/transcribe", startedAtMs);
  const body = (req.body || {}) as TranscribeBody;

  const mimeType = normalizeAudioMime(body.mimeType);
  if (!mimeType) {
    return res.status(415).json({
      error: "Unsupported audio type. Use m4a, mp4, mpeg, wav, webm, or ogg audio.",
    });
  }
  if (typeof body.audioBase64 !== "string") {
    return res.status(400).json({ error: "Provide the recording as base64 in `audioBase64`." });
  }
  const audio = decodeBase64Audio(body.audioBase64);
  if (!audio) {
    return res.status(400).json({ error: "`audioBase64` must be non-empty, valid base64 audio." });
  }
  if (audio.length > TRANSCRIBE_MAX_AUDIO_BYTES) {
    return res.status(413).json({ error: "Recording is too large (4 MB maximum)." });
  }
  const filename = safeAudioFilename(body.filename, mimeType);

  const clientKey = getClientKey(req);
  const textCharge = chargeBudget("text", clientKey, 1);
  if (!textCharge.allowed) {
    logAIUsage({ route: "/api/translate/transcribe", kind: "text", outcome: "blocked", clientKey, units: 1, status: 429 });
    res.setHeader("Retry-After", String(textCharge.retryAfter));
    return res.status(429).json({ error: "AI text budget exceeded. Please try again later.", retryAfter: textCharge.retryAfter });
  }
  const bucket = consumeLocalRateLimit(clientKey, transcribeBuckets);
  if (!bucket.allowed || bucket.inFlight >= MAX_IN_FLIGHT_PER_CLIENT) {
    refundBudget("text", clientKey, 1);
    const retryAfter = bucket.allowed ? 10 : Math.max(1, Math.ceil((bucket.resetAt - Date.now()) / 1000));
    res.setHeader("Retry-After", String(retryAfter));
    return res.status(429).json({ error: "Too many recordings. Please try again later.", retryAfter });
  }
  bucket.inFlight += 1;

  const model = process.env["TRANSCRIBE_MODEL"] ?? "gpt-4o-mini-transcribe";
  const refund = (status: number) => {
    refundBudget("text", clientKey, 1);
    logAIUsage({ route: "/api/translate/transcribe", kind: "text", outcome: "refund", clientKey, units: 1, status });
  };

  try {
    const apiKey = process.env["OPENAI_API_KEY"];
    if (!apiKey) throw new MissingProviderKeyError("OPENAI_API_KEY");

    // Audio stays in memory only; nothing is written to disk.
    const form = new FormData();
    form.append("file", new Blob([new Uint8Array(audio)], { type: mimeType }), filename);
    form.append("model", model);
    form.append("prompt", TRANSCRIBE_PROMPT);
    form.append("response_format", "json");

    const response = await fetch("https://api.openai.com/v1/audio/transcriptions", {
      method: "POST",
      headers: { Authorization: `Bearer ${apiKey}` },
      signal: AbortSignal.timeout(TRANSCRIBE_TIMEOUT_MS),
      body: form,
    });
    if (!response.ok) {
      const errText = await response.text().catch(() => "");
      console.error("Transcribe provider HTTP", response.status, errText.slice(0, 400));
      refund(502);
      return res.status(502).json({ error: "The transcription provider could not transcribe this recording." });
    }
    const payload = (await response.json()) as { text?: unknown };
    const text = typeof payload.text === "string" ? payload.text.trim() : "";
    if (!text) {
      refund(422);
      return res.status(422).json({ error: "No speech was heard in the recording." });
    }
    logAIUsage({ route: "/api/translate/transcribe", kind: "text", outcome: "ok", clientKey, units: 1, model });
    return res.json({ task: "transcribe", provider: "openai", model, text: text.slice(0, TRANSLATE_MAX_SOURCE_CHARS) });
  } catch (error) {
    if (error instanceof MissingProviderKeyError) {
      refund(503);
      return res.status(503).json({ error: error.message });
    }
    if (error instanceof Error && (error.name === "TimeoutError" || error.name === "AbortError")) {
      refund(504);
      return res.status(504).json({ error: "The transcription provider timed out. Please try again." });
    }
    refund(502);
    console.error("Transcribe provider request failed", error);
    return res.status(502).json({ error: "The transcription provider could not transcribe this recording." });
  } finally {
    bucket.inFlight -= 1;
  }
});

/** One tiny classifier call: "en" | "es" | "fr" (null when the provider reply is unusable). */
async function detectSourceLanguage(sourceText: string, apiKey: string, model: string, timeoutMs = PROVIDER_TIMEOUT_MS): Promise<AutoDetectedLanguage | null> {
  const response = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${apiKey}` },
    signal: AbortSignal.timeout(timeoutMs),
    body: JSON.stringify({
      model,
      temperature: 0,
      max_tokens: 24,
      response_format: { type: "json_object" },
      messages: [
        { role: "system", content: AUTO_DETECT_LANGUAGE_SYSTEM_PROMPT },
        { role: "user", content: JSON.stringify({ text: sourceText }) },
      ],
    }),
  });
  if (!response.ok) {
    const errText = await response.text().catch(() => "");
    console.error("Language detect provider HTTP", response.status, errText.slice(0, 400));
    return null;
  }
  const payload = (await response.json()) as { choices?: Array<{ message?: { content?: string | null } }> };
  return parseDetectedLanguageJSON(payload.choices?.[0]?.message?.content);
}

function normalizeAudioMime(raw: unknown): string | null {
  if (raw === undefined || raw === null || raw === "") return "audio/m4a";
  if (typeof raw !== "string") return null;
  const base = raw.split(";")[0]?.trim().toLowerCase() ?? "";
  return TRANSCRIBE_ALLOWED_MIME.has(base) ? base : null;
}

function decodeBase64Audio(raw: string): Buffer | null {
  const stripped = raw.replace(/^data:[^;,]*;base64,/i, "").replace(/\s+/g, "");
  if (!stripped || stripped.length % 4 === 1 || !/^[A-Za-z0-9+/_-]+={0,2}$/.test(stripped)) return null;
  const buf = Buffer.from(stripped, "base64");
  return buf.length > 0 ? buf : null;
}

function safeAudioFilename(raw: unknown, mimeType: string): string {
  const ext = ({
    "audio/mpeg": "mp3", "audio/wav": "wav", "audio/webm": "webm", "audio/ogg": "ogg",
  } as Record<string, string>)[mimeType] ?? "m4a";
  const cleaned = typeof raw === "string" ? raw.replace(/[^A-Za-z0-9._-]/g, "").slice(0, 64) : "";
  return cleaned && /\.[A-Za-z0-9]{2,4}$/.test(cleaned) ? cleaned : `crewtalk.${ext}`;
}

function consumeLocalRateLimit(clientKey: string, rateBuckets: RateBuckets = defaultRateBuckets) {
  const now = Date.now();
  const current = rateBuckets.get(clientKey);
  const bucket = !current || current.resetAt <= now
    ? { count: 0, resetAt: now + RATE_LIMIT_WINDOW_MS, inFlight: 0 }
    : current;
  bucket.count += 1;
  rateBuckets.set(clientKey, bucket);
  if (rateBuckets.size > 10_000) {
    for (const [key, value] of rateBuckets) {
      if (value.resetAt <= now) rateBuckets.delete(key);
    }
  }
  return Object.assign(bucket, { allowed: bucket.count <= MAX_REQUESTS_PER_WINDOW });
}

function pickText(body: TranslateBody): string {
  for (const raw of [body.text, body.sourceText]) {
    if (typeof raw !== "string") continue;
    const trimmed = raw.trim();
    if (trimmed.length >= 1) return trimmed;
  }
  return "";
}

function asShortString(raw: unknown, fallback: string): string {
  if (typeof raw !== "string") return fallback;
  const trimmed = raw.trim().toLowerCase();
  if (!trimmed || trimmed.length > 16) return fallback;
  return trimmed;
}

function parseTranslateJSON(
  content: string,
): { translation: string; dialect: string; notes: string; personaLine: string } | null {
  try {
    const trimmed = content.trim();
    const fenced = trimmed.match(/```(?:json)?\s*([\s\S]*?)```/i);
    const source = fenced ? fenced[1] : trimmed;
    const start = source.indexOf("{");
    const end = source.lastIndexOf("}");
    const json = start >= 0 && end >= 0 ? source.slice(start, end + 1) : source;
    const obj = JSON.parse(json) as Record<string, unknown>;
    const translation = typeof obj.translation === "string" ? obj.translation.trim() : "";
    if (!translation) return null;
    const dialect = typeof obj.dialect === "string" ? obj.dialect.trim().slice(0, 64) : "";
    const notes = typeof obj.notes === "string" ? obj.notes.trim().slice(0, 240) : "";
    const personaLine = typeof obj.personaLine === "string" ? obj.personaLine.trim().slice(0, 600) : "";
    return { translation, dialect, notes, personaLine };
  } catch {
    return null;
  }
}

export default router;
