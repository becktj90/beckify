/** Cuban / South Florida TTS instructions for OpenAI `/v1/audio/speech`. */

import type { TranslateVoiceMode } from "./translatePrompt.js";
import { normalizeTranslateVoiceMode } from "./translatePrompt.js";

/** Deep male-ish built-in voice for Jobsite mode. */
export const SPEAK_DEFAULT_VOICE = "onyx";

/** Warm female-ish built-in voice for Clean mode. */
export const SPEAK_CLEAN_VOICE = "nova";

/**
 * Prefer gpt-4o-mini-tts so `instructions` apply.
 * Override with TTS_MODEL=tts-1 when chasing the absolute cheapest path
 * (tts-1 ignores instructions).
 */
export const SPEAK_DEFAULT_MODEL = "gpt-4o-mini-tts";

export const SPEAK_MAX_INPUT_CHARS = 500;

export const SPEAK_JOBSITE_VOICE_INSTRUCTIONS = `Read the supplied Spanish text exactly, in the voice of a fictional older Cuban and South American tradesman whose voice sounds weathered by fifty years of cigarettes and hard jobsite work. Deep, chesty male register; coarse gravel, dry rasp, husky vocal fry at phrase endings, and slightly uneven breath. Hilarious in the way a real old hand is hilarious: deadpan, skeptical, a dry bite on the stressed word, short deliberate phrases, never slapstick and never a cartoon. Cuban-American rhythm with South American warmth when the line asks for it — a believable working man, not a costume and not an impression of any real person. Project across a noisy site without screaming. The rasp must never swallow a word; electrical terms, numbers, units, and warnings stay crisp. Deliver profanity already in the text naturally — do not beep, sanitize, skip, or soften it. Do not add words, jokes, coughs, cigarette sounds, laughs, threats, or criminal claims. If the text already carries a bracketed sound cue such as [coughs] or [clears throat], perform it as a short natural sound and never read the brackets aloud. Do not swap words into slang that is not already written. No slurs and no ethnicity mockery. Preserve the text and its meaning; only the delivery changes.`;

export const SPEAK_CLEAN_VOICE_INSTRUCTIONS = `Speak like a polished Cuban / South Florida woman — warm, elegant, clear, and kind. Soft feminine Cuban-American Florida Spanish cadence with graceful confidence. Project enough to be heard, but never yell like a jobsite. Refined and welcoming — not crude, not sarcastic, not a cartoon, not Castilian Spain, not a mocking caricature accent. Do not invent swearing; if the text is already clean, keep it clean and musical. Never invent hate slurs. Pace is clear and unhurried, still lively and warm.`;

/** @deprecated Prefer speakVoiceInstructions(mode). */
export const SPEAK_VOICE_INSTRUCTIONS = SPEAK_JOBSITE_VOICE_INSTRUCTIONS;

export function speakVoiceMode(raw: unknown): SpeakVoiceMode {
  if (typeof raw !== "string") return "jobsite";
  const folded = raw.trim().toLowerCase().replace(/[\s_-]+/g, "");
  if (folded === "deepsouth" || folded === "south") return "deepSouth";
  if (folded === "california" || folded === "socal" || folded === "westcoast") return "california";
  if (folded === "cuban" || folded === "southamerican" || folded === "latam") return "cuban";
  return normalizeTranslateVoiceMode(raw);
}

/**
 * English California character. `echo` is a lighter male than Jobsite `onyx`
 * so California and Deep South (`ballad`) do not share a timbre.
 */
export const SPEAK_EN_CALIFORNIA_VOICE = "echo";

/** Storyteller timbre for the Deep South English character. Not California `echo`. */
export const SPEAK_DEEP_SOUTH_VOICE = "ballad";

/** @deprecated Prefer SPEAK_EN_CALIFORNIA_VOICE. English speak is California, not onyx. */
export const SPEAK_EN_VOICE = SPEAK_EN_CALIFORNIA_VOICE;

/** Japanese delivery reuses the same built-in voices as Spanish, distinguished by `instructions`. */
export const SPEAK_JA_JOBSITE_VOICE = SPEAK_DEFAULT_VOICE;
export const SPEAK_JA_CLEAN_VOICE = SPEAK_CLEAN_VOICE;

export type SpeakLanguage = "en" | "es" | "ja" | "fr";

/**
 * Speak delivery. `clean` / `jobsite` stay the product modes.
 * `california`, `cuban`, and `deepSouth` select a character directly.
 * Deep South is English-only playback of the supplied words.
 */
