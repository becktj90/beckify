import { Router, type IRouter } from "express";
import {
  TDR_VISION_SYSTEM_PROMPT,
  type TdrVisionAnalysis,
} from "../prompts/tdrVisionPrompt.js";
import {
  MissingProviderKeyError,
  ProviderTimeoutError,
  beginSharedVisionRequest,
  getClientKey,
  pickImage,
  visionProviderFailure,
} from "../lib/visionClient.js";
import {
  assertNotTruncated,
  isRetryableProviderStatus,
  logAIUsage,
  refundBudget,
  shouldRefundAICharge,
  visionMaxOutputTokens,
  withRetries,
  ProviderStatusError,
} from "../lib/usageBudget.js";

type VisionProvider = "openai" | "anthropic";

interface AnalyzeTdrRequestBody {
  base64Image?: string;
  imageBase64?: string;
  image?: string;
  mimeType?: string;
  provider?: VisionProvider;
  model?: string;
}

const PROVIDER_TIMEOUT_MS = 45_000;
const serverProvider = configuredProvider();
const serverModel = process.env["TDR_VISION_MODEL"]
  || (serverProvider === "anthropic" ? "claude-3-5-sonnet-latest" : "gpt-4o");

const router: IRouter = Router();

router.post("/analyze-tdr", async (req, res) => {
  const body = (req.body || {}) as AnalyzeTdrRequestBody;
  const picked = pickImage(body);
  if ("error" in picked) return res.status(picked.status).json({ error: picked.error });
  const image = picked.image;

  const provider = serverProvider;
  const model = serverModel;
  const clientKey = getClientKey(req);
  const gate = beginSharedVisionRequest(clientKey);
  if (!gate.ok) {
    logAIUsage({ route: "/api/analyze-tdr", kind: "vision", outcome: gate.reason === "budget" ? "blocked" : "refund", clientKey, units: 1, status: 429 });
    res.setHeader("Retry-After", String(gate.retryAfter));
    const error = gate.reason === "burst"
      ? "Too many TDR analyses in progress."
      : "Too many TDR analyses. Please try again later.";
    return res.status(429).json({ error, retryAfter: gate.retryAfter });
  }

  try {
    const result = provider === "anthropic"
      ? await analyzeWithAnthropic({ image: image.base64, mimeType: image.mimeType, model })
      : await analyzeWithOpenAI({ image: image.base64, mimeType: image.mimeType, model });

    const parsed = normalizeAnalysis(result);
    logAIUsage({ route: "/api/analyze-tdr", kind: "vision", outcome: "ok", clientKey, units: 1, model });
    return res.json({
      provider,
      model,
      analysis: parsed,
    });
  } catch (error) {
    const failure = visionProviderFailure(error);
    if (shouldRefundAICharge(error)) {
      refundBudget("vision", clientKey, 1);
      logAIUsage({ route: "/api/analyze-tdr", kind: "vision", outcome: "refund", clientKey, units: 1, status: failure.status });
    } else {
      logAIUsage({ route: "/api/analyze-tdr", kind: "vision", outcome: "error", clientKey, units: 1, status: failure.status });
    }
    console.error("TDR vision provider request failed", error);
    return res.status(failure.status).json({ error: failure.error });
  } finally {
    gate.release();
  }
});

function configuredProvider(): VisionProvider {
  const provider = (process.env["TDR_VISION_PROVIDER"] ?? "openai").toLowerCase();
  if (provider !== "openai" && provider !== "anthropic") {
    throw new Error("TDR_VISION_PROVIDER must be openai or anthropic.");
  }
  return provider;
}

function stripDataUrl(image: string): string {
  const commaIndex = image.indexOf(",");
  if (image.startsWith("data:") && commaIndex >= 0) {
    return image.slice(commaIndex + 1);
  }
  return image;
}

function toDataUrl(image: string, mimeType: string): string {
  if (image.startsWith("data:")) return image;
  return `data:${mimeType};base64,${image}`;
}

function extractJsonObject(text: string): unknown {
  const trimmed = text.trim();
  const fenced = trimmed.match(/```(?:json)?\s*([\s\S]*?)```/i);
  const source = fenced ? fenced[1] : trimmed;
  const start = source.indexOf("{");
  const end = source.lastIndexOf("}");
  const json = start >= 0 && end >= 0 ? source.slice(start, end + 1) : source;
  return JSON.parse(json);
}

