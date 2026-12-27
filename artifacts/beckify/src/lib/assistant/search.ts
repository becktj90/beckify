import { TOOLS, TOOL_ALIASES, REFERENCE_TABLES } from "@/data/toolbox-tools.mjs";

export type AssistantDocument = { id: string; title: string; description: string; href: string; tags: string[]; concepts: string[]; kind: "tool" | "page" | "reference" };
export type SearchResult = AssistantDocument & { score: number; matched: string[] };

const STOPWORDS = new Set(["the", "and", "for", "with", "using", "from", "use", "a", "an", "to", "of", "in", "on", "or", "is", "are", "this", "that", "into", "per"]);
const significantWords = (text: string) =>
  Array.from(new Set(text.toLowerCase().split(/[^a-z0-9.]+/).filter((word) => word.length > 2 && !STOPWORDS.has(word))));

/**
 * A handful of the busiest tools get hand-picked synonyms — abbreviations,
 * code references, and field jargon a title/description won't naturally
 * contain (e.g. "310.16" for the ampacity table, "awg" for wire sizing).
 * Everything else is still fully searchable on its title and description
 * alone; this only adds extra ways to find the few tools people search for
 * by a name other than their own.
 */
const EXTRA_TAGS: Record<string, string[]> = {
  "ohms-law": ["ohms law", "v i r"],
  "magnetic-circuit": ["reluctance", "mmf", "flux", "air gap", "fringing", "magnetostatics", "ampere", "magnetic circuit"],
  "transient-circuits": ["rc transient", "rl transient", "rlc transient", "overdamped", "underdamped", "time constant", "source free"],
  "phasor-diagram": ["phasor", "voltage triangle", "current triangle", "polar", "delta wye", "lead lag", "power factor"],
  "voltage-drop": ["feeder", "branch", "wire", "awg", "distance"],
  "conduit-fill": ["emt", "raceway", "chapter 9", "40 percent"],
  "wire-size-ampacity": ["wire size", "ampacity", "awg", "derating", "310.16", "termination"],
  "transformer": ["kva", "primary", "secondary", "450.3", "transformer sizing", "xfmr", "note 1", "corner-grounded", "high-leg", "zig-zag", "open delta", "buck-boost", "autotransformer", "k-factor"],
  "transformer-design": ["corner-grounded", "high-leg", "orange", "480Y", "brown", "nema 3r", "buck-boost", "zig-zag", "open delta"],
  "transformer-sizing": ["kva", "primary", "secondary", "450.3"],
  "conductors": ["voltage drop", "ampacity", "awg", "310.16", "mv cable", "lighting"],
  "motor": ["fla", "430.248", "430.250", "horsepower"],
  "on-site-power": ["ups", "generator", "hybrid", "bess"],
  "megger-tdr-analyzer": ["megger", "tdr", "cable", "open", "short", "fault locating", "velocity factor"],
  "emp-emc-shielding": ["emp", "emc", "hemp", "faraday", "shielding", "skin depth", "aperture", "cage", "esd", "61000", "62305"],
  "panel-power-study": ["panel schedule", "ocr", "breaker", "series", "poles", "circuit class", "main rating", "positions", "demand factor", "diversity factor"],
  "heater-wizard": ["nichrome", "kanthal", "resistance wire", "wye", "delta", "industrial heater", "duct heater", "immersion heater", "coil", "awg"],
  "solar-wizard": ["solar", "photovoltaic", "pv", "panel tilt", "azimuth", "peak sun hours", "battery storage", "bess", "array sizing", "orientation"],
  "analog-design-workbench": ["op amp", "lead network", "lead compensator", "sallen key", "analog computer"],
  "noise-snr": ["johnson noise", "thermal noise", "shot noise", "snr", "noise figure", "signal to noise"],
  "linear-regulator": ["lm317", "ldo", "dropout", "heatsink", "junction temperature"],
  "instrumentation-amp": ["inamp", "instrumentation amplifier", "difference amplifier", "cmrr"],
  "adc-dac": ["adc", "dac", "lsb", "nyquist", "quantization"],
  "motor-speed": ["motor", "slip", "synchronous speed", "torque", "rpm", "poles"],
  "resistor-color-code": ["resistor", "color code", "bands", "tolerance"],
  "equipment-ground": ["egc", "equipment ground", "250.122", "grounding conductor"],
  "receptacle-circuit": ["receptacle", "outlets per circuit", "180 va", "branch circuit"],
  "lightning-protection": ["lightning", "nfpa 780", "rolling sphere", "air terminals", "down conductors"],
  "solenoid-design": ["solenoid", "coil", "magnetic field", "inductance", "plunger force"],
  "flexible-cable": ["flexible cord", "so cord", "type w", "portable cable", "400.5"],
  "cable-tray": ["cable tray", "cable ladder", "392.22", "tray fill"],
  "control-panel": ["ul 508a", "control panel", "control transformer", "fault current", "disconnect"],
  "control-strategies": ["pid", "mpc", "control strategy", "bang-bang", "adrc"],
  "electronics-bench": ["breadboard", "breadboard generator", "electronics lab", "electronics bench", "schematic", "solderless", "jumper", "resistor color band", "thevenin", "norton", "rc step", "rl step", "kirchhoff", "series rlc"],
  "semiconductor-iv": ["shockley", "diode iv", "bjt", "mosfet", "nmos", "q-point", "square law", "device physics"],
  "fiber-link": ["numerical aperture", "fiber optic", "acceptance angle", "link budget", "palais"],
  "gaussian-beam": ["gaussian beam", "rayleigh range", "beam waist", "confocal", "saleh teich"],
  "lp-optimizer": ["linear programming", "simplex", "feasible region", "blending", "product mix", "operations research"],
  "number-base-converter": ["hex", "hexadecimal", "decimal", "octal", "binary", "radix", "two's complement", "bit field", "nibble"],
  "io-list-generator": ["io list", "i/o list", "ethercat", "beckhoff", "el1819", "plc io", "channel list", "card slot", "io-link", "controllogix", "compactlogix", "et 200sp", "generic io", "instrument takeoff", "tag suffix", "control zone"],
  "signal-scaling": ["4-20ma", "4-20 mA", "signal scaling", "process value", "transmitter", "engineering units", "live zero", "pt100", "raw counts", "4 to 20", "square root", "dp flow"],
  "ebus-budget": ["ebus", "e-bus", "rack current", "el9410", "milliamp budget", "coupler current"],
  "modbus-address": ["modbus", "40001", "400001", "holding register", "function code", "coil address", "pdu"],
  "plc-timer-preset": ["ton", "tof", "rto", "timer preset", "timebase", "plc timer"],
  "pitch-hum-identifier": ["hum", "60 hz", "50 hz", "120 hz", "mains", "pitch", "autocorrelation", "transformer buzz"],
  "audio-spectrum-analyzer": ["fft", "spectrum", "harmonics", "audio analyzer", "hann", "peak hold"],
  "sound-level-meter": ["spl", "dbfs", "a-weighting", "leq", "sound level", "noise meter"],
  "lux-light-meter": ["lux", "light meter", "photometer", "flicker", "led retrofit", "luminance"],
  "nema-wiring": ["nema 5-15", "5-15", "nema 5-20", "nema 6-20", "l5-30", "l14-30", "twist lock", "color code", "200.6", "250.119", "receptacle"],
  "cable-schedule": ["cable schedule", "cable id", "tray", "conductor count", "xlsx"],
  "battery-bank": ["battery bank", "depth of discharge", "lfp", "lifepo4", "agm", "series parallel", "backup duration", "c-rate"],
  "ebike-drivetrain": ["ebike", "e-bike", "sprocket", "torque", "range", "wh per mile", "battery designer"],
  "motor-nameplate": ["motor nameplate", "430.32", "430.52", "fla", "locked rotor", "service factor", "ocr"],
  "building-load": ["load calculation", "nec 220", "220.42", "220.45", "demand factor", "feeder load", "service load", "worksheet"],
  "load-calculation-worksheet": ["load calculation", "nec 220", "220.42", "220.45", "220.82", "demand factor", "worksheet"],
  "torque-lookup": ["torque", "lug", "terminal", "ul 486", "in-lb", "tightening torque", "split bolt"],
  "wire-colors": ["wire color", "nec 200.6", "250.119", "110.15", "high-leg", "ul 508a", "yellow interlock", "control panel"],
};

