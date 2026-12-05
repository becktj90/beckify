"use strict";
/** App-level JSON errors: missing/malformed/oversized bodies and unexpected failures. */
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
const listen = (app) => new Promise((resolve) => { const s = http.createServer(app); s.listen(0, "127.0.0.1", () => resolve(s)); });
const call = async (server, p, init) => {
  const r = await fetch(`http://127.0.0.1:${server.address().port}${p}`, init);
  const text = await r.text();
  let json = null;
  try { json = JSON.parse(text); } catch { /* not JSON */ }
  return { status: r.status, type: r.headers.get("content-type") ?? "", json, text };
};
const expectJsonError = (r, status, error) => {
  assert.equal(r.status, status, r.text);
  assert.match(r.type, /^application\/json/);
  assert.deepEqual(r.json, { error });
};

(async () => {
  process.env.NODE_ENV = "production"; // plain pino, no pretty-print worker
  process.env.LOG_LEVEL = "silent";
  delete process.env.OPENAI_API_KEY;

  const app = (await bundle("src/app.ts")).default;
  const server = await listen(app);
  const review = (init) => call(server, "/api/review-calculation", { method: "POST", ...init });
  const jsonPost = (body) => review({ headers: { "content-type": "application/json" }, body });

  await t("review-calculation without a body returns the 400 JSON error", async () => {
    expectJsonError(await review({}), 400, "Invalid calculation payload.");
  });
  await t("malformed JSON returns a JSON 400 that does not echo the input", async () => {
    expectJsonError(await jsonPost('{"calculation": SECRET_INPUT'), 400, "Invalid JSON body.");
  });
  await t("oversized body returns a JSON 413", async () => {
    expectJsonError(await jsonPost(JSON.stringify({ calculation: "x".repeat(70 * 1024) })), 413, "Request body too large.");
  });
  await t("other client errors keep their status", async () => {
    const r = await review({ headers: { "content-type": "application/json; charset=latin9" }, body: "{}" });
    expectJsonError(r, 415, "Invalid request.");
  });
  server.close();

  const { errorHandler } = await bundle("src/middlewares/errorHandler.ts");
  const express = require("express");
  const failing = express();
  failing.get("/boom", () => { throw new Error("INTERNAL_DETAIL"); });
  failing.get("/upstream", () => { throw Object.assign(new Error("INTERNAL_DETAIL"), { status: 502 }); });
  failing.use(errorHandler);
  const failingServer = await listen(failing);

  await t("unexpected and 5xx errors return a generic JSON 500 without internals", async () => {
    for (const p of ["/boom", "/upstream"]) {
      const r = await call(failingServer, p);
      expectJsonError(r, 500, "Internal server error.");
      assert.ok(!r.text.includes("INTERNAL_DETAIL"));
    }
  });
  failingServer.close();

  console.log(`\n${pass} API error checks passed`);
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
