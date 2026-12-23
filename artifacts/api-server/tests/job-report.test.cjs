const assert = require("node:assert/strict");
const { buildSync } = require("esbuild");
const path = require("node:path");

const out = buildSync({
  entryPoints: [path.join(__dirname, "../src/lib/jobReport.ts")],
  bundle: true, format: "cjs", platform: "node", write: false,
}).outputFiles[0].text;
const mod = { exports: {} };
new Function("module", "exports", out)(mod, mod.exports);
const { escapeTex, parseJobReport, jobReportTex } = mod.exports;

assert.equal(escapeTex("\\input{/etc/passwd} 50% $x_1 & #2"),
  "\\textbackslash{}input\\{/etc/passwd\\} 50\\% \\$x\\_1 \\& \\#2");
const job = parseJobReport({
  tool: "Voltage Drop", name: "Panel L1 & L2", basis: "NEC 210.19 informational", notes: "line one\n\n\\write18{rm}",
  date: "Dec 23, 2026", inputs: [{ label: "Length", value: "150 ft" }], outputs: [{ label: "[V] drop", value: "3.1 V ≤ 5% · 2 Ω · 30 °C" }],
});
assert.ok(job);
const tex = jobReportTex(job);
assert.ok(tex.includes("Panel L1 \\& L2"));
assert.ok(tex.includes("{}[V] drop"));
assert.ok(!tex.includes("\\write18"));
assert.equal(parseJobReport({ tool: "x" }), null);
assert.equal(parseJobReport({ ...job, inputs: [{ label: "a", value: 1 }] }), null);
if (process.argv[2]) require("node:fs").writeFileSync(process.argv[2], tex);
console.log("job-report ok");
