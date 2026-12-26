"use strict";

/**
 * WP-110: ElevenLabs speak allowlist.
 * Unknown voices fail before any provider call. Client voice knobs are ignored.
 * ElevenLabs is the default Crew Talk provider (CREW_VOICE_PROVIDER unset); this file pins it.
 * The opt-in free-engine path is covered by crew-voice-engine.test.cjs.
 * Run: node ./tests/speak-allowlist.test.cjs
 */

const assert = require("node:assert/strict");
const http = require("node:http");
const path = require("node:path");

const CREW = {
  bodieHale: "XVO6RhOYU9ZEKHFXrx6b",
  titoSolano: "goyf4sY4AqSvMIeO1hb5",
  juniePell: "m2X69O7Xomk9219qo0Gy",
  pearl: "xDnrPZyqSbomyfOcnNpu",
  sloaneMerritt: "qMmZtYs7EKOOIm0u211n",
  lupitaReyes: "iGXRQ0smdhSFlb6iV1Pr",
  mathieuTremblay: "cCYjmrGZaI86GUJ7F2Nn",
  vernonCrandall: "pqHfZKP75CvOlQylNhV4",
  reneBoudreaux: "SHiZvifpX6NOyojATxRy",
  darleneGuidry: "gKryUNZzRDpaLbPZPsQp",
  steveGagnon: "HKFOb9iktHA85uKXydRT",
  genZ: "cgSgspJ2msm6clMCkdW9",
  millennial: "bIHbv24MWmeRgasZH58o",
  genX: "CwhRBWXzGAHq8TQ4Fs17",
  genAlpha: "TX3LPaxmHKxFdv7VOQHJ",
  rayDelgado: "DESKFuIe2uBJLpPcYIAH",
};
/** Retired voice id. It was allowlisted before and must now fail before any provider call. */
const RETIRED_VOICE = "uYsaRSYDSuxmtyipO9Qt";
const BODIE_SETTINGS = {
  stability: 0,
  similarity_boost: 0.75,
  style: 0.8,
  speed: 0.9,
  use_speaker_boost: true,
};
const JUNIE_SETTINGS = {
  stability: 0.15,
  similarity_boost: 0.72,
  style: 1,
  speed: 0.64,
  use_speaker_boost: true,
};
const GEN_Z_SETTINGS = {
  stability: 0,
  similarity_boost: 0.80,
  style: 0.50,
  speed: 1.02,
  use_speaker_boost: true,
};
const MILLENNIAL_SETTINGS = {
  stability: 0.5,
  similarity_boost: 0.78,
  style: 0.42,
  speed: 0.97,
  use_speaker_boost: true,
};
const GEN_X_SETTINGS = {
  stability: 0.5,
  similarity_boost: 0.82,
  style: 0.36,
  speed: 0.90,
  use_speaker_boost: true,
};
const GEN_ALPHA_SETTINGS = {
  stability: 0,
  similarity_boost: 0.76,
  style: 0.55,
  speed: 1.08,
  use_speaker_boost: true,
};
const VERNON_SETTINGS = {
  stability: 0,
  similarity_boost: 0.78,
  style: 0.5,
  speed: 0.95,
  use_speaker_boost: true,
};
const RENE_SETTINGS = {
  stability: 0,
  similarity_boost: 0.78,
  style: 0.62,
  speed: 0.99,
  use_speaker_boost: true,
};
const DARLENE_SETTINGS = {
  stability: 0,
  similarity_boost: 0.78,
  style: 0.68,
  speed: 0.99,
  use_speaker_boost: true,
};

const calls = [];

function installFetchMock() {
  global.fetch = async (url, init) => {
    const href = String(url);
    if (!href.startsWith("https://api.elevenlabs.io/") && !href.startsWith("https://api.openai.com/")) {
      throw new Error(`unexpected provider url ${href}`);
    }
    calls.push({ url: href, init });
    const bytes = Uint8Array.from([0x49, 0x44, 0x33, 0x04]);
    return new Response(bytes, {
      status: 200,
      headers: { "Content-Type": "audio/mpeg" },
    });
  };
}