export type SpeakVoiceMode = TranslateVoiceMode | "california" | "cuban" | "deepSouth";

/**
 * Spanish and Japanese delivery follow Clean (nova) / Jobsite (onyx).
 * English uses the male voice (`onyx`) with mode-specific delivery.
 */
export function speakDefaultVoiceForMode(
  mode: SpeakVoiceMode,
  language: SpeakLanguage = "es",
): string {
  if (mode === "deepSouth") return SPEAK_DEEP_SOUTH_VOICE;
  if (mode === "california" || language === "en") return SPEAK_EN_CALIFORNIA_VOICE;
  if (mode === "cuban") return SPEAK_DEFAULT_VOICE;
  return mode === "clean" ? SPEAK_CLEAN_VOICE : SPEAK_DEFAULT_VOICE;
}

/**
 * California adult — English playback for Clean.
 * Funny through timing and attitude. The words stay exactly as supplied.
 * Not a stoner bit, not a celebrity impression, not Deep South.
 */
export const SPEAK_EN_CLEAN_VOICE_INSTRUCTIONS = `Read the supplied English text exactly, as a fictional coastal California adult in his thirties: sunny, a little vain, and genuinely funny. Delivery is the joke — relaxed West Coast melody, friendly late punchlines, a soft rise at the end of a phrase, warm confidence like someone who has never been cold. Indoor volume, unhurried, still crisp. This is California, not the Deep South, not New York, not the Midwest, not Britain, and not a tech-campus narrator. Not a stoner, not a surfer cartoon, not a word-swap bit, and not an impression of any real person. Do not insert dude, man, like, or laughs. Do not add words, coughs, or stage directions. Do not invent swearing or slurs. No ethnicity mockery. Keep electrical terms, numbers, units, negations, and warnings perfectly clear. Preserve the text and its meaning; only the performance changes.`;

/**
 * Same California adult, louder and drier, for Jobsite English.
 * Still not the Deep South character and not the Spanish tradesman.
 */
export const SPEAK_EN_JOBSITE_VOICE_INSTRUCTIONS = `Read the supplied English text exactly, as the same fictional coastal California adult, now calling across a noisy jobsite: louder, drier, and funnier. Comic exasperation, a beat of silence before the important word, raised-eyebrow sarcasm you can hear, still a relaxed West Coast cadence — never a Southern drawl, never Cuban Spanish rhythm, never a gravelly cigarette rasp. Project so the far end of the site hears you; do not scream the consonants apart. Not a stoner, not a surfer cartoon, not a corporate narrator, not a word-swap rewrite, and not an impression of any real person. Do not add words, jokes, laughs, coughs, or threats. Deliver swearing already in the text; do not beep or sanitize it. Never invent slurs or mock an ethnicity. Keep electrical terms, numbers, units, negations, and warnings crisp. Preserve the text and its meaning; only the performance changes.`;

/**
 * Third English character. Slow Deep South storyteller on `ballad`.
 * Hilarious understatement. Does not rewrite the words.
 */
export const SPEAK_DEEP_SOUTH_VOICE_INSTRUCTIONS = `Read the supplied English text exactly, as a fictional Deep South adult storyteller: low, round, and unhurried, with a honeyed melody and a sly pause before the last stress of a sentence, like a porch punchline that never announces itself. Warm, understated, and funny — comic timing, not a costume. Clearly not California: no uptalk, no West Coast bounce, no beach attitude. Not Cuban or South American Spanish. Not a hillbilly cartoon, not a minstrel act, not a racial caricature, and not an impression of any real person. Do not add words. Do not insert y'all, howdy, bless your heart, fixin', or anything that is not already in the text. Do not drop g's, do not swap words, do not add laughs, coughs, or asides. Deliver swearing already in the text; do not beep it and do not add any. Never invent slurs or mock an ethnicity. Keep electrical terms, numbers, units, negations, and warnings intelligible even at the slow pace. Preserve the text and its meaning; only the performance changes.`;

/**
 * Japanese delivery: a real, natural Japanese speaker — not an accent
 * impression, not a caricature. Register (direct jobsite vs warm clean)
 * mirrors the Spanish instructions' energy without inventing a voice gimmick.
 */
export const SPEAK_JA_JOBSITE_VOICE_INSTRUCTIONS = `Speak like a real Japanese construction-site coworker — direct, clear, and projected so someone across a noisy jobsite can hear you. Natural native Japanese pronunciation and cadence, casual and fast-paced like a coworker talking on the job, not a news announcer. Not a whisper, not a cartoon, not an accent impression, not a mocking caricature. Keep the pace intelligible over site noise: energetic and direct, a touch slower than rapid casual speech so it lands clearly.`;

