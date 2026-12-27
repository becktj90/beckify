"use strict";
/**
 * A TDR photo often shows a reflection with no distance printed beside it. The model answers null,
 * and the website then works the distance out from where the mark sits on the screen. JavaScript
 * reads Number(null) as 0, which would report a cable fault at 0 ft: at the tester's own leads.
 */
const assert = require("node:assert/strict");
const http = require("node:http");
const path = require("node:path");
const esbuild = require("esbuild");

const PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==";

/** What the model said, as the provider would send it. Nothing here goes to the network. */
function answerWith(analysis) {
  const real = globalThis.fetch;
  globalThis.fetch = async (url, init) => {
    if (!String(url).startsWith("https://api.openai.com/")) return real(url, init);
    return new Response(JSON.stringify({ choices: [{ finish_reason: "stop", message: { content: JSON.stringify(analysis) } }] }), {
      status: 200, headers: { "content-type": "application/json" },
    });
  };
  return () => { globalThis.fetch = real; };
}

(async () => {
  process.env.OPENAI_API_KEY = "test-only-not-a-key";
  delete process.env.TDR_VISION_PROVIDER;
  const result = await esbuild.build({
    absWorkingDir: path.join(__dirname, ".."), entryPoints: ["src/app.ts"], bundle: true,
    format: "cjs", platform: "node", target: "node20", write: false,
    external: ["pino", "pino-http", "express", "cors"], logLevel: "silent",
  });
  const module = { exports: {} };
  new Function("require", "module", "exports", result.outputFiles[0].text)(require, module, module.exports);
  const server = http.createServer(module.exports.default);
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));

  const restore = answerWith({
    screen: { vf: null, range: { value: "", unit: null }, impedance: { value: " ", unit: "ohm" }, confidence: null },
    events: [
      { label: "Open", polarity: "positive", distance_ft: null, distance_m: null, range_fraction: 0.42, confidence: 0.8 },
      { label: "Start of cable", polarity: "negative", distance_ft: 0, distance_m: "12.5", range_fraction: false, confidence: 0.9 },
    ],
  });
  try {
    const response = await fetch(`http://127.0.0.1:${server.address().port}/api/analyze-tdr`, {
      method: "POST", headers: { "content-type": "application/json" },
      body: JSON.stringify({ base64Image: PNG, mimeType: "image/png" }),
    });
    const body = await response.json();
    assert.equal(response.status, 200, JSON.stringify(body));
    const { screen, events } = body.analysis;
    assert.equal(events[0].distance_ft, null, "an unreadable distance must stay unreadable, not become 0 ft");
    assert.equal(events[0].distance_m, null);
    assert.equal(events[0].range_fraction, 0.42);
    assert.equal(screen.vf, null, "an unreadable velocity factor must not become 0");
    assert.equal(screen.range.value, null);
    assert.equal(screen.impedance.value, null);
    assert.equal(screen.confidence, 0.5, "no stated confidence is the middle, not zero");
    // Real numbers still come through, printed as text or not, and a true zero stays a zero.
    assert.equal(events[1].distance_ft, 0);
    assert.equal(events[1].distance_m, 12.5);
    assert.equal(events[1].range_fraction, null);
  } finally {
    restore();
    server.closeAllConnections?.();
    server.close();
  }
  console.log("tdr-unreadable-values ok");
})().catch((error) => { console.error(error); process.exit(1); });