function postJson(port, body) {
  const payload = JSON.stringify(body);
  return new Promise((resolve, reject) => {
    const req = http.request(
      {
        hostname: "127.0.0.1",
        port,
        path: "/speak",
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Content-Length": Buffer.byteLength(payload),
        },
      },
      (res) => {
        const chunks = [];
        res.on("data", (chunk) => chunks.push(chunk));
        res.on("end", () => {
          const raw = Buffer.concat(chunks);
          let json = null;
          try {
            json = JSON.parse(raw.toString("utf8"));
          } catch {
            json = null;
          }
          resolve({ status: res.statusCode, headers: res.headers, raw, json });
        });
      },
    );
    req.on("error", reject);
    req.write(payload);
    req.end();
  });
}

async function loadSpeakRouter() {
  const esbuild = require("esbuild");
  const result = await esbuild.build({
    absWorkingDir: path.join(__dirname, ".."),
    entryPoints: ["src/routes/speak.ts"],
    bundle: true,
    format: "cjs",
    platform: "node",
    target: "node20",
    write: false,
    external: ["express", "pino", "pino-pretty", "thread-stream"],
    logLevel: "silent",
  });
  const code = result.outputFiles[0].text;
  const module = { exports: {} };
  const runner = new Function("require", "module", "exports", code);
  runner(require, module, module.exports);
  const router = module.exports.default || module.exports;
  if (typeof router !== "function") {
    throw new Error("speak router did not export a function");
  }
  return router;
}

function listen(app) {
  return new Promise((resolve) => {
    const server = app.listen(0, "127.0.0.1", () => resolve(server));
  });
}

async function expectUnknown(port, body) {
  const before = calls.length;
  const res = await postJson(port, { text: "Breaker is off.", ...body });
  assert.equal(res.status, 400, JSON.stringify(res.json));
  assert.deepEqual(res.json, { error: "Unknown voice." });
  assert.equal(calls.length, before, "provider was called for an unknown voice");
  assert.equal(res.headers["x-beckify-tts-cacheable"], undefined);
}

const CLIENT_KNOBS = {
  model: "eleven_turbo_v2_5",
  stability: 0.99,
  similarity_boost: 0.11,
  similarityBoost: 0.12,
  style: 0.13,
  speed: 1.2,
  seed: 1,
};

async function speakEleven(port, voice, synthVoice = voice) {
  const before = calls.length;
  const res = await postJson(port, {
    text: "Panel is dead.",
    voice,
    ...CLIENT_KNOBS,
  });
  assert.equal(res.status, 200, JSON.stringify(res.json));
  assert.equal(calls.length, before + 1);
  assert.equal(res.headers["x-beckify-tts-cacheable"], "1");
  assert.equal(res.headers["x-beckify-tts-model"], "eleven_v4");
  const call = calls[calls.length - 1];
  const payload = JSON.parse(call.init.body);
  assert.equal(payload.model_id, "eleven_v4");
  assert.equal(payload.text, "Panel is dead.");
  assert.match(call.url, new RegExp(`/text-to-speech/${encodeURIComponent(synthVoice.trim())}\\?`));
  assert.equal(call.init.headers["xi-api-key"], process.env.ELEVENLABS_API_KEY);
  return payload;
}