export const SPEAK_JA_CLEAN_VOICE_INSTRUCTIONS = `Speak like a polished, warm Japanese voice — clear, natural native Japanese pronunciation and cadence, polite and professional. Project enough to be heard, but never yell like a jobsite. Refined and welcoming — not crude, not sarcastic, not a cartoon, not an accent impression, not a mocking caricature. Pace is clear and unhurried, still warm and natural.`;

/** Québécois French delivery for the OpenAI fallback when a French line is spoken without a Crew Talk voice. */
export const SPEAK_FR_CA_VOICE_INSTRUCTIONS = `Read the supplied French text exactly, as a friendly Montréal electrician: natural Québécois pronunciation and cadence, easygoing and steady, clear enough to be heard on a jobsite. Not a France French accent, not an English-speaker's French, not a cartoon, not an accent impression, and not mocking. Do not add words, laughs, or stage directions. Keep numbers, units, negations, and warnings crisp. Preserve the text and its meaning; only the performance changes.`;

/** `en`, `ja`, and `fr` (including `fr-CA`) select those deliveries. Anything else, including omitted, stays Spanish. */
export function normalizeSpeakLanguage(raw: unknown): SpeakLanguage {
  if (typeof raw !== "string") return "es";
  const folded = raw.trim().toLowerCase().replace(/_/g, "-");
  const primary = folded.split("-")[0] ?? "";
  if (primary === "en") return "en";
  if (primary === "ja") return "ja";
  if (primary === "fr") return "fr";
  return "es";
}

export function speakVoiceInstructions(mode: SpeakVoiceMode, language: SpeakLanguage = "es"): string {
  if (mode === "deepSouth") return SPEAK_DEEP_SOUTH_VOICE_INSTRUCTIONS;
  if (mode === "california" || (language === "en" && mode !== "cuban")) {
    return mode === "jobsite" ? SPEAK_EN_JOBSITE_VOICE_INSTRUCTIONS : SPEAK_EN_CLEAN_VOICE_INSTRUCTIONS;
  }
  if (language === "fr") return SPEAK_FR_CA_VOICE_INSTRUCTIONS;
  if (language === "ja" && mode !== "cuban") {
    return mode === "clean" ? SPEAK_JA_CLEAN_VOICE_INSTRUCTIONS : SPEAK_JA_JOBSITE_VOICE_INSTRUCTIONS;
  }
  return mode === "clean" ? SPEAK_CLEAN_VOICE_INSTRUCTIONS : SPEAK_JOBSITE_VOICE_INSTRUCTIONS;
}

export function speakSupportsInstructions(model: string): boolean {
  const name = (model || "").toLowerCase();
  return name.includes("gpt-4o-mini-tts") || name.includes("gpt-4o-tts");
}


/** Crew Talk playback. ElevenLabs voice ids are case-sensitive. */
export const ELEVENLABS_TTS_MODEL = "eleven_v4";

/** Junie Pell only. Thick, slow delivery on the existing voice id. */
export const JUNIE_PELL_VOICE_ID = "m2X69O7Xomk9219qo0Gy";

export const JUNIE_ELEVEN_VOICE_SETTINGS = {
  stability: 0.15,
  similarity_boost: 0.72,
  style: 1,
  speed: 0.64,
  use_speaker_boost: true,
} as const;

/**
 * Bodie Hale. If Voice Design is regenerated, swap this id and keep it
 * in lockstep with CrewTalkMember.voiceID.
 */
export const BODIE_HALE_VOICE_ID = "XVO6RhOYU9ZEKHFXrx6b";

export const BODIE_ELEVEN_VOICE_SETTINGS = {
  stability: 0,
  similarity_boost: 0.75,
  style: 0.8,
  speed: 0.9,
  use_speaker_boost: true,
} as const;

/** Kaylee (Gen Z). Light vocal fry and uptalk; natural pitch movement, not a flat read.
 *  Tuned on eleven_v3; eleven_v4 accepts the same settings (stability may be any value 0–1).
 */
export const GEN_Z_ELEVEN_VOICE_SETTINGS = {
  stability: 0,
  similarity_boost: 0.80,
  style: 0.50,
  speed: 1.02,
  use_speaker_boost: true,
} as const;

