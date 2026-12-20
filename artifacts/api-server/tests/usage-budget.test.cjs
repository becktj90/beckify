"use strict";

/**
 * AI spend caps: charge/refund, env overrides, IPv6 /64, truncation, retries.
 * Run: node ./tests/usage-budget.test.cjs
 */

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const esbuild = require("esbuild");

/** `logged` collects every pino `info` payload so tests can read what would be written. */
async function loadBudget(logged = [], env = {}) {
  const result = await esbuild.build({
    absWorkingDir: path.join(__dirname, ".."),
    entryPoints: ["src/lib/usageBudget.ts"],
    bundle: true,
    format: "cjs",
    platform: "node",
    target: "node20",
    write: false,
    external: ["pino"],
    logLevel: "silent",
  });
  const module = { exports: {} };
  const fakePino = () => ({ info: (payload) => logged.push(payload), warn() {}, error() {}, debug() {} });
  const fakeRequire = (id) => (id === "pino" ? fakePino : require(id));
  const saved = {};
  for (const [k, v] of Object.entries(env)) { saved[k] = process.env[k]; process.env[k] = v; }
  const runner = new Function("require", "module", "exports", result.outputFiles[0].text);
  try {
    runner(fakeRequire, module, module.exports);
  } finally {
    for (const [k, v] of Object.entries(saved)) { if (v === undefined) delete process.env[k]; else process.env[k] = v; }
  }
  return module.exports;
}

