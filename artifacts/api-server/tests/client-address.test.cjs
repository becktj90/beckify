"use strict";
/**
 * Every limit on this server is counted per client address. Fly Proxy ends X-Forwarded-For with the
 * app's own public address, so taking the last entry would put every visitor in one shared bucket.
 */
const assert = require("node:assert/strict");
const http = require("node:http");
const path = require("node:path");
const esbuild = require("esbuild");

const APP_ADDRESS = "66.241.125.10";
const HOSTS = ["FLY_APP_NAME", "VERCEL"];

/** The real app as it starts on one host. `trust proxy` is read once, when the app is built. */
async function startApp(host) {
  for (const name of HOSTS) delete process.env[name];
  if (host) process.env[host] = "1";
  const result = await esbuild.build({
    absWorkingDir: path.join(__dirname, ".."), entryPoints: ["src/app.ts"], bundle: true,
    format: "cjs", platform: "node", target: "node20", write: false,
    external: ["pino", "pino-http", "express", "cors"], logLevel: "silent",
  });
  const module = { exports: {} };
  new Function("require", "module", "exports", result.outputFiles[0].text)(require, module, module.exports);
  const server = http.createServer(module.exports.default);
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  return server;
}

/** Rooms allow 12 per address. Returns the statuses of `count` requests. */
async function createRooms(server, forwardedFor, count) {
  const statuses = [];
  for (let i = 0; i < count; i += 1) {
    const r = await fetch(`http://127.0.0.1:${server.address().port}/api/rooms`, {
      method: "POST",
      headers: { "content-type": "application/json", ...(forwardedFor ? { "x-forwarded-for": forwardedFor } : {}) },
      body: JSON.stringify({ language: "en" }),
    });
    await r.arrayBuffer();
    statuses.push(r.status);
  }
  return statuses;
}

let pass = 0;
async function on(host, name, fn) {
  const server = await startApp(host);
  try { await fn(server); } finally { server.close(); }
  pass += 1;
  console.log("  PASS ", name);
}

(async () => {
  process.env.NODE_ENV = "production";
  process.env.LOG_LEVEL = "silent";

  await on("FLY_APP_NAME", "Fly: one visitor's limit does not use up another's", async (server) => {
    const first = await createRooms(server, `203.0.113.5, ${APP_ADDRESS}`, 13);
    assert.equal(first.at(-1), 429, "the thirteenth room from one address is refused");
    assert.deepEqual(await createRooms(server, `198.51.100.7, ${APP_ADDRESS}`, 1), [201]);
  });

  await on("FLY_APP_NAME", "Fly: a made-up address in front does not buy a new limit", async (server) => {
    const statuses = [];
    for (let i = 0; i < 13; i += 1) {
      statuses.push(...await createRooms(server, `192.0.2.${i}, 203.0.113.5, ${APP_ADDRESS}`, 1));
    }
    assert.equal(statuses.at(-1), 429);
  });

  await on("VERCEL", "Vercel: the last forwarded address is the visitor", async (server) => {
    const first = await createRooms(server, "203.0.113.5", 13);
    assert.equal(first.at(-1), 429);
    assert.deepEqual(await createRooms(server, "198.51.100.7", 1), [201]);
  });

  await on(null, "No known host: forwarded addresses are ignored", async (server) => {
    const statuses = [];
    for (let i = 0; i < 13; i += 1) statuses.push(...await createRooms(server, `192.0.2.${i}`, 1));
    assert.equal(statuses.at(-1), 429);
  });

  console.log(`client-address: ${pass} passed`);
  process.exit(0);
})().catch((error) => { console.error(error); process.exit(1); });
