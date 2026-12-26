/**
 * Crew Talk character voices on the free Beckify voice engine (Kokoro-82M).
 *
 * Each character is a blend of Kokoro voice styles plus pace and a small pitch move.
 * The dialect lives in the words: Crew Talk rewrites keep the full meaning and are
 * written in each character's own style before they reach this table. The voice only
 * sets timbre, pace, and energy. No impressions of real people and no caricature.
 *
 * Shipped iOS builds send ElevenLabs voice ids. Those ids are kept here only as lookup
 * keys so old and new builds land on the same character; they never call ElevenLabs.
 */

export type CrewVoiceKey =
  | "bodieHale"
  | "titoSolano"
  | "lupitaReyes"
  | "humbertoArismendi"
  | "humbertoArismendiEnglish"
  | "mathieuTremblay"
  | "steveGagnon"
  | "juniePell"
  | "pearl"
  | "sloaneMerritt"
  | "dreLacey"
  | "vernonCrandall"
  | "reneBoudreaux"
  | "darleneGuidry"
  | "genZ"
  | "millennial"
  | "genX"
  | "genAlpha"
  | "rayDelgado"
  | "cassianVale";

export type VoiceEngineLang = "en-us" | "en-gb" | "es" | "fr";

export interface CrewVoiceProfile {
  /** Kokoro voice ids and weights. Weights are normalized by the engine. */
  voices: ReadonlyArray<readonly [string, number]>;
  /** Final tempo. 1 is the model's natural pace. */
  speed: number;
  /** Formant-coupled pitch move in semitones. Negative is deeper and older. */
  pitchSemitones: number;
  lang: VoiceEngineLang;
  /** One line on why these settings fit the character brief. */
  brief: string;
  /**
   * Spoken-only respellings for words the phonemizer misreads. Display text never
   * changes. Keep these to pronunciation fixes, never word swaps.
   */
  say?: ReadonlyArray<readonly [RegExp, string]>;
}