/** Tyler (Millennial). Warm, self-deprecating, slight mid-sentence lift.
 *  Tuned on eleven_v3; eleven_v4 accepts the same settings (stability may be any value 0–1).
 */
export const MILLENNIAL_ELEVEN_VOICE_SETTINGS = {
  stability: 0.5,
  similarity_boost: 0.78,
  style: 0.42,
  speed: 0.97,
  use_speaker_boost: true,
} as const;

/** Gary (Gen X). Dry, low, deadpan, unhurried.
 *  Tuned on eleven_v3; eleven_v4 accepts the same settings (stability may be any value 0–1).
 */
export const GEN_X_ELEVEN_VOICE_SETTINGS = {
  stability: 0.5,
  similarity_boost: 0.82,
  style: 0.36,
  speed: 0.90,
  use_speaker_boost: true,
} as const;

/** Jaxon (Gen Alpha). Bright, fast teen energy with lively pitch.
 *  Tuned on eleven_v3; eleven_v4 accepts the same settings (stability may be any value 0–1).
 */
export const GEN_ALPHA_ELEVEN_VOICE_SETTINGS = {
  stability: 0,
  similarity_boost: 0.76,
  style: 0.55,
  speed: 1.08,
  use_speaker_boost: true,
} as const;

/** Vernon Crandall. Crisp, weathered, articulate; measured pace for polysyllabic prose.
 *  Tuned on eleven_v3; eleven_v4 accepts the same settings (stability may be any value 0–1).
 */
export const VERNON_CRANDALL_ELEVEN_VOICE_SETTINGS = {
  stability: 0,
  similarity_boost: 0.78,
  style: 0.5,
  speed: 0.95,
  use_speaker_boost: true,
} as const;

/**
 * Voice actually synthesized for Vernon. Shipped builds send Bill ("Wise, Mature,
 * Balanced", an advertisement read), which sounded stiff. The server keeps
 * accepting Bill's id and renders Vernon with Chris ("Charming, Down-to-Earth",
 * casual conversational middle-aged American male) instead.
 */
export const VERNON_CRANDALL_SYNTH_VOICE_ID = "iP95p4xoKVk53GoZ742B";

/**
 * Rene Boudreaux (New Orleans, LA): "Drag Jackson", deep raspy African American Southern male
 * professional voice on eleven_v4 with Creative stability (0) and punchy conversational pace.
 */
export const RENE_BOUDREAUX_ELEVEN_VOICE_SETTINGS = {
  stability: 0,
  similarity_boost: 0.78,
  style: 0.62,
  speed: 0.99,
  use_speaker_boost: true,
} as const;

/**
 * Darlene Guidry (New Orleans, LA — St. Claude / Bywater): ElevenLabs Voice Library
 * "Jamicia - Louisiana Southern", an authentic African American Louisiana Southern female
 * voice with New Orleans influence, on eleven_v4 with Creative stability (0) and expressive style.
 */
export const DARLENE_GUIDRY_ELEVEN_VOICE_SETTINGS = {
  stability: 0,
  similarity_boost: 0.78,
  style: 0.68,
  speed: 0.99,
  use_speaker_boost: true,
} as const;

/**
 * Pre-upgrade Darlene voice id ("Jarin - Sarcastic and Raspy") still sent by TestFlight
 * build 322. Server accepts it and synthesizes with Jamicia ("gKryUNZzRDpaLbPZPsQp").
 */
export const DARLENE_GUIDRY_LEGACY_VOICE_ID = "lRGgBdmdfHYNiqPVpbiS";

/**
 * Ray Delgado (Ybor City, Tampa): voice designed for Beckify and saved as "Ray Delgado".
 * Creative stability (0) on eleven_v4 keeps him emotive; also the voice of the Drive
 * navigation pack.
 */
export const RAY_DELGADO_ELEVEN_VOICE_SETTINGS = {
  stability: 0,
  similarity_boost: 0.78,
  style: 0.5,
  speed: 0.97,
  use_speaker_boost: true,
} as const;

