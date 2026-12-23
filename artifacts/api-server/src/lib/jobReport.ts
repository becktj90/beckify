/** Server-owned LaTeX job report. Clients send data only, never TeX. */
export type ReportRow = { label: string; value: string };
export type JobReport = {
  tool: string;
  name: string;
  basis: string;
  notes: string;
  date: string;
  inputs: ReportRow[];
  outputs: ReportRow[];
};

const MAX_ROWS = 80;

function text(value: unknown, max: number): string | null {
  if (value === undefined || value === null) return "";
  if (typeof value !== "string" || value.length > max) return null;
  return value;
}

function rows(value: unknown): ReportRow[] | null {
  if (!Array.isArray(value) || value.length > MAX_ROWS) return null;
  const out: ReportRow[] = [];
  for (const item of value) {
    const label = text((item as ReportRow | null)?.label, 120);
    const content = text((item as ReportRow | null)?.value, 600);
    if (!label || content === null) return null;
    out.push({ label, value: content });
  }
  return out;
}

export function parseJobReport(body: unknown): JobReport | null {
  if (!body || typeof body !== "object") return null;
  const b = body as Record<string, unknown>;
  const tool = text(b["tool"], 120);
  const name = text(b["name"], 160);
  const basis = text(b["basis"], 1200);
  const notes = text(b["notes"], 4000);
  const date = text(b["date"], 60);
  const inputs = rows(b["inputs"]);
  const outputs = rows(b["outputs"]);
  if (!tool || !name || basis === null || notes === null || date === null || !inputs || !outputs) return null;
  return { tool, name, basis, notes, date, inputs, outputs };
}

const SPECIAL: Record<string, string> = {
  "\\": "\\textbackslash{}", "{": "\\{", "}": "\\}", "$": "\\$", "&": "\\&",
  "#": "\\#", "%": "\\%", "_": "\\_", "^": "\\textasciicircum{}", "~": "\\textasciitilde{}",
  "\u2126": "\\ensuremath{\\Omega}", "\u03A9": "\\ensuremath{\\Omega}", "µ": "\\ensuremath{\\mu}", "μ": "\\ensuremath{\\mu}",
  "φ": "\\ensuremath{\\varphi}", "Δ": "\\ensuremath{\\Delta}", "θ": "\\ensuremath{\\theta}", "π": "\\ensuremath{\\pi}",
  "η": "\\ensuremath{\\eta}", "λ": "\\ensuremath{\\lambda}", "√": "\\ensuremath{\\surd}", "≤": "\\ensuremath{\\leq}",
  "≥": "\\ensuremath{\\geq}", "≈": "\\ensuremath{\\approx}", "×": "\\ensuremath{\\times}", "÷": "\\ensuremath{\\div}",
  "±": "\\ensuremath{\\pm}", "°": "\\ensuremath{^{\\circ}}", "²": "\\ensuremath{^{2}}", "³": "\\ensuremath{^{3}}",
  "→": "\\ensuremath{\\rightarrow}", "∠": "\\ensuremath{\\angle}", "−": "\\ensuremath{-}",
};

export function escapeTex(value: string): string {
  return Array.from(value.replace(/[\u0000-\u0008\u000B-\u001F\u007F]/g, ""))
    .map((c) => SPECIAL[c] ?? c)
    .join("")
    .replace(/\t/g, " ");
}

/** One line of input text becomes one paragraph; blank lines are dropped. */
function paragraphs(value: string): string {
  return value.split("\n").map((l) => l.trim()).filter(Boolean).map(escapeTex).join("\\par\n");
}

function table(title: string, data: ReportRow[]): string {
  if (data.length === 0) return "";
  const body = data
    .map((r) => `{}${escapeTex(r.label)} & ${escapeTex(r.value.replace(/\n/g, " "))} \\\\`)
    .join("\n");
  return `\\section*{${title}}
\\begin{longtable}{@{}>{\\raggedright\\arraybackslash}p{0.40\\textwidth}>{\\raggedright\\arraybackslash}p{0.54\\textwidth}@{}}
\\toprule
${body}
\\bottomrule
\\end{longtable}
`;
}

export function jobReportTex(job: JobReport): string {
  return `\\documentclass[11pt]{article}
\\usepackage[margin=0.9in]{geometry}
\\usepackage{fontspec,array,longtable,booktabs}
\\setlength{\\parindent}{0pt}
\\setlength{\\parskip}{4pt}
\\begin{document}
{\\small BECKIFY JOB REPORT}\\par
{\\LARGE\\bfseries ${escapeTex(job.name.replace(/\n/g, " "))}}\\par
${escapeTex(job.tool)}${job.date ? ` \\hfill ${escapeTex(job.date)}` : ""}\\par
\\hrule
${table("Results", job.outputs)}${table("Inputs", job.inputs)}${job.basis.trim() ? `\\section*{Code and method}\n${paragraphs(job.basis)}\n` : ""}${job.notes.trim() ? `\\section*{Notes}\n${paragraphs(job.notes)}\n` : ""}
\\vfill
{\\footnotesize Reference and calculation aid, not a stamped design. Verify against the adopted code edition, manufacturer data and the authority having jurisdiction.}
\\end{document}
`;
}