export const CREW_VOICE_PROFILES: Readonly<Record<CrewVoiceKey, CrewVoiceProfile>> = {
  bodieHale: {
    voices: [["am_puck", 0.6], ["am_fenrir", 0.4]],
    speed: 0.88,
    pitchSemitones: -0.7,
    lang: "en-us",
    brief: "Laid-back coastal California guy: unhurried, low and a little rough, relaxed melody.",
  },
  titoSolano: {
    voices: [["em_santa", 0.6], ["em_alex", 0.4]],
    speed: 0.9,
    pitchSemitones: -2.2,
    lang: "es",
    brief: "Older Cuban jobsite hand: deep, weathered, short direct phrases.",
  },
  lupitaReyes: {
    voices: [["ef_dora", 1]],
    speed: 0.96,
    pitchSemitones: 0.3,
    lang: "es",
    brief: "Warm Mexican Spanish from Jalisco and Mexico City: bright, friendly, easy pace.",
  },
  humbertoArismendi: {
    voices: [["em_alex", 0.75], ["em_santa", 0.25]],
    speed: 0.88,
    pitchSemitones: -1.2,
    lang: "es",
    brief: "Dignified Caracas master electrician in his 70s: measured, courteous, polished.",
  },
  mathieuTremblay: {
    voices: [["ff_siwis", 1]],
    speed: 0.96,
    pitchSemitones: -1.0,
    lang: "fr",
    brief: "Professional Montréal electrician in his 40s: courteous, calm, polished. Québécois is in the words.",
  },
  steveGagnon: {
    // ff_siwis is the only French Kokoro voice, so the free engine separates Steve from
    // Mathieu with pace and pitch: faster, higher, louder-feeling.
    voices: [["ff_siwis", 1]],
    speed: 1.06,
    pitchSemitones: 0.8,
    lang: "fr",
    brief: "Loud, blunt Montréal east-end electrician in his late 30s: fast, rough, joual and sacres in the words.",
  },
  humbertoArismendiEnglish: {
    // A Spanish-speaker style vector reading English phonemes gives a natural
    // Spanish-speaker color without exaggeration.
    voices: [["em_alex", 0.6], ["am_adam", 0.4]],
    speed: 0.88,
    pitchSemitones: -1.2,
    lang: "en-us",
    brief: "The same Humberto in courteous English, unhurried, with his own Spanish-speaker color.",
  },
  juniePell: {
    voices: [["af_bella", 0.55], ["af_nicole", 0.45]],
    speed: 0.8,
    pitchSemitones: -1.0,
    lang: "en-us",
    brief: "Ornery backwoods woman: slow, thick, proud, takes her time with every word.",
  },
  pearl: {
    voices: [["af_heart", 0.7], ["af_aoede", 0.3]],
    speed: 0.94,
    pitchSemitones: -0.8,
    lang: "en-us",
    brief: "Warm woman in her 40s: soft, steady, kind, never rushed.",
    say: [[/\bhon\b/gi, "hun"]],
  },
  sloaneMerritt: {
    voices: [["af_sarah", 0.6], ["af_kore", 0.4]],
    speed: 1.02,
    pitchSemitones: 0.4,
    lang: "en-us",
    brief: "Polished HR lead: bright, brisk, upbeat meeting voice.",
  },
  dreLacey: {
    voices: [["am_michael", 0.5], ["am_onyx", 0.5]],
    speed: 1.06,
    pitchSemitones: 0,
    lang: "en-us",
    brief: "East Oakland electrician: loud, quick, full of energy. Slang is in the words, not the voice.",
    say: [[/\bAy,/g, "Aye,"]],
  },
  vernonCrandall: {
    voices: [["am_fenrir", 0.55], ["am_eric", 0.45]],
    speed: 0.94,
    pitchSemitones: -0.9,
    lang: "en-us",
    brief: "Rural Granville, NY slate-country tradesman in his 50s: crisp, weathered, articulate, dry Northeast cadence.",
  },
  reneBoudreaux: {
    voices: [["am_onyx", 0.55], ["am_fenrir", 0.45]],
    speed: 0.95,
    pitchSemitones: -1.1,
    lang: "en-us",
    brief: "New Orleans Ninth Ward / Westbank tradesman in his late 40s: deep, raspy, warm Southern gravel; Yat/NOLA dialect in the words.",
  },
  darleneGuidry: {
    voices: [["af_nicole", 0.55], ["af_aoede", 0.45]],
    speed: 0.98,
    pitchSemitones: -1.4,
    lang: "en-us",
    brief: "New Orleans St. Claude / Bywater street character in her 50s: low, raspy, smoke-worn woman who laughs a lot; thick Yat dialect in the words.",
  },
  genZ: {
    voices: [["af_jessica", 0.6], ["af_sky", 0.4]],
    speed: 1.04,
    pitchSemitones: 0.6,
    lang: "en-us",
    brief: "Kaylee, Gen Z: bright, upbeat early-20s voice. Slang is in the words, not the voice.",
  },
  millennial: {
    voices: [["am_liam", 0.6], ["am_eric", 0.4]],
    speed: 1.0,
    pitchSemitones: 0,
    lang: "en-us",
    brief: "Tyler, Millennial: friendly, slightly ironic late-20s to 30s voice.",
  },
  genX: {
    voices: [["am_adam", 0.5], ["am_echo", 0.5]],
    speed: 0.92,
    pitchSemitones: -1.0,
    lang: "en-us",
    brief: "Gary, Gen X: dry, laid-back, understated 40s-50s voice.",
  },
  genAlpha: {
    voices: [["am_liam", 0.7], ["am_puck", 0.3]],
    speed: 1.08,
    pitchSemitones: 0.8,
    lang: "en-us",
    brief: "Jaxon, Gen Alpha: bright, quick, very young voice. Slang is in the words, not the voice.",
  },
  rayDelgado: {
    voices: [["am_santa", 0.55], ["am_michael", 0.45]],
    speed: 0.93,
    pitchSemitones: -0.8,
    lang: "en-us",
    brief: "Ray Delgado, 68, Cuban-American retired master electrician from Ybor City, Tampa: warm, unhurried, expressive older man.",
  },
  cassianVale: {
    voices: [["bm_george", 0.6], ["bm_fable", 0.4]],
    speed: 0.95,
    pitchSemitones: 0,
    lang: "en-gb",
    brief: "Look Check roast host: dry, arch, crisp delivery.",
  },
};