/**
 * The toolbox tool/reference registry (scripts/generate-sitemap.mjs's source
 * of truth) drives this list directly, so a tool can never again exist on
 * the site without being searchable — previously this file hand-maintained
 * its own copy that drifted to 8 of 44 real tools.
 */
const TOOL_DOCUMENTS: AssistantDocument[] = [
  ...TOOLS.map(([slug, title, description, anchor]) => ({
    id: slug,
    title,
    description,
    href: `/toolbox/classic/#${anchor}`,
    tags: [...significantWords(title), ...(EXTRA_TAGS[slug] ?? [])],
    concepts: significantWords(description).slice(0, 8),
    kind: "tool" as const,
  })),
  ...TOOL_ALIASES.map(([slug, title, description, anchor]) => ({
    id: slug,
    title,
    description,
    href: `/toolbox/classic/#${anchor}`,
    tags: [...significantWords(title), ...(EXTRA_TAGS[slug] ?? [])],
    concepts: significantWords(description).slice(0, 8),
    kind: "tool" as const,
  })),
];

const REFERENCE_DOCUMENTS: AssistantDocument[] = REFERENCE_TABLES.map(([slug, title, description, anchor]) => ({
  id: slug,
  title,
  description,
  href: `/toolbox/classic/#${anchor}`,
  tags: Array.from(new Set([...significantWords(title), ...(EXTRA_TAGS[slug] ?? [])])),
  concepts: significantWords(description).slice(0, 8),
  kind: "reference" as const,
}));