async function main() {
  const budget = await loadBudget();
  const {
    chargeBudget,
    refundBudget,
    resetBudgetsForTests,
    clientKeyFromAddress,
    withRetries,
    isRetryableProviderError,
    OutputTruncatedError,
    ProviderStatusError,
    assertNotTruncated,
    textMaxOutputTokens,
    visionMaxOutputTokens,
    budgetLimit,
  } = budget;

  resetBudgetsForTests();
  delete process.env.AI_BUDGET_TEXT;
  assert.equal(budgetLimit("text"), 30);
  assert.equal(budgetLimit("vision"), 5);
  assert.equal(budgetLimit("eleven"), 8000);
  assert.equal(budgetLimit("openai"), 20);
  assert.equal(textMaxOutputTokens(), 1800);
  assert.equal(visionMaxOutputTokens(), 8192);

  process.env.AI_BUDGET_TEXT = "2";
  process.env.AI_TEXT_MAX_OUTPUT_TOKENS = "nope";
  assert.equal(textMaxOutputTokens(), 1800);
  const first = chargeBudget("text", "10.0.0.8", 1, 1_000);
  assert.equal(first.allowed, true);
  assert.equal(chargeBudget("text", "10.0.0.8", 1, 1_000).allowed, true);
  const blocked = chargeBudget("text", "10.0.0.8", 1, 1_000);
  assert.equal(blocked.allowed, false);
  assert.equal(blocked.used, 2);
  refundBudget("text", "10.0.0.8", 1, 1_000);
  assert.equal(chargeBudget("text", "10.0.0.8", 1, 1_000).allowed, true);
  refundBudget("text", "10.0.0.8", 100, 1_000);
  assert.equal(chargeBudget("text", "10.0.0.9", 1, 1_000).allowed, true);
  delete process.env.AI_BUDGET_TEXT;

  assert.equal(clientKeyFromAddress("203.0.113.9"), "203.0.113.9");
  assert.equal(clientKeyFromAddress("::ffff:203.0.113.9"), "203.0.113.9");
  const a = clientKeyFromAddress("2001:db8:1:2:3:4:5:6");
  const b = clientKeyFromAddress("2001:db8:1:2:aaaa:bbbb:cccc:dddd");
  assert.equal(a, b);
  assert.match(a, /::\/64$/);
  assert.notEqual(clientKeyFromAddress("2001:db8:1:3::1"), a);
  assert.equal(clientKeyFromAddress(""), "unknown");

  assert.throws(() => assertNotTruncated("length"), OutputTruncatedError);
  assert.throws(() => assertNotTruncated("max_tokens"), OutputTruncatedError);
  assert.doesNotThrow(() => assertNotTruncated("stop"));
  assert.equal(isRetryableProviderError(new OutputTruncatedError()), false);
  assert.equal(isRetryableProviderError(new ProviderStatusError(503)), true);
  assert.equal(isRetryableProviderError(new ProviderStatusError(400)), false);

  let calls = 0;
  const value = await withRetries(async () => {
    calls += 1;
    if (calls < 3) throw new ProviderStatusError(503);
    return "ok";
  }, { attempts: 3, delayMs: 0 });
  assert.equal(value, "ok");
  assert.equal(calls, 3);
  await assert.rejects(
    () => withRetries(async () => { throw new OutputTruncatedError(); }, { attempts: 3, delayMs: 0 }),
    OutputTruncatedError,
  );

  const src = path.join(__dirname, "..", "src");
  const speak = fs.readFileSync(path.join(src, "routes", "speak.ts"), "utf8");
  const translate = fs.readFileSync(path.join(src, "routes", "translate.ts"), "utf8");
  const review = fs.readFileSync(path.join(src, "routes", "review-calculation.ts"), "utf8");
  const vision = fs.readFileSync(path.join(src, "lib", "visionClient.ts"), "utf8");
  const nameplate = fs.readFileSync(path.join(src, "routes", "analyze-nameplate.ts"), "utf8");
  const panel = fs.readFileSync(path.join(src, "routes", "analyze-panel.ts"), "utf8");
  const tdr = fs.readFileSync(path.join(src, "routes", "analyze-tdr.ts"), "utf8");
  const prompt = fs.readFileSync(path.join(src, "prompts", "speakPrompt.ts"), "utf8");
  assert.match(speak, /MAX_REQUESTS_PER_WINDOW = 20/);
  assert.match(translate, /MAX_REQUESTS_PER_WINDOW = 30/);
  assert.match(prompt, /SPEAK_MAX_INPUT_CHARS = 500/);
  assert.match(review, /Object\.assign\(bucket/);
  assert.doesNotMatch(review, /return \{ \.\.\.bucket/);
  assert.match(review, /getClientKey/);
  assert.match(vision, /beginSharedVisionRequest/);
  assert.match(vision, /clientKeyFromAddress/);
  assert.match(nameplate, /beginSharedVisionRequest/);
  assert.match(panel, /beginSharedVisionRequest/);
  assert.match(tdr, /beginSharedVisionRequest/);
  assert.doesNotMatch(nameplate, /const rateBuckets/);
  assert.doesNotMatch(panel, /const rateBuckets/);
  assert.match(speak, /chargeBudget/);
  assert.match(translate, /chargeBudget\("text"/);

  // --- logs never carry the raw client address
  {
    const logged = [];
    const logBudget = await loadBudget(logged);
    const ipv4 = "203.0.113.9";
    const ipv6 = clientKeyFromAddress("2001:db8:1:2:3:4:5:6");
    logBudget.logAIUsage({ route: "/api/translate", kind: "text", outcome: "ok", units: 1, clientKey: ipv4 });
    logBudget.logAIUsage({ route: "/api/translate", kind: "text", outcome: "ok", units: 1, clientKey: ipv4 });
    logBudget.logAIUsage({ route: "/api/translate", kind: "text", outcome: "ok", units: 1, clientKey: "198.51.100.7" });
    logBudget.logAIUsage({ route: "/api/translate", kind: "text", outcome: "ok", units: 1, clientKey: ipv6 });
    logBudget.logAIUsage({ route: "/api/translate", kind: "text", outcome: "blocked" });
    assert.equal(logged.length, 5);
    assert.notEqual(logged[0].clientKey, ipv4, "raw IPv4 must not be logged");
    assert.match(logged[0].clientKey, /^[0-9a-f]{16}$/);
    assert.equal(logged[0].clientKey, logged[1].clientKey, "deterministic for the same client");
    assert.notEqual(logged[0].clientKey, logged[2].clientKey, "different clients differ");
    assert.notEqual(logged[3].clientKey, ipv6, "raw IPv6 /64 must not be logged");
    assert.match(logged[3].clientKey, /^[0-9a-f]{16}$/);
    assert.equal(logged[4].clientKey, "unknown");
    assert.ok(!JSON.stringify(logged).includes(ipv4));
    assert.ok(!JSON.stringify(logged).includes("198.51.100.7"));
    assert.equal(logged[0].route, "/api/translate");
    assert.equal(logged[0].outcome, "ok");
    assert.equal(logBudget.hashClientKeyForLog(ipv4), logged[0].clientKey);

    // Budget buckets still use the raw key: two clients, separate allowances.
    logBudget.resetBudgetsForTests();
    const limit = logBudget.budgetLimit("vision");
    for (let i = 0; i < limit; i += 1) assert.equal(logBudget.chargeBudget("vision", ipv4).allowed, true);
    assert.equal(logBudget.chargeBudget("vision", ipv4).allowed, false);
    assert.equal(logBudget.chargeBudget("vision", "198.51.100.7").allowed, true);

    // A pinned salt is stable across processes (here: two loads); the default per-process salt is random.
    const a = await loadBudget([], { AI_USAGE_LOG_SALT: "test-salt-one" });
    const b = await loadBudget([], { AI_USAGE_LOG_SALT: "test-salt-one" });
    const c = await loadBudget([], { AI_USAGE_LOG_SALT: "test-salt-two" });
    assert.equal(a.hashClientKeyForLog(ipv4), b.hashClientKeyForLog(ipv4));
    assert.notEqual(a.hashClientKeyForLog(ipv4), c.hashClientKeyForLog(ipv4));
    const d = await loadBudget();
    const e = await loadBudget();
    assert.notEqual(d.hashClientKeyForLog(ipv4), e.hashClientKeyForLog(ipv4), "random salt per process");
  }

  console.log("usage-budget.test.cjs: ok");
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