function normalizeAnalysis(raw: unknown): TdrVisionAnalysis {
  if (!raw || typeof raw !== "object") {
    throw new Error("Vision model returned an empty response.");
  }

  const analysis = raw as Partial<TdrVisionAnalysis> & Record<string, unknown>;
  const screen = (analysis.screen || {}) as TdrVisionAnalysis["screen"];
  const events = Array.isArray(analysis.events) ? analysis.events : [];

  return {
    screen: {
      vf: toNullableNumber(screen?.vf),
      range: {
        value: toNullableNumber(screen?.range?.value),
        unit: typeof screen?.range?.unit === "string" ? screen.range.unit : null,
      },
      impedance: {
        value: toNullableNumber(screen?.impedance?.value),
        unit: typeof screen?.impedance?.unit === "string" ? screen.impedance.unit : null,
      },
      confidence: clamp01(toNullableNumber(screen?.confidence) ?? 0.5),
    },
    events: events.map((event) => {
      const row = event as Partial<Record<keyof TdrVisionAnalysis["events"][number], unknown>>;
      return {
        label: String(row.label || "Reflection"),
        polarity: row.polarity === "positive" || row.polarity === "negative" ? row.polarity : "unknown",
        faultType: String(row.faultType || "unknown"),
        distance_ft: toNullableNumber(row.distance_ft),
        distance_m: toNullableNumber(row.distance_m),
        range_fraction: toNullableNumber(row.range_fraction),
        confidence: clamp01(toNullableNumber(row.confidence) ?? 0.5),
        recommendation: String(row.recommendation || "Inspect the cable termination and the nearest splice."),
      };
    }),
    summary: String(analysis.summary || "No summary returned."),
    warnings: Array.isArray(analysis.warnings) ? analysis.warnings.map((w) => String(w)) : [],
    raw_ocr: String(analysis.raw_ocr || ""),
  };
}

function clamp01(value: number): number {
  return Math.max(0, Math.min(1, value));
}

/** Null, blank and anything that is not a number stay null. Number(null) and Number("") are 0. */
function toNullableNumber(value: unknown): number | null {
  if (typeof value === "string" && value.trim() !== "") value = Number(value);
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

async function analyzeWithOpenAI(args: { image: string; mimeType: string; model: string; }): Promise<unknown> {
  const apiKey = process.env["OPENAI_API_KEY"];
  if (!apiKey) {
    throw new MissingProviderKeyError("OPENAI_API_KEY");
  }

  const response = await fetchWithTimeout("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${apiKey}`,
    },
    body: JSON.stringify({
      model: args.model,
      temperature: 0,
      max_tokens: visionMaxOutputTokens(),
      response_format: { type: "json_object" },
      messages: [
        {
          role: "system",
          content: TDR_VISION_SYSTEM_PROMPT,
        },
        {
          role: "user",
          content: [
            {
              type: "text",
              text: "Upright the photo if it is rotated. Analyze this Megger TDR500 screen and return the structured JSON report.",
            },
            {
              type: "image_url",
              image_url: {
                url: toDataUrl(args.image, args.mimeType),
                detail: "high",
              },
            },
          ],
        },
      ],
    }),
  });

  const payload = await response.json() as {
    choices?: Array<{ finish_reason?: string | null; message?: { content?: string | null } }>;
    error?: { message?: string };
  };

  if (!response.ok) {
    throw new Error(payload.error?.message || `OpenAI request failed with HTTP ${response.status}.`);
  }

  assertNotTruncated(payload.choices?.[0]?.finish_reason);
  const content = payload.choices?.[0]?.message?.content;
  if (!content) {
    throw new Error("OpenAI returned no analysis content.");
  }

  return extractJsonObject(content);
}

async function analyzeWithAnthropic(args: { image: string; mimeType: string; model: string; }): Promise<unknown> {
  const apiKey = process.env["ANTHROPIC_API_KEY"];
  if (!apiKey) {
    throw new MissingProviderKeyError("ANTHROPIC_API_KEY");
  }

  const response = await fetchWithTimeout("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "x-api-key": apiKey,
      "anthropic-version": "2023-06-01",
    },
    body: JSON.stringify({
      model: args.model,
      max_tokens: Math.min(2400, visionMaxOutputTokens()),
      temperature: 0,
      system: TDR_VISION_SYSTEM_PROMPT,
      messages: [
        {
          role: "user",
          content: [
            {
              type: "text",
              text: "Upright the photo if it is rotated. Analyze this Megger TDR500 screen and return the structured JSON report.",
            },
            {
              type: "image",
              source: {
                type: "base64",
                media_type: args.mimeType,
                data: stripDataUrl(args.image),
              },
            },
          ],
        },
      ],
    }),
  });

  const payload = await response.json() as {
    content?: Array<{ text?: string }>;
    stop_reason?: string | null;
    error?: { message?: string };
  };

  if (!response.ok) {
    throw new Error(payload.error?.message || `Anthropic request failed with HTTP ${response.status}.`);
  }

  assertNotTruncated(payload.stop_reason);
  const content = payload.content?.find((part) => typeof part.text === "string")?.text;
  if (!content) {
    throw new Error("Anthropic returned no analysis content.");
  }

  return extractJsonObject(content);
}

async function fetchWithTimeout(input: string, init: RequestInit): Promise<Response> {
  return withRetries(async () => {
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), PROVIDER_TIMEOUT_MS);
    try {
      const response = await fetch(input, { ...init, signal: controller.signal });
      if (!response.ok && isRetryableProviderStatus(response.status)) {
        throw new ProviderStatusError(response.status);
      }
      return response;
    } catch (error) {
      if (error instanceof ProviderStatusError) throw error;
      if (error instanceof Error && error.name === "AbortError") throw new ProviderTimeoutError();
      throw error;
    } finally {
      clearTimeout(timeout);
    }
  });
}

export default router;