/** Pages outside the toolbox registry: the rest of the Beckify site. */
const PAGE_DOCUMENTS: AssistantDocument[] = [
  { id: "control-systems", title: "Control System Toolbox", description: "Undergraduate servo analysis: plant modeling, open- vs closed-loop P control, root locus, lead compensators, PID with Ziegler–Nichols and anti-windup, Bode GM/PM/ωb, and state-feedback pole placement.", href: "/control-systems/", tags: ["control systems", "bode", "root locus", "pid", "lqr", "kalman", "mpc", "state space", "lead compensator", "ziegler nichols", "anti-windup", "type number", "kv", "phase margin", "pole placement"], concepts: ["feedback", "dynamics", "stability", "optimal control", "compensator"], kind: "page" },
  { id: "battery-designer", title: "Battery Pack Designer", description: "Beckify visual pack layout for e-bike and custom lithium builds: paint cells into series groups, hit a parallel target, inspect the pack in 3D, and read live voltage, capacity, energy, and C-rate.", href: "/toolbox/classic/#sec-ebike-tools", tags: ["battery designer", "battery pack designer", "pack layout", "series parallel", "cell layout", "ebike battery", "e-bike pack", "18650 layout", "21700", "3d"], concepts: ["battery", "pack layout", "e-bike", "cells", "3d"], kind: "page" },
  { id: "projects", title: "Projects & Build Logs", description: "Hands-on engineering builds, including the Vespa P200E EV conversion.", href: "/projects/", tags: ["build", "project", "vespa", "electric vehicle", "battery"], concepts: ["fabrication", "prototype", "engineering"], kind: "page" },
  { id: "vespa", title: "Vespa P200E EV Conversion", description: "A 72 V 20S10P electric Vespa build with a custom swingarm and hub motor.", href: "/projects/vespa-p200e", tags: ["vespa", "p200e", "72v", "20s10p", "hub motor", "swingarm"], concepts: ["electric vehicle", "battery", "fabrication"], kind: "page" },
  { id: "games", title: "Beckify Games", description: "Play the Kestrel Heavy browser demo. The App Store game is a separate build. Keyboard or touch, no ads.", href: "/games/", tags: ["games", "kestrel heavy", "runner", "arcade", "launch", "keyboard", "touch"], concepts: ["arcade", "play"], kind: "page" },
  { id: "kestrel-heavy", title: "Kestrel Heavy", description: "A portrait rocket-launch game built in Unity: plan the mission, fly the ascent, and learn the physics behind it.", href: "/games/kestrel-heavy", tags: ["kestrel heavy", "runner", "arcade", "launch", "kid", "cadet", "pad rat", "haven"], concepts: ["arcade", "runner", "play"], kind: "page" },
];

export const ASSISTANT_DOCUMENTS: AssistantDocument[] = [...TOOL_DOCUMENTS, ...REFERENCE_DOCUMENTS, ...PAGE_DOCUMENTS];

const tokenize = (value: string) => value.toLowerCase().split(/[^a-z0-9.]+/).filter(Boolean);
const vector = (value: string) => new Set(tokenize(value));
const similarity = (a: Set<string>, b: Set<string>) => { let shared = 0; a.forEach((token) => { if (b.has(token)) shared += 1; }); return shared / Math.sqrt(Math.max(1, a.size * b.size)); };

export function searchAssistant(query: string, limit = 6): SearchResult[] {
  const terms = tokenize(query); const queryVector = vector(query); if (!terms.length) return ASSISTANT_DOCUMENTS.slice(0, limit).map((doc) => ({ ...doc, score: 0, matched: [] }));
  return ASSISTANT_DOCUMENTS.map((doc) => {
    const corpus = tokenize(`${doc.title} ${doc.description} ${doc.tags.join(" ")}`); const counts = new Map(corpus.map((term) => [term, corpus.filter((item) => item === term).length]));
    const lexical = terms.reduce((score, term) => score + (counts.get(term) ? 1.4 + Math.log1p(counts.get(term)!) : 0), 0);
    const semantic = similarity(queryVector, vector(`${doc.concepts.join(" ")} ${doc.description}`)) * 3;
    const matched = doc.tags.filter((tag) => terms.some((term) => tag.includes(term) || term.includes(tag)));
    return { ...doc, score: lexical + semantic, matched };
  }).filter((result) => result.score > 0).sort((a, b) => b.score - a.score).slice(0, limit);
}