/** Ids that shipped iOS builds send. Lookup keys only. */
export const LEGACY_CREW_VOICE_IDS: Readonly<Record<string, CrewVoiceKey>> = {
  XVO6RhOYU9ZEKHFXrx6b: "bodieHale",
  goyf4sY4AqSvMIeO1hb5: "titoSolano",
  m2X69O7Xomk9219qo0Gy: "juniePell",
  // Pre-restyle Junie id still sent by older TestFlight builds.
  tdK8noxHGTBqk6F18tbZ: "juniePell",
  xDnrPZyqSbomyfOcnNpu: "pearl",
  qMmZtYs7EKOOIm0u211n: "sloaneMerritt",
  iGXRQ0smdhSFlb6iV1Pr: "lupitaReyes",
  IvXILleF0UhlyqiuUo87: "humbertoArismendi",
  cCYjmrGZaI86GUJ7F2Nn: "mathieuTremblay",
  HKFOb9iktHA85uKXydRT: "steveGagnon",
  MAPMuGNkK84YjEK5kMBn: "dreLacey",
  pqHfZKP75CvOlQylNhV4: "vernonCrandall",
  SHiZvifpX6NOyojATxRy: "reneBoudreaux",
  gKryUNZzRDpaLbPZPsQp: "darleneGuidry",
  // Pre-upgrade Darlene voice (Jarin) still sent by TestFlight build 322.
  lRGgBdmdfHYNiqPVpbiS: "darleneGuidry",
  cgSgspJ2msm6clMCkdW9: "genZ",
  bIHbv24MWmeRgasZH58o: "millennial",
  CwhRBWXzGAHq8TQ4Fs17: "genX",
  TX3LPaxmHKxFdv7VOQHJ: "genAlpha",
  DESKFuIe2uBJLpPcYIAH: "rayDelgado",
};

const KEYS = new Set<string>(Object.keys(CREW_VOICE_PROFILES));

export function isCrewVoiceKey(raw: unknown): raw is CrewVoiceKey {
  return typeof raw === "string" && KEYS.has(raw);
}

/**
 * Which character a speak request is for. Accepts the `crew` field, a `crew:<key>` voice,
 * or a legacy voice id. Humberto's shared legacy id follows the request language.
 */
export function resolveCrewVoiceKey(voice: unknown, crew: unknown, language: string): CrewVoiceKey | null {
  const crewText = typeof crew === "string" ? crew.trim() : "";
  if (isCrewVoiceKey(crewText)) return englishVariant(crewText, language);
  const voiceText = typeof voice === "string" ? voice.trim() : "";
  if (voiceText.startsWith("crew:")) {
    const key = voiceText.slice(5);
    return isCrewVoiceKey(key) ? englishVariant(key, language) : null;
  }
  const legacy = LEGACY_CREW_VOICE_IDS[voiceText];
  return legacy ? englishVariant(legacy, language) : null;
}

function englishVariant(key: CrewVoiceKey, language: string): CrewVoiceKey {
  if (key === "humbertoArismendi" && language === "en") return "humbertoArismendiEnglish";
  if (key === "humbertoArismendiEnglish" && language === "es") return "humbertoArismendi";
  return key;
}

/** Apply a profile's spoken-only respellings. */
export function spokenText(text: string, profile: CrewVoiceProfile): string {
  let out = text;
  for (const [pattern, replacement] of profile.say ?? []) out = out.replace(pattern, replacement);
  return out;
}

/**
 * Translator presets on the free engine. Used only when TRANSLATOR_VOICE_PROVIDER=kokoro;
 * the translator stays on its existing provider by default. Japanese is not offered here.
 */
export const TRANSLATOR_VOICE_PROFILES = {
  california: { voices: [["am_puck", 0.7], ["am_echo", 0.3]], speed: 0.96, pitchSemitones: 0, lang: "en-us", brief: "Coastal California adult, relaxed and warm." },
  deepSouth: { voices: [["am_michael", 0.7], ["am_fenrir", 0.3]], speed: 0.86, pitchSemitones: -1.2, lang: "en-us", brief: "Unhurried Deep South storyteller, low and round." },
  jobsite: { voices: [["em_santa", 0.7], ["em_alex", 0.3]], speed: 0.92, pitchSemitones: -2, lang: "es", brief: "Weathered Cuban and South American tradesman." },
  clean: { voices: [["ef_dora", 1]], speed: 0.96, pitchSemitones: 0, lang: "es", brief: "Warm, polished Spanish." },
} as const satisfies Record<string, CrewVoiceProfile>;
