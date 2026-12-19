"use strict";

/**
 * Crew Talk Auto-detect: pure routing helpers, per-language crew resolution,
 * POST /api/translate (sourceLanguage "auto", mocked providers) and
 * POST /api/translate/transcribe validation + happy/empty paths.
 * Run: node ./tests/translate-auto.test.cjs
 */

const assert = require("node:assert/strict");
const http = require("node:http");
const path = require("node:path");
const esbuild = require("esbuild");

async function bundle(entry) {
  const result = await esbuild.build({
    absWorkingDir: path.join(__dirname, ".."), entryPoints: [entry], bundle: true,
    format: "cjs", platform: "node", target: "node20", write: false,
    external: ["pino", "pino-http", "express", "cors"], logLevel: "silent",
  });
  const module = { exports: {} };
  new Function("require", "module", "exports", result.outputFiles[0].text)(require, module, module.exports);
  return module.exports;
}

let pass = 0;
const t = async (name, fn) => { await fn(); pass++; console.log("  PASS ", name); };

(async () => {
  const P = await bundle("src/prompts/translatePrompt.ts");

  await t("isAutoTranslateRequest", () => {
    for (const v of ["auto", "AUTO", " auto ", "auto-detect", "autodetect", "Auto_Detect"]) assert.equal(P.isAutoTranslateRequest(v), true, v);
    assert.equal(P.isAutoTranslateRequest("en", "auto"), true);
    for (const v of ["en", "es", "fr-CA", "", undefined, null, 5]) assert.equal(P.isAutoTranslateRequest(v), false, String(v));
  });

  await t("normalizePartnerLanguage", () => {
    assert.equal(P.normalizePartnerLanguage(undefined), "es");
    assert.equal(P.normalizePartnerLanguage("es"), "es");
    assert.equal(P.normalizePartnerLanguage("es-MX"), "es");
    assert.equal(P.normalizePartnerLanguage("fr"), "fr");
    assert.equal(P.normalizePartnerLanguage("fr-CA"), "fr");
    assert.equal(P.normalizePartnerLanguage("FR_ca"), "fr");
    assert.equal(P.normalizePartnerLanguage("de"), "es");
    assert.equal(P.normalizePartnerLanguage(undefined, "fr"), "fr");
    assert.equal(P.normalizePartnerLanguage(undefined, "es"), "es");
    assert.equal(P.normalizePartnerLanguage(undefined, "ja"), "es");
    assert.equal(P.normalizePartnerLanguage("", "fr"), "fr");
    assert.equal(P.normalizePartnerLanguage("es", "fr"), "es"); // partnerLanguage wins
  });

  await t("resolveAutoDirection", () => {
    assert.deepEqual(P.resolveAutoDirection("es", "fr"), { detectedSource: "es", direction: "es-to-en", targetLanguage: "en" });
    assert.deepEqual(P.resolveAutoDirection("fr", "es"), { detectedSource: "fr", direction: "fr-to-en", targetLanguage: "en" });
    assert.equal(P.resolveAutoDirection("fr-CA", "es").direction, "fr-to-en");
    assert.deepEqual(P.resolveAutoDirection("en", "es"), { detectedSource: "en", direction: "en-to-es", targetLanguage: "es" });
    assert.deepEqual(P.resolveAutoDirection("en", "fr"), { detectedSource: "en", direction: "en-to-fr", targetLanguage: "fr" });
    assert.equal(P.resolveAutoDirection("en-US", "fr-CA").direction, "en-to-fr");
    assert.equal(P.resolveAutoDirection("en").direction, "en-to-es");
    assert.equal(P.resolveAutoDirection("ja", "es"), null);
    assert.equal(P.resolveAutoDirection("", "es"), null);
  });

  await t("parseDetectedLanguageJSON", () => {
    assert.equal(P.parseDetectedLanguageJSON('{"language":"en"}'), "en");
    assert.equal(P.parseDetectedLanguageJSON('{"language":"es"}'), "es");
    assert.equal(P.parseDetectedLanguageJSON('{"language":"fr"}'), "fr");
    assert.equal(P.parseDetectedLanguageJSON('{"language":"fr-CA"}'), "fr");
    assert.equal(P.parseDetectedLanguageJSON('{"language":" ES_mx "}'), "es");
    assert.equal(P.parseDetectedLanguageJSON('```json\n{"language":"fr"}\n```'), "fr");
    assert.equal(P.parseDetectedLanguageJSON('{"lang":"en"}'), "en");
    assert.equal(P.parseDetectedLanguageJSON('{"language":"de"}'), null);
    assert.equal(P.parseDetectedLanguageJSON('{"language":5}'), null);
    assert.equal(P.parseDetectedLanguageJSON("not json"), null);
    assert.equal(P.parseDetectedLanguageJSON(""), null);
    assert.equal(P.parseDetectedLanguageJSON(null), null);
    assert.equal(P.parseDetectedLanguageJSON("{}"), null);
  });

  await t("detector prompt covers the three languages and jobsite slang", () => {
    const p = P.AUTO_DETECT_LANGUAGE_SYSTEM_PROMPT;
    for (const m of ["English", "Spanish", "Canadian French", "Québécois", "joual", "breaker", "conduit", "tabarnak", "pantoute", "faque"]) assert.ok(p.includes(m), m);
    assert.match(p, /JSON/);
  });

  await t("per-language crew resolution", () => {
    const crews = { crew: "bodieHale", englishCrew: "juniePell", spanishCrew: "humbertoArismendi", frenchCrew: "steveGagnon" };
    assert.equal(P.resolveTranslateCrews("es-to-en", crews).personaCrew, "juniePell");
    assert.equal(P.resolveTranslateCrews("fr-to-en", crews).resolvedCrew, "juniePell");
    assert.equal(P.resolveTranslateCrews("en-to-es", crews).spanishCrew, "humbertoArismendi");
    assert.equal(P.resolveTranslateCrews("en-to-es", crews).resolvedCrew, "humbertoArismendi");
    const fr = P.resolveTranslateCrews("en-to-fr", crews);
    assert.equal(fr.frenchCrew, "steveGagnon");
    assert.equal(fr.resolvedCrew, "steveGagnon");
    assert.equal(fr.personaCrew, null);
    // Fallback to legacy `crew`.
    assert.equal(P.resolveTranslateCrews("es-to-en", { crew: "pearl" }).personaCrew, "pearl");
    assert.equal(P.resolveTranslateCrews("en-to-es", { crew: "humberto" }).spanishCrew, "humbertoArismendi");
    assert.equal(P.resolveTranslateCrews("en-to-fr", { crew: "steve" }).frenchCrew, "steveGagnon");
    // Unknown / missing.
    assert.equal(P.resolveTranslateCrews("en-to-fr", {}).frenchCrew, "mathieuTremblay");
    assert.equal(P.resolveTranslateCrews("en-to-es", {}).resolvedCrew, null);
    assert.equal(P.resolveTranslateCrews("es-to-en", { englishCrew: "nobody" }).personaCrew, null);
    // Persona prompt for the resolved direction.
    assert.match(P.crewPersonaSystemPrompt("juniePell", "fr"), /Canadian French/);
  });

  // ---- HTTP: mocked providers ------------------------------------------------
  process.env.OPENAI_API_KEY = "test-key";
  const app = (await bundle("src/app.ts")).default;
  const server = await new Promise((r) => { const s = http.createServer(app); s.listen(0, "127.0.0.1", () => r(s)); });
  const base = `http://127.0.0.1:${server.address().port}`;
  const realFetch = global.fetch;
  const openaiCalls = [];
  let detectReply = '{"language":"en"}';
  let transcribeReply = { text: "Where's the breaker?" };
  global.fetch = async (url, init) => {
    if (typeof url === "string" && url.startsWith("https://api.openai.com/")) {
      openaiCalls.push({ url, init });
      if (url.endsWith("/audio/transcriptions")) {
        return new Response(JSON.stringify(transcribeReply), { status: 200, headers: { "content-type": "application/json" } });
      }
      const body = JSON.parse(init.body);
      const isDetect = body.max_tokens === 24;
      const content = isDetect
        ? detectReply
        : JSON.stringify({ translation: "hola", dialect: "x", personaLine: "persona hola" });
      return new Response(JSON.stringify({ choices: [{ finish_reason: "stop", message: { content } }] }), { status: 200, headers: { "content-type": "application/json" } });
    }
    return realFetch(url, init);
  };
  const post = (p, body) => realFetch(base + p, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) }).then(async (r) => ({ status: r.status, json: await r.json().catch(() => ({})) }));

  try {
    await t("auto: Spanish -> es-to-en with englishCrew persona", async () => {
      detectReply = '{"language":"es"}'; openaiCalls.length = 0;
      const r = await post("/api/translate", { text: "Pásame el breaker", sourceLanguage: "auto", partnerLanguage: "fr", crew: "bodieHale", englishCrew: "juniePell", spanishCrew: "humbertoArismendi", frenchCrew: "steveGagnon" });
      assert.equal(r.status, 200);
      assert.equal(r.json.sourceLanguage, "es");
      assert.equal(r.json.targetLanguage, "en");
      assert.equal(r.json.detectedSource, "es");
      assert.equal(r.json.resolvedDirection, "es-to-en");
      assert.equal(r.json.autoDetected, true);
      assert.equal(r.json.resolvedCrew, "juniePell");
      assert.equal(r.json.personaCrew, "juniePell");
      assert.equal(openaiCalls.length, 2);
      const det = JSON.parse(openaiCalls[0].init.body);
      assert.equal(det.temperature, 0); assert.equal(det.max_tokens, 24);
      assert.deepEqual(det.response_format, { type: "json_object" });
      assert.match(JSON.parse(openaiCalls[1].init.body).messages[0].content, /Junie|Spanish/i);
    });
    await t("auto: Québécois French -> fr-to-en", async () => {
      detectReply = '{"language":"fr-CA"}';
      const r = await post("/api/translate", { text: "Tabarnak, le breaker saute pantoute", sourceLanguage: "auto", englishCrew: "pearl" });
      assert.equal(r.status, 200);
      assert.equal(r.json.resolvedDirection, "fr-to-en");
      assert.equal(r.json.sourceLanguage, "fr");
      assert.equal(r.json.targetLanguage, "en");
      assert.equal(r.json.resolvedCrew, "pearl");
    });
    await t("auto: English + partner es / fr / targetLanguage fallback", async () => {
      detectReply = '{"language":"en"}';
      let r = await post("/api/translate", { text: "Where is the panel?", sourceLanguage: "auto", spanishCrew: "humbertoArismendi", frenchCrew: "steveGagnon" });
      assert.equal(r.json.resolvedDirection, "en-to-es");
      assert.equal(r.json.targetLanguage, "es");
      assert.equal(r.json.resolvedCrew, "humbertoArismendi");
      r = await post("/api/translate", { text: "Where is the panel?", sourceLanguage: "auto", partnerLanguage: "fr-CA", spanishCrew: "humbertoArismendi", frenchCrew: "steveGagnon" });
      assert.equal(r.json.resolvedDirection, "en-to-fr");
      assert.equal(r.json.targetLanguage, "fr");
      assert.equal(r.json.detectedSource, "en");
      assert.equal(r.json.resolvedCrew, "steveGagnon");
      r = await post("/api/translate", { text: "Where is the panel?", sourceLanguage: "auto", targetLanguage: "fr", crew: "steveGagnon" });
      assert.equal(r.json.resolvedDirection, "en-to-fr");
      assert.equal(r.json.resolvedCrew, "steveGagnon");
    });
    await t("auto: via direction field; unusable detector reply -> 502", async () => {
      detectReply = '{"language":"de"}';
      const r = await post("/api/translate", { text: "Wo ist der Schalter?", direction: "auto" });
      assert.equal(r.status, 502);
    });
    await t("manual directions are unchanged (no detector call, no auto fields)", async () => {
      openaiCalls.length = 0;
      const r = await post("/api/translate", { text: "Where is the panel?", sourceLanguage: "en", targetLanguage: "es" });
      assert.equal(r.status, 200);
      assert.equal(openaiCalls.length, 1);
      assert.equal(r.json.autoDetected, undefined);
      assert.equal(r.json.resolvedDirection, undefined);
      assert.equal(r.json.sourceLanguage, "en");
      assert.equal((await post("/api/translate", { text: "x", sourceLanguage: "de", targetLanguage: "es" })).status, 400);
    });

    // ---- transcribe ----
    const audio = Buffer.from("fake-m4a-bytes").toString("base64");
    await t("transcribe: validation", async () => {
      openaiCalls.length = 0;
      assert.equal((await post("/api/translate/transcribe", {})).status, 400);
      assert.equal((await post("/api/translate/transcribe", { audioBase64: "" })).status, 400);
      assert.equal((await post("/api/translate/transcribe", { audioBase64: 42 })).status, 400);
      assert.equal((await post("/api/translate/transcribe", { audioBase64: "!!not base64!!" })).status, 400);
      assert.equal((await post("/api/translate/transcribe", { audioBase64: audio, mimeType: "text/plain" })).status, 415);
      assert.equal((await post("/api/translate/transcribe", { audioBase64: audio, mimeType: "video/mp4" })).status, 415);
      assert.equal((await post("/api/translate/transcribe", { audioBase64: audio, mimeType: 7 })).status, 415);
      const big = Buffer.alloc(4 * 1024 * 1024 + 1, 1).toString("base64");
      const r = await post("/api/translate/transcribe", { audioBase64: big, mimeType: "audio/m4a" });
      assert.equal(r.status, 413);
      assert.equal(openaiCalls.length, 0, "validation failures never reach the provider");
    });
    await t("transcribe: success returns text and sends multipart to OpenAI", async () => {
      openaiCalls.length = 0; transcribeReply = { text: "  Where's the breaker?  " };
      const r = await post("/api/translate/transcribe", { audioBase64: audio, mimeType: "audio/mp4", filename: "clip.m4a" });
      assert.equal(r.status, 200);
      assert.deepEqual(r.json, { task: "transcribe", provider: "openai", model: "gpt-4o-mini-transcribe", text: "Where's the breaker?" });
      const call = openaiCalls[0];
      assert.equal(call.url, "https://api.openai.com/v1/audio/transcriptions");
      assert.ok(call.init.body instanceof FormData);
      assert.equal(call.init.body.get("model"), "gpt-4o-mini-transcribe");
      assert.match(call.init.body.get("prompt"), /Canadian French/);
      assert.equal(call.init.body.get("file").name, "clip.m4a");
      const ok = await post("/api/translate/transcribe", { audioBase64: "data:audio/webm;base64," + audio, mimeType: "audio/webm;codecs=opus" });
      assert.equal(ok.status, 200);
    });
    await t("transcribe: empty transcript -> 422; missing key -> 503", async () => {
      transcribeReply = { text: "   " };
      const r = await post("/api/translate/transcribe", { audioBase64: audio });
      assert.equal(r.status, 422);
      assert.equal(r.json.error, "No speech was heard in the recording.");
      delete process.env.OPENAI_API_KEY;
      assert.equal((await post("/api/translate/transcribe", { audioBase64: audio })).status, 503);
      process.env.OPENAI_API_KEY = "test-key";
    });
  } finally {
    global.fetch = realFetch;
    server.close();
  }
  console.log(`translate-auto: ${pass} passed`);
})().catch((e) => { console.error(e); process.exit(1); });
