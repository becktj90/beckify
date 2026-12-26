"use strict";

/**
 * Crew Talk speak routes ElevenLabs voice ids / eleven_v3 without embedding a key.
 * Run: node ./tests/crew-talk-speak.test.cjs
 */

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const src = path.join(__dirname, "..", "src");
const speakRoute = fs.readFileSync(path.join(src, "routes", "speak.ts"), "utf8");
const speakPrompt = fs.readFileSync(path.join(src, "prompts", "speakPrompt.ts"), "utf8");
// ElevenLabs (the default Crew Talk provider) lives in its own module.
const elevenProvider = fs.readFileSync(path.join(src, "voice", "elevenLabs.ts"), "utf8");
const engine = fs.readFileSync(path.join(src, "voice", "engine.ts"), "utf8");

assert.match(speakPrompt, /ELEVENLABS_TTS_MODEL = "eleven_v4"/);
assert.match(speakPrompt, /bodieHale: "XVO6RhOYU9ZEKHFXrx6b"/);
assert.match(speakPrompt, /titoSolano: "goyf4sY4AqSvMIeO1hb5"/);
assert.match(speakPrompt, /juniePell: "m2X69O7Xomk9219qo0Gy"/);
assert.match(speakPrompt, /pearl: "xDnrPZyqSbomyfOcnNpu"/);
assert.match(speakPrompt, /sloaneMerritt: "qMmZtYs7EKOOIm0u211n"/);
assert.match(speakPrompt, /lupitaReyes: "iGXRQ0smdhSFlb6iV1Pr"/);
assert.match(speakPrompt, /shouldUseElevenLabsSpeak/);
assert.match(speakPrompt, /resolveElevenLabsVoiceId/);