export const CREW_TALK_ELEVEN_VOICES = {
  bodieHale: "XVO6RhOYU9ZEKHFXrx6b",
  titoSolano: "goyf4sY4AqSvMIeO1hb5",
  juniePell: "m2X69O7Xomk9219qo0Gy",
  pearl: "xDnrPZyqSbomyfOcnNpu",
  sloaneMerritt: "qMmZtYs7EKOOIm0u211n",
  lupitaReyes: "iGXRQ0smdhSFlb6iV1Pr",
  humbertoArismendi: "IvXILleF0UhlyqiuUo87",
  // Mathieu Tremblay (Montréal French): "David - Deep Audiobook & Documentary", verified fr-quebec accent.
  mathieuTremblay: "cCYjmrGZaI86GUJ7F2Nn",
  // Steve Gagnon (vulgar Montréal joual): "Russ - Deep, Smooth and Articulate", verified fr-quebec accent.
  steveGagnon: "HKFOb9iktHA85uKXydRT",
  dreLacey: "MAPMuGNkK84YjEK5kMBn",
  // Vernon Crandall (Granville, NY): "Bill - Wise, Mature, Balanced", verified American male premade.
  vernonCrandall: "pqHfZKP75CvOlQylNhV4",
  // Rene Boudreaux (New Orleans, LA): "Drag Jackson", deep raspy Southern male professional voice.
  reneBoudreaux: "SHiZvifpX6NOyojATxRy",
  // Darlene Guidry (New Orleans, LA — St. Claude / Bywater): "Jamicia - Louisiana Southern", authentic Louisiana Southern / New Orleans female.
  darleneGuidry: "gKryUNZzRDpaLbPZPsQp",
  // Generation helpers (ElevenLabs premade voices): Jessica, Will, Roger.
  genZ: "cgSgspJ2msm6clMCkdW9",
  millennial: "bIHbv24MWmeRgasZH58o",
  genX: "CwhRBWXzGAHq8TQ4Fs17",
  // Jaxon (Gen Alpha): Liam, bright young premade.
  genAlpha: "TX3LPaxmHKxFdv7VOQHJ",
  // Ray Delgado (Ybor City, Tampa): retired master electrician, designed voice.
  rayDelgado: "DESKFuIe2uBJLpPcYIAH",
} as const;

/** Deterministic ElevenLabs seed for Sloane Merritt. Other crew voices omit seed. */
export const SLOANE_MERRITT_SEED = 50505;

const CREW_TALK_VOICE_IDS = new Set<string>(Object.values(CREW_TALK_ELEVEN_VOICES));

/** Crew Talk ids only. Client ids outside this set are rejected. */
const ELEVENLABS_SPEAK_ALLOWLIST = new Set<string>([
  ...CREW_TALK_VOICE_IDS,
  // Pre-restyle Junie voice: shipped TestFlight builds still send it.
  "tdK8noxHGTBqk6F18tbZ",
  // Pre-upgrade Darlene voice (Jarin): TestFlight build 322 still sends it; server remaps to Jamicia.
  DARLENE_GUIDRY_LEGACY_VOICE_ID,
]);

export function isElevenLabsVoiceId(raw: string): boolean {
  return /^[A-Za-z0-9]{16,30}$/.test(raw);
}

/**
 * ElevenLabs when the client sends an allowlisted Crew Talk voice,
 * an eleven_* model, or a provider-shaped id that must be rejected instead of
 * falling through to OpenAI. Built-in OpenAI voice names stay on the OpenAI path.
 */
export function shouldUseElevenLabsSpeak(voice: unknown, model: unknown): boolean {
  const voiceText = typeof voice === "string" ? voice.trim() : "";
  const modelText = typeof model === "string" ? model.trim().toLowerCase() : "";
  if (modelText === ELEVENLABS_TTS_MODEL || modelText.startsWith("eleven_")) return true;
  if (voiceText && ELEVENLABS_SPEAK_ALLOWLIST.has(voiceText)) return true;
  if (voiceText && isElevenLabsVoiceId(voiceText)) return true;
  return false;
}

/** Allowlisted ElevenLabs ids only. Case-sensitive. Unknown ids are not resolved. */
export function resolveElevenLabsVoiceId(voice: unknown): string | null {
  if (typeof voice !== "string") return null;
  const trimmed = voice.trim();
  if (!ELEVENLABS_SPEAK_ALLOWLIST.has(trimmed)) return null;
  return trimmed;
}

/** Any requested model (shipped builds still send eleven_v3) is coerced to eleven_v4. */
export function resolveElevenLabsModel(_model: unknown): string {
  return ELEVENLABS_TTS_MODEL;
}

/** ElevenLabs v3 audio tags ([coughs], [chuckles]...). Performed by eleven_v4 (as by eleven_v3); stripped for any other provider. */
export function stripAudioTags(text: string): string {
  return text.replace(/\[[^\]]{1,24}\]/g, "").replace(/\s+/g, " ").trim();
}