async function main() {
  installFetchMock();
  process.env.ELEVENLABS_API_KEY = "wp110-test-key";
  process.env.OPENAI_API_KEY = "wp110-test-key";
  delete process.env.CREW_VOICE_PROVIDER;
  delete process.env.CREW_VOICE_FALLBACK;

  const express = require("express");
  const router = await loadSpeakRouter();
  const app = express();
  app.use(express.json());
  app.use(router);
  const server = await listen(app);
  const port = server.address().port;

  try {
    delete process.env.ELEVENLABS_API_KEY;
    await expectUnknown(port, { voice: "AbCdEfGhIjKlMnOpQrSt", model: "eleven_v3" });
    process.env.ELEVENLABS_API_KEY = "wp110-test-key";

    await expectUnknown(port, { voice: "AbCdEfGhIjKlMnOpQrSt" });
    await expectUnknown(port, { voice: "alloy", model: "eleven_multilingual_v2" });
    await expectUnknown(port, { voice: "uYsaRSYDSuxmtyipO9QT", model: "eleven_v3" });
    await expectUnknown(port, { model: "eleven_v3" });
    await expectUnknown(port, { voice: "not-a-crew-voice", model: "eleven_flash_v2_5" });
    await expectUnknown(port, { voice: `  ${RETIRED_VOICE.toLowerCase()}  `, model: "eleven_v3" });
    await expectUnknown(port, { voice: RETIRED_VOICE });
    await expectUnknown(port, { voice: RETIRED_VOICE, model: "eleven_v3" });

    const bodie = await speakEleven(port, `  ${CREW.bodieHale}  `);
    assert.deepEqual(bodie.voice_settings, BODIE_SETTINGS);
    assert.equal(bodie.seed, undefined);
    assert.equal(calls[calls.length - 1].url.includes(CREW.bodieHale), true);
    const bodieOverride = await postJson(port, {
      text: "Panel is dead.",
      voice: CREW.bodieHale,
      model: "eleven_v3",
      stability: 0.99,
      similarity_boost: 0.1,
      style: 0.1,
      speed: 1.4,
    });
    assert.equal(bodieOverride.status, 200, JSON.stringify(bodieOverride.json));
    const bodiePayload = JSON.parse(calls[calls.length - 1].init.body);
    assert.deepEqual(bodiePayload.voice_settings, BODIE_SETTINGS);

    const tito = await speakEleven(port, CREW.titoSolano);
    assert.equal(tito.voice_settings, undefined);
    assert.equal(tito.seed, undefined);

    const lupita = await speakEleven(port, CREW.lupitaReyes);
    assert.equal(lupita.voice_settings, undefined);
    assert.equal(lupita.seed, undefined);
    assert.equal(calls[calls.length - 1].url.includes(CREW.lupitaReyes), true);

    // Mathieu Tremblay (Montréal French): allowlisted id, French text passes through to eleven_v3 untouched.
    const frText = "Peux-tu m'apporter plus de fil, là ?";
    const mathieuBefore = calls.length;
    const mathieu = await postJson(port, {
      text: frText,
      voice: CREW.mathieuTremblay,
      crew: "mathieuTremblay",
      language: "fr-CA",
      model: "eleven_v3",
      ...CLIENT_KNOBS,
    });
    assert.equal(mathieu.status, 200, JSON.stringify(mathieu.json));
    assert.equal(calls.length, mathieuBefore + 1);
    assert.equal(mathieu.headers["x-beckify-tts-language"], "fr");
    assert.equal(mathieu.headers["x-beckify-tts-provider"], "elevenlabs");
    const mathieuCall = calls[calls.length - 1];
    assert.match(mathieuCall.url, new RegExp(`/text-to-speech/${CREW.mathieuTremblay}\\?`));
    const mathieuPayload = JSON.parse(mathieuCall.init.body);
    assert.equal(mathieuPayload.text, frText);
    assert.equal(mathieuPayload.voice_settings, undefined);
    assert.equal(mathieuPayload.seed, undefined);

    // Steve Gagnon (vulgar Montréal joual): his own allowlisted ElevenLabs voice, distinct from Mathieu's.
    assert.notEqual(CREW.steveGagnon, CREW.mathieuTremblay);
    const steveText = "Crisse, apporte-moi plus de fil, tabarnak !";
    const steveBefore = calls.length;
    const steve = await postJson(port, {
      text: steveText,
      voice: CREW.steveGagnon,
      crew: "steveGagnon",
      language: "fr-CA",
      model: "eleven_v3",
      ...CLIENT_KNOBS,
    });
    assert.equal(steve.status, 200, JSON.stringify(steve.json));
    assert.equal(calls.length, steveBefore + 1);
    assert.equal(steve.headers["x-beckify-tts-language"], "fr");
    assert.equal(steve.headers["x-beckify-tts-provider"], "elevenlabs");
    const steveCall = calls[calls.length - 1];
    assert.match(steveCall.url, new RegExp(`/text-to-speech/${CREW.steveGagnon}\\?`));
    assert.doesNotMatch(steveCall.url, new RegExp(CREW.mathieuTremblay));
    const stevePayload = JSON.parse(steveCall.init.body);
    assert.equal(stevePayload.text, steveText);
    assert.equal(stevePayload.voice_settings, undefined);
    assert.equal(stevePayload.seed, undefined);

    const junie = await speakEleven(port, CREW.juniePell);
    assert.deepEqual(junie.voice_settings, JUNIE_SETTINGS);
    assert.equal(junie.seed, undefined);

    const pearl = await speakEleven(port, CREW.pearl);
    assert.equal(pearl.voice_settings, undefined);
    assert.equal(pearl.seed, undefined);

    const sloane = await speakEleven(port, CREW.sloaneMerritt);
    assert.equal(sloane.voice_settings, undefined);
    assert.equal(sloane.seed, 50505);

    const kaylee = await speakEleven(port, CREW.genZ);
    assert.deepEqual(kaylee.voice_settings, GEN_Z_SETTINGS);
    const tylerOverride = await postJson(port, {
      text: "Need more wire.",
      voice: CREW.millennial,
      model: "eleven_v3",
      stability: 0.99,
      style: 0.1,
      speed: 1.4,
    });
    assert.equal(tylerOverride.status, 200, JSON.stringify(tylerOverride.json));
    const tylerPayload = JSON.parse(calls[calls.length - 1].init.body);
    assert.deepEqual(tylerPayload.voice_settings, MILLENNIAL_SETTINGS);
    const gary = await speakEleven(port, CREW.genX);
    assert.deepEqual(gary.voice_settings, GEN_X_SETTINGS);
    const jaxon = await speakEleven(port, CREW.genAlpha);
    assert.deepEqual(jaxon.voice_settings, GEN_ALPHA_SETTINGS);
    const vernon = await speakEleven(port, CREW.vernonCrandall, "iP95p4xoKVk53GoZ742B");
    assert.deepEqual(vernon.voice_settings, VERNON_SETTINGS);
    assert.equal(vernon.seed, undefined);
    // Shipped builds still send Bill's id; the server renders Vernon with Chris.
    const vernonUrl = calls[calls.length - 1].url;
    assert.match(vernonUrl, /\/text-to-speech\/iP95p4xoKVk53GoZ742B\?/);
    assert.doesNotMatch(vernonUrl, /pqHfZKP75CvOlQylNhV4/);
    assert.equal(vernonUrl.includes("yvh7AEPIKjR3FJta17EZ"), false);
    const vernonByKey = await postJson(port, { text: "Bring more wire.", crew: "vernonCrandall" });
    assert.equal(vernonByKey.status, 200, JSON.stringify(vernonByKey.json));
    assert.match(calls[calls.length - 1].url, /\/text-to-speech\/iP95p4xoKVk53GoZ742B\?/);

    const rene = await speakEleven(port, CREW.reneBoudreaux);
    assert.deepEqual(rene.voice_settings, RENE_SETTINGS);
    assert.equal(rene.seed, undefined);
    const reneUrl = calls[calls.length - 1].url;
    assert.match(reneUrl, /\/text-to-speech\/SHiZvifpX6NOyojATxRy\?/);
    assert.equal(reneUrl.includes("yvh7AEPIKjR3FJta17EZ"), false);

    const darlene = await speakEleven(port, CREW.darleneGuidry);
    assert.deepEqual(darlene.voice_settings, DARLENE_SETTINGS);
    assert.equal(darlene.seed, undefined);
    const darleneUrl = calls[calls.length - 1].url;
    assert.match(darleneUrl, /\/text-to-speech\/gKryUNZzRDpaLbPZPsQp\?/);
    assert.equal(darleneUrl.includes("yvh7AEPIKjR3FJta17EZ"), false);


    const longRetiredBefore = calls.length;
    const longRetired = await postJson(port, {
      text: "a".repeat(600),
      voice: RETIRED_VOICE,
      model: "eleven_v3",
    });
    assert.equal(longRetired.status, 400, JSON.stringify(longRetired.json));
    assert.equal(calls.length, longRetiredBefore);

    const atLimit = await speakEleven(port, CREW.bodieHale);
    assert.deepEqual(atLimit.voice_settings, BODIE_SETTINGS);
    const atLimitBefore = calls.length;
    const fiveHundred = await postJson(port, {
      text: "c".repeat(500),
      voice: CREW.sloaneMerritt,
      model: "eleven_v3",
    });
    assert.equal(fiveHundred.status, 200, JSON.stringify(fiveHundred.json));
    assert.equal(calls.length, atLimitBefore + 1);
    assert.equal(JSON.parse(calls[calls.length - 1].init.body).seed, 50505);

    const tooLongBefore = calls.length;
    const tooLong = await postJson(port, {
      text: "b".repeat(501),
      voice: CREW.bodieHale,
      model: "eleven_v3",
    });
    assert.equal(tooLong.status, 413);
    assert.deepEqual(tooLong.json, { error: "Text must be 500 characters or fewer." });
    assert.equal(calls.length, tooLongBefore);

    const tooLongSloane = await postJson(port, {
      text: "d".repeat(600),
      voice: CREW.sloaneMerritt,
      model: "eleven_v3",
    });
    assert.equal(tooLongSloane.status, 413);
    assert.equal(calls.length, tooLongBefore);

    const openaiBefore = calls.length;
    const openai = await postJson(port, {
      text: "Hello site.",
      voice: "alloy",
      model: "gpt-4o-mini-tts",
      stability: 0.2,
      similarity_boost: 0.3,
      speed: 1.1,
      seed: 99,
    });
    assert.equal(openai.status, 200, JSON.stringify(openai.json));
    assert.equal(openai.headers["x-beckify-tts-cacheable"], undefined);
    assert.equal(calls.length, openaiBefore + 1);
    const openaiCall = calls[calls.length - 1];
    assert.match(openaiCall.url, /^https:\/\/api\.openai\.com\/v1\/audio\/speech$/);
    const openaiPayload = JSON.parse(openaiCall.init.body);
    assert.equal(openaiPayload.voice, "alloy");
    assert.equal(openaiPayload.model, "gpt-4o-mini-tts");
    assert.equal("seed" in openaiPayload, false);
    assert.equal("voice_settings" in openaiPayload, false);
  } finally {
    await new Promise((resolve, reject) => server.close((err) => (err ? reject(err) : resolve())));
  }

  // TestFlight build 322 still sends Jarin's legacy id; verify server remaps to Jamicia on a fresh router.
  const app2 = express();
  app2.use(express.json());
  app2.use(await loadSpeakRouter());
  const server2 = await listen(app2);
  try {
    const port2 = server2.address().port;
    const darleneLegacy = await speakEleven(port2, "lRGgBdmdfHYNiqPVpbiS", "gKryUNZzRDpaLbPZPsQp");
    assert.deepEqual(darleneLegacy.voice_settings, DARLENE_SETTINGS);
    assert.match(calls[calls.length - 1].url, /\/text-to-speech\/gKryUNZzRDpaLbPZPsQp\?/);
    assert.doesNotMatch(calls[calls.length - 1].url, /lRGgBdmdfHYNiqPVpbiS/);
  } finally {
    await new Promise((resolve, reject) => server2.close((err) => (err ? reject(err) : resolve())));
  }

  console.log("speak-allowlist.test.cjs: ok");
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