assert.match(elevenProvider, /ELEVENLABS_API_KEY/);
assert.match(elevenProvider, /api\.elevenlabs\.io\/v1\/text-to-speech/);
assert.match(elevenProvider, /model_id: ELEVENLABS_TTS_MODEL/);
assert.match(elevenProvider, /voice_settings/);
assert.match(speakPrompt, /JUNIE_PELL_VOICE_ID = "m2X69O7Xomk9219qo0Gy"/);
assert.match(speakPrompt, /stability: 0\.15/);
assert.match(speakPrompt, /similarity_boost: 0\.72/);
assert.match(speakPrompt, /style: 1/);
assert.match(speakPrompt, /speed: 0\.64/);
assert.match(elevenProvider, /JUNIE_ELEVEN_VOICE_SETTINGS/);
assert.match(speakPrompt, /BODIE_HALE_VOICE_ID = "XVO6RhOYU9ZEKHFXrx6b"/);
assert.match(speakPrompt, /stability: 0,/);
assert.match(speakPrompt, /similarity_boost: 0\.75/);
assert.match(speakPrompt, /style: 0\.8/);
assert.match(speakPrompt, /speed: 0\.9/);
assert.match(speakPrompt, /CrewTalkMember\.voiceID/);
assert.match(elevenProvider, /BODIE_ELEVEN_VOICE_SETTINGS/);
assert.match(speakPrompt, /GEN_Z_ELEVEN_VOICE_SETTINGS/);
assert.match(speakPrompt, /MILLENNIAL_ELEVEN_VOICE_SETTINGS/);
assert.match(speakPrompt, /GEN_X_ELEVEN_VOICE_SETTINGS/);
assert.match(speakPrompt, /GEN_ALPHA_ELEVEN_VOICE_SETTINGS/);
assert.match(speakPrompt, /GEN_Z_ELEVEN_VOICE_SETTINGS = \{[\s\S]*?stability: 0,/);
assert.match(speakPrompt, /MILLENNIAL_ELEVEN_VOICE_SETTINGS = \{[\s\S]*?stability: 0\.5,/);
assert.match(elevenProvider, /CREW_TALK_ELEVEN_VOICES\.genZ/);
assert.match(elevenProvider, /GEN_Z_ELEVEN_VOICE_SETTINGS/);


assert.match(speakRoute, /shouldUseElevenLabsSpeak/);
assert.match(speakRoute, /https:\/\/api\.openai\.com\/v1\/audio\/speech/);
assert.match(speakRoute, /OPENAI_API_KEY/);

assert.doesNotMatch(speakRoute, /sk_[A-Za-z0-9]{8,}/);
assert.doesNotMatch(speakRoute, /xi-api-key":\s*"[^"]+"/);
assert.doesNotMatch(elevenProvider, /sk_[A-Za-z0-9]{8,}/);
assert.doesNotMatch(elevenProvider, /xi-api-key":\s*"[^"]+"/);
// ElevenLabs is the default; the free engine only when explicitly opted in.
assert.match(engine, /raw === "kokoro" \? "kokoro" : "elevenlabs"/);
assert.doesNotMatch(speakRoute, /ELEVENLABS_API_KEY/);
assert.doesNotMatch(speakPrompt, /sk_[A-Za-z0-9]{8,}/);

const banned = ["comedy", "stoner", "smart-ass", "florida", "profanity"];
const crewBlock = speakPrompt.slice(speakPrompt.indexOf("CREW_TALK_ELEVEN_VOICES"));
for (const word of banned) {
  assert.equal(crewBlock.toLowerCase().includes(word), false, word);
}

console.log("crew-talk-speak.test.cjs: ok");

// Tito nonverbal cues: eleven_v3 performs [coughs]; OpenAI fallback never reads brackets aloud.
assert.match(speakPrompt, /export function stripAudioTags/);
assert.match(speakRoute, /text: stripAudioTags\(text\) \|\| text/);
assert.match(speakPrompt, /never read the brackets aloud/);
{
  const m = speakPrompt.match(/return text\.replace\((\/.*?\/g), ""\)/);
  assert.ok(m, "stripAudioTags regex present");
  const re = eval(m[1]);
  assert.equal("[coughs] ¡Mira, asere! Corta eso.".replace(re, "").replace(/\s+/g, " ").trim(), "¡Mira, asere! Corta eso.");
}

// Humberto Arismendi (Venezuelan, Caracas; speaks both directions) voice is allowlisted.
assert.match(speakPrompt, /humbertoArismendi: "IvXILleF0UhlyqiuUo87"/);

// Dre Lacey (East Oakland, ES->EN) voice is allowlisted.
assert.match(speakPrompt, /dreLacey: "MAPMuGNkK84YjEK5kMBn"/);

// Vernon Crandall (Granville, NY, ES/FR->EN) voice and settings are allowlisted.
assert.match(speakPrompt, /vernonCrandall: "pqHfZKP75CvOlQylNhV4"/);
assert.match(speakPrompt, /VERNON_CRANDALL_ELEVEN_VOICE_SETTINGS = \{\s*stability: 0,\s*similarity_boost: 0\.78,\s*style: 0\.5,\s*speed: 0\.95,\s*use_speaker_boost: true,/);

// Rene Boudreaux (New Orleans, LA, ES/FR->EN) voice and settings are allowlisted.
assert.match(speakPrompt, /reneBoudreaux: "SHiZvifpX6NOyojATxRy"/);
assert.match(speakPrompt, /RENE_BOUDREAUX_ELEVEN_VOICE_SETTINGS = \{\s*stability: 0,\s*similarity_boost: 0\.78,\s*style: 0\.62,\s*speed: 0\.99,\s*use_speaker_boost: true,/);

// Darlene Guidry (New Orleans St. Claude / Bywater, ES/FR->EN) voice and settings are allowlisted (with build-322 legacy remap).
assert.match(speakPrompt, /darleneGuidry: "gKryUNZzRDpaLbPZPsQp"/);
assert.match(speakPrompt, /DARLENE_GUIDRY_LEGACY_VOICE_ID = "lRGgBdmdfHYNiqPVpbiS"/);
assert.match(speakPrompt, /DARLENE_GUIDRY_ELEVEN_VOICE_SETTINGS = \{\s*stability: 0,\s*similarity_boost: 0\.78,\s*style: 0\.68,\s*speed: 0\.99,\s*use_speaker_boost: true,/);
assert.doesNotMatch(speakPrompt, /yvh7AEPIKjR3FJta17EZ/);

// Ray Delgado's designed voice is allowlisted with server-side settings.
assert.match(speakPrompt, /rayDelgado: "DESKFuIe2uBJLpPcYIAH"/);
assert.match(speakPrompt, /RAY_DELGADO_ELEVEN_VOICE_SETTINGS = \{\s*stability: 0,\s*similarity_boost: 0\.78,\s*style: 0\.5,\s*speed: 0\.97,\s*use_speaker_boost: true,/);
assert.match(elevenProvider, /RAY_DELGADO_ELEVEN_VOICE_SETTINGS/);

// Gen Z, Millennial, Gen X helpers use distinct ElevenLabs premade voices and are allowlisted.
assert.match(speakPrompt, /genZ: "cgSgspJ2msm6clMCkdW9"/);
assert.match(speakPrompt, /millennial: "bIHbv24MWmeRgasZH58o"/);
assert.match(speakPrompt, /genX: "CwhRBWXzGAHq8TQ4Fs17"/);
assert.doesNotMatch(speakPrompt, /yvh7AEPIKjR3FJta17EZ/);

assert.match(speakPrompt, /genAlpha: "TX3LPaxmHKxFdv7VOQHJ"/);
