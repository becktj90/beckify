import { execFile } from "node:child_process";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { promisify } from "node:util";
import { Router, type IRouter } from "express";
import { jobReportTex, parseJobReport } from "../lib/jobReport.js";

const run = promisify(execFile);
const router: IRouter = Router();
const WINDOW_MS = 15 * 60 * 1000;
const MAX_PER_WINDOW = 20;
const buckets = new Map<string, { count: number; resetAt: number }>();
let busy = false;

router.post("/report/pdf", async (req, res) => {
  const job = parseJobReport(req.body);
  if (!job) return res.status(400).json({ error: "Invalid job report." });

  const key = req.ip || req.socket.remoteAddress || "unknown";
  const now = Date.now();
  let bucket = buckets.get(key);
  if (!bucket || bucket.resetAt <= now) bucket = { count: 0, resetAt: now + WINDOW_MS };
  bucket.count += 1;
  buckets.set(key, bucket);
  if (buckets.size > 10_000) buckets.clear();
  // One TeX run at a time: the VM is small.
  if (bucket.count > MAX_PER_WINDOW || busy) {
    res.setHeader("Retry-After", busy ? "5" : String(Math.ceil((bucket.resetAt - now) / 1000)));
    return res.status(429).json({ error: "Report service is busy. Try again shortly." });
  }

  busy = true;
  let dir: string | undefined;
  try {
    dir = await mkdtemp(path.join(tmpdir(), "report-"));
    await writeFile(path.join(dir, "report.tex"), jobReportTex(job), "utf8");
    await run(
      process.env["XELATEX_BIN"] ?? "xelatex",
      ["-no-shell-escape", "-interaction=nonstopmode", "-halt-on-error", "report.tex"],
      { cwd: dir, timeout: 45_000, maxBuffer: 4 * 1024 * 1024 },
    );
    const pdf = await readFile(path.join(dir, "report.pdf"));
    res.setHeader("Content-Type", "application/pdf");
    res.setHeader("Cache-Control", "no-store");
    res.setHeader("Content-Disposition", 'attachment; filename="beckify-job-report.pdf"');
    return res.status(200).send(pdf);
  } catch (error) {
    // Never log job content or TeX output.
    const code = (error as NodeJS.ErrnoException).code;
    req.log?.warn({ code }, "job report failed");
    return res.status(503).json({ error: "PDF report is unavailable right now." });
  } finally {
    busy = false;
    if (dir) await rm(dir, { recursive: true, force: true }).catch(() => {});
  }
});

export default router;
