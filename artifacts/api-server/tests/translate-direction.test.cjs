"use strict";

/**
 * Pair validation for /api/translate. Defaults stay English → Spanish.
 * Loads the TypeScript prompt module through esbuild so Node 20 CI can run it.
 * Run: node ./tests/translate-direction.test.cjs
 */

const assert = require("node:assert/strict");
const esbuild = require("esbuild");
const path = require("node:path");

function loadPromptModule() {
  const result = esbuild.buildSync({
    entryPoints: [path.join(__dirname, "..", "src", "prompts", "translatePrompt.ts")],
    bundle: true,
    format: "cjs",
    platform: "node",
    write: false,
  });
  const mod = { exports: {} };
  const run = new Function("module", "exports", "require", result.outputFiles[0].text);
  run(mod, mod.exports, require);
  return mod.exports;
}

const {
  TRANSLATE_MONTREAL_FRENCH_SYSTEM_PROMPT,
  TRANSLATE_MONTREAL_FRENCH_VULGAR_SYSTEM_PROMPT,
  normalizeFrenchCrew,
  englishResponseDialect,
  crewPersonaSystemPrompt,
  frenchCrewSystemPrompt,
  normalizeEnglishCrew,
  resolveTranslateDirection,
  translateFallbackDialect,
  translateSystemPrompt,
  translateTargetLanguage,
  translateUserPrompt,
} = loadPromptModule();

assert.equal(resolveTranslateDirection("en", "es"), "en-to-es");
assert.equal(resolveTranslateDirection("en-US", "es-MX"), "en-to-es");
assert.equal(resolveTranslateDirection("EN", "es_419"), "en-to-es");
assert.equal(resolveTranslateDirection("es", "en"), "es-to-en");
assert.equal(resolveTranslateDirection("es-US", "en-US"), "es-to-en");
assert.equal(resolveTranslateDirection("es_MX", "en"), "es-to-en");

assert.equal(resolveTranslateDirection("es", "es"), null);
assert.equal(resolveTranslateDirection("en", "en"), null);
assert.equal(resolveTranslateDirection("es", "fr"), null);
assert.equal(resolveTranslateDirection("fr", "fr"), null);
assert.equal(resolveTranslateDirection("ja", "fr"), null);
assert.equal(resolveTranslateDirection("en", "estonian"), null);
assert.equal(resolveTranslateDirection("english", "spanish"), null);
assert.equal(resolveTranslateDirection("de", "es"), null);

const forward = JSON.parse(translateUserPrompt("Where's the breaker?", "en", "jobsite"));
assert.equal(forward.targetLanguage, "es");
assert.equal(forward.voiceMode, "jobsite");
assert.match(translateSystemPrompt("jobsite"), /Spanish/i);
assert.doesNotMatch(translateSystemPrompt("jobsite"), /blunt field English/);

const reverseJobsite = JSON.parse(
  translateUserPrompt("¿Dónde está el breaker?", "es-US", "jobsite", "es-to-en"),
);
assert.equal(reverseJobsite.targetLanguage, "en");
assert.equal(reverseJobsite.sourceLanguage, "es-US");
assert.equal(reverseJobsite.voiceMode, "jobsite");
assert.match(reverseJobsite.style, /blunt_field_english/);
assert.match(translateSystemPrompt("jobsite", "es-to-en"), /blunt field English/);
assert.match(translateSystemPrompt("jobsite", "es-to-en"), /hate speech|protected classes/i);

const reverseClean = JSON.parse(translateUserPrompt("Corta la corriente.", "es", "clean", "es-to-en"));
assert.equal(reverseClean.targetLanguage, "en");
assert.equal(reverseClean.voiceMode, "clean");
assert.match(translateSystemPrompt("clean", "es-to-en"), /polished English|clear, polished English/i);
assert.match(translateSystemPrompt("clean", "es-to-en"), /No swearing|without cussing/i);

assert.equal(englishResponseDialect("jobsite", ""), "english_jobsite");
assert.equal(englishResponseDialect("clean", "cuban_florida_clean"), "english_clean");
assert.equal(englishResponseDialect("jobsite", "english_jobsite"), "english_jobsite");
assert.equal(englishResponseDialect("clean", "clear_english_clean"), "clear_english_clean");

// English <-> Japanese: a real translation path, not a stereotyped-accent
// voice. Verify the prompts ask for an accurate translation and explicitly
// forbid hate speech / slurs, same as every other direction.
assert.equal(resolveTranslateDirection("en", "ja"), "en-to-ja");
assert.equal(resolveTranslateDirection("en-US", "ja-JP"), "en-to-ja");
assert.equal(resolveTranslateDirection("ja", "en"), "ja-to-en");
assert.equal(resolveTranslateDirection("ja-JP", "en-US"), "ja-to-en");
assert.equal(resolveTranslateDirection("ja", "es"), null);
assert.equal(resolveTranslateDirection("ja", "ja"), null);

assert.equal(translateTargetLanguage("en-to-ja"), "ja");
assert.equal(translateTargetLanguage("ja-to-en"), "en");

const jaForwardJobsite = JSON.parse(translateUserPrompt("Where's the breaker?", "en", "jobsite", "en-to-ja"));
assert.equal(jaForwardJobsite.targetLanguage, "ja");
assert.equal(jaForwardJobsite.voiceMode, "jobsite");
const jaJobsitePrompt = translateSystemPrompt("jobsite", "en-to-ja");
assert.match(jaJobsitePrompt, /Japanese/i);
assert.match(jaJobsitePrompt, /real.+translation|not a caricature|not an accent/i);
assert.match(jaJobsitePrompt, /hate speech|protected classes/i);
assert.doesNotMatch(jaJobsitePrompt, /broken English|Engrish/i);

const jaForwardClean = JSON.parse(translateUserPrompt("Hand me that wire.", "en", "clean", "en-to-ja"));
assert.equal(jaForwardClean.targetLanguage, "ja");
assert.equal(jaForwardClean.voiceMode, "clean");
assert.match(translateSystemPrompt("clean", "en-to-ja"), /polite|warm/i);

const jaReverseJobsite = JSON.parse(
  translateUserPrompt("ブレーカーはどこ？", "ja", "jobsite", "ja-to-en"),
);
assert.equal(jaReverseJobsite.targetLanguage, "en");
assert.equal(jaReverseJobsite.sourceLanguage, "ja");
assert.match(translateSystemPrompt("jobsite", "ja-to-en"), /blunt field English/);
assert.match(translateSystemPrompt("jobsite", "ja-to-en"), /hate speech|protected classes/i);

const jaReverseClean = JSON.parse(translateUserPrompt("電源を切って。", "ja", "clean", "ja-to-en"));
assert.equal(jaReverseClean.targetLanguage, "en");
assert.match(translateSystemPrompt("clean", "ja-to-en"), /polished English|clear, polished English/i);

// A dialect label that names the *source* language (Japanese) rather than
// the English output gets stripped to the generic label too, same as
// Spanish-branded labels already do for es-to-en — including a label in the
// source language's own script, which a Latin-alphabet blacklist could never
// catch (this is why the check whitelists "english" rather than blacklisting
// every other language).
assert.equal(englishResponseDialect("jobsite", "japanese_jobsite"), "english_jobsite");
assert.equal(englishResponseDialect("clean", "japan_source_clean"), "english_clean");
assert.equal(englishResponseDialect("jobsite", "日本語_jobsite"), "english_jobsite");
assert.equal(englishResponseDialect("clean", "español_clean"), "english_clean");
assert.equal(englishResponseDialect("jobsite", "english_jobsite"), "english_jobsite");
assert.equal(translateFallbackDialect("en-to-ja", "jobsite"), "japanese_jobsite");
assert.equal(translateFallbackDialect("en-to-ja", "clean"), "japanese_clean");
assert.equal(translateFallbackDialect("ja-to-en", "jobsite"), "english_jobsite");
assert.equal(translateFallbackDialect("en-to-es", "jobsite"), "cuban_florida_jobsite");

// English -> Montréal French: two characters. Mathieu Tremblay (professional, the default)
// and Steve Gagnon (vulgar joual). The crew field picks the prompt.
assert.equal(resolveTranslateDirection("en", "fr"), "en-to-fr");
assert.equal(resolveTranslateDirection("en-US", "fr-CA"), "en-to-fr");
assert.equal(resolveTranslateDirection("EN", "fr_CA"), "en-to-fr");
assert.equal(translateTargetLanguage("en-to-fr"), "fr");
assert.equal(translateFallbackDialect("en-to-fr", "jobsite"), "french_montreal_professional");
assert.equal(translateFallbackDialect("en-to-fr", "clean"), "french_montreal_professional");
assert.equal(translateFallbackDialect("en-to-fr", "jobsite", "steveGagnon"), "french_montreal_vulgar");
assert.equal(translateFallbackDialect("en-to-fr", "clean", "steveGagnon"), "french_montreal_professional");

// Crew normalization: missing / unknown / non-string is the professional character.
for (const raw of [undefined, null, "", "nobody", "bodieHale", "humbertoArismendi", 42, {}, "mathieuTremblay", "Mathieu", "mathieu tremblay"]) {
  assert.equal(normalizeFrenchCrew(raw), "mathieuTremblay", String(raw));
}
for (const raw of ["steveGagnon", "Steve", "steve gagnon", "STEVE_GAGNON", " steve "]) {
  assert.equal(normalizeFrenchCrew(raw), "steveGagnon", String(raw));
}

const SACRES = ["tabarnak", "câlisse", "ostie", "crisse", "sacrament"];
for (const mode of ["jobsite", "clean"]) {
  // Default and Mathieu: professional, no sacres required, explicitly forbidden.
  for (const frPrompt of [translateSystemPrompt(mode, "en-to-fr"), translateSystemPrompt(mode, "en-to-fr", "mathieuTremblay"), TRANSLATE_MONTREAL_FRENCH_SYSTEM_PROMPT]) {
    assert.match(frPrompt, /Mathieu Tremblay/);
    assert.match(frPrompt, /Montréal/);
    for (const marker of ["vouvoiement", "s'il vous plaît", "disjoncteur", "professional"]) {
      assert.ok(frPrompt.includes(marker), `professional prompt mentions ${marker}`);
    }
    assert.match(frPrompt, /question stays a question/);
    assert.match(frPrompt, /NOT Spanish/);
    assert.match(frPrompt, /no poutine, hockey/);
    assert.match(frPrompt, /No profanity, no joual-heavy slang/);
    assert.match(frPrompt, /sacres such as tabarnak, câlisse, crisse, ostie, sacrament/);
    assert.match(frPrompt, /hate speech or slurs/);
    assert.doesNotMatch(frPrompt, /Steve Gagnon/);
    assert.doesNotMatch(frPrompt, /every line must include/);
    assert.doesNotMatch(frPrompt, /asere|qué bolá|güey/);
  }
  // Steve: vulgar joual with sacres in jobsite mode; clean Montreal French in clean mode.
  const steve = translateSystemPrompt(mode, "en-to-fr", "steveGagnon");
  if (mode === "clean") {
    assert.equal(steve, TRANSLATE_MONTREAL_FRENCH_SYSTEM_PROMPT);
  } else {
    assert.equal(steve, TRANSLATE_MONTREAL_FRENCH_VULGAR_SYSTEM_PROMPT);
    assert.match(steve, /Steve Gagnon/);
    assert.match(steve, /Montréal/);
    for (const sacre of SACRES) assert.ok(steve.includes(sacre), `vulgar prompt mentions ${sacre}`);
    for (const marker of ["en tabarnak", "câlisser", "ostie de", "crisse que", "maudit", "chu", "asteure", "icitte", "pantoute", "faque", "-tu"]) {
      assert.ok(steve.includes(marker), `vulgar prompt mentions ${marker}`);
    }
    assert.match(steve, /every line must include at least two/);
    assert.match(steve, /question stays a question/);
    assert.match(steve, /NOT Spanish/);
    assert.match(steve, /hate speech or slurs that target protected classes/);
    assert.match(steve, /never a group|never a slur|Insult the person and his work, never a group/);
    assert.doesNotMatch(steve, /Mathieu Tremblay/);
    assert.doesNotMatch(steve, /asere|qué bolá|güey/);
    assert.notEqual(steve, translateSystemPrompt(mode, "en-to-fr"));
  }

  const user = JSON.parse(translateUserPrompt("Where's the breaker?", "en", mode, "en-to-fr"));
  assert.equal(user.targetLanguage, "fr");
  assert.equal(user.sourceLanguage, "en");
  assert.equal(user.dialectGoal, "french_montreal_professional");
  assert.match(user.style, /no_cussing/);
  const userSteve = JSON.parse(translateUserPrompt("Where's the breaker?", "en", mode, "en-to-fr", "steveGagnon"));
  assert.equal(userSteve.targetLanguage, "fr");
  if (mode === "clean") {
    assert.equal(userSteve.dialectGoal, "french_montreal_professional");
    assert.match(userSteve.style, /no_cussing/);
  } else {
    assert.equal(userSteve.dialectGoal, "french_montreal_vulgar_joual");
    assert.match(userSteve.style, /sacres/);
    assert.match(userSteve.style, /no_hate/);
  }
}
// The route reads crew on en-to-fr only and defaults to the professional prompt.
{
  const tr = require("node:fs").readFileSync(path.join(__dirname, "..", "src", "routes", "translate.ts"), "utf8");
  assert.match(tr, /English → French \(fr \/ fr-CA\)/);
  // Crew choice lives in resolveTranslateCrews (per-language field, then the legacy `crew`).
  const tpCrew = require("node:fs").readFileSync(path.join(__dirname, "..", "src", "prompts", "translatePrompt.ts"), "utf8");
  assert.match(tpCrew, /direction === "en-to-fr" \? normalizeFrenchCrew\(body\.frenchCrew \?\? body\.crew\) : "mathieuTremblay"/);
  assert.match(tr, /translateSystemPrompt\(voiceMode, direction, frenchCrew\)/);
  assert.match(tr, /translateUserPrompt\(sourceText, sourceTag, voiceMode, direction, frenchCrew\)/);
}

// French (Canadian) -> English: same English persona path as Spanish -> English.
{
  assert.equal(resolveTranslateDirection("fr", "en"), "fr-to-en");
  assert.equal(resolveTranslateDirection("fr-CA", "en-US"), "fr-to-en");
  assert.equal(resolveTranslateDirection("FR_CA", "en"), "fr-to-en");
  assert.equal(translateTargetLanguage("fr-to-en"), "en");
  assert.equal(translateFallbackDialect("fr-to-en", "clean"), "english_clean");
  assert.equal(translateFallbackDialect("fr-to-en", "jobsite"), "english_jobsite");
  assert.equal(resolveTranslateDirection("fr", "es"), null);
  for (const mode of ["clean", "jobsite"]) {
    const p = translateSystemPrompt(mode, "fr-to-en");
    assert.match(p, /Canadian French/);
    assert.match(p, /Québécois/);
    assert.match(p, /joual/);
    assert.match(p, /tabarnak/);
    assert.match(p, /pantoute/);
    assert.match(p, new RegExp(mode === "clean" ? "english_clean" : "english_jobsite"));
    const u = JSON.parse(translateUserPrompt("Où est le breaker?", "fr-CA", mode, "fr-to-en"));
    assert.equal(u.targetLanguage, "en");
    assert.equal(u.dialectGoal, mode === "clean" ? "clear_english_clean" : "field_english_jobsite");
    assert.equal(u.style, mode === "clean" ? "polished_clear_english_no_cussing" : "blunt_field_english_match_energy_no_hate");
  }
  assert.match(translateSystemPrompt("clean", "fr-to-en"), /No swearing/);
  assert.match(translateSystemPrompt("jobsite", "fr-to-en"), /blunt field English/);
  const fr = crewPersonaSystemPrompt("bodieHale", "fr");
  assert.match(fr, /Canadian French/);
  assert.match(fr, /joual/);
  assert.match(fr, /profanity the French did not have/);
  assert.doesNotMatch(fr, /Spanish/);
  const es = crewPersonaSystemPrompt("bodieHale");
  assert.equal(es, crewPersonaSystemPrompt("bodieHale", "es"));
  assert.match(es, /spoken Spanish \(Cuban/);
  assert.match(es, /profanity the Spanish did not have/);
  const tr = require("node:fs").readFileSync(path.join(__dirname, "..", "src", "routes", "translate.ts"), "utf8");
  const tpEn = require("node:fs").readFileSync(path.join(__dirname, "..", "src", "prompts", "translatePrompt.ts"), "utf8");
  assert.match(tpEn, /direction === "es-to-en" \|\| direction === "fr-to-en"\)\s*\? normalizeEnglishCrew/);
  assert.match(tr, /crewPersonaSystemPrompt\(personaCrew, direction === "fr-to-en" \? "fr" : "es", voiceMode\)/);
}

console.log("translate-direction.test.cjs: ok");

// Humberto: English -> Spanish in Caracas Venezuelan Spanish when crew=humbertoArismendi.
{
  const fs2 = require("node:fs"); const path2 = require("node:path");
  const tp = fs2.readFileSync(path2.join(__dirname, "..", "src", "prompts", "translatePrompt.ts"), "utf8");
  const tr = fs2.readFileSync(path2.join(__dirname, "..", "src", "routes", "translate.ts"), "utf8");
  assert.match(tp, /TRANSLATE_VENEZUELAN_SYSTEM_PROMPT/);
  assert.match(tp, /con todo respeto/);
  assert.match(tp, /humbertoArismendi:\s*\n\s*"Example/);
  assert.match(tp, /humbertoarismendienglish: "humbertoArismendi"/);
  assert.match(tp, /NOT Cuban/);
  assert.match(tp, /direction === "en-to-es" \? normalizeSpanishCrew\(body\.spanishCrew \?\? body\.crew\)/);
  assert.match(tr, /spanishCrew === "humbertoArismendi" \? TRANSLATE_VENEZUELAN_SYSTEM_PROMPT/);
}

// Tito and Humberto keep their own vocabularies.
{
  const tp = require("node:fs").readFileSync(require("node:path").join(__dirname, "..", "src", "prompts", "translatePrompt.ts"), "utf8");
  assert.match(tp, /Asere, tráeme más cable, coño! ¿Qué tú haces parado ahí, comemierda\?/);
  assert.match(tp, /no maricón, pato, negro or chino/);
  assert.match(tp, /Mi estimado, hágame el favor de traerme un poquito más de cable\. Gracias, caballero\./);
  assert.match(tp, /Never Venezuelan politeness markers/);
  assert.match(tp, /Never Cuban jobsite words/);
}

// Dre Lacey: ES -> EN in Bay slang, profane, never group slurs, never a real artist.
{
  const tp = require("node:fs").readFileSync(require("node:path").join(__dirname, "..", "src", "prompts", "translatePrompt.ts"), "utf8");
  assert.match(tp, /dreLacey:\s*\n\s*"Example/);
  assert.match(tp, /drelacey: "dreLacey"/);
  assert.match(tp, /fo shizzle/);
  assert.match(tp, /no slurs aimed at any group/);
  assert.doesNotMatch(tp, /E-40/);
}

// Vernon Crandall: Granville, NY, vulgar yet erudite; works for ES -> EN and FR -> EN.
{
  const tp = require("node:fs").readFileSync(require("node:path").join(__dirname, "..", "src", "prompts", "translatePrompt.ts"), "utf8");
  assert.match(tp, /vernonCrandall:\s*\n\s*"Example/);
  assert.match(tp, /vernoncrandall: "vernonCrandall", vernon: "vernonCrandall", granville: "vernonCrandall"/);
  for (const raw of ["vernonCrandall", "Vernon", "vernon crandall", "GRANVILLE", " Vernon_Crandall "]) {
    assert.equal(normalizeEnglishCrew(raw), "vernonCrandall", String(raw));
  }
  for (const source of ["es", "fr"]) {
    const p = crewPersonaSystemPrompt("vernonCrandall", source);
    assert.match(p, /Vernon Crandall/);
    assert.match(p, /Granville, NY/);
    assert.match(p, /Slate Valley/);
    assert.match(p, /NOT New York City, Brooklyn, Bronx, or Long Island/);
    assert.match(p, /expeditiously/);
    assert.match(p, /no slurs aimed at any group/);
    assert.match(p, /Preserve every technical detail/);
    // Vernon is vulgar by character, so the shared "do not add profanity" rule is lifted for him only.
    assert.match(p, /REQUIRED in every personaLine/);
    assert.match(p, /Vernon swears as part of his character/);
    assert.match(p, /Two or three spoken sentences/);
    // Vernon should sound spoken, with occasional audio tags kept off safety lines.
    assert.match(p, /Sound like a real man talking across a jobsite/);
    assert.match(p, /\[sighs\], \[scoffs\], \[chuckles\]/);
    assert.match(p, /Never add a tag on a safety command/);
    assert.match(p, /not before it and not after it/);
    assert.doesNotMatch(p, /do not add profanity/);
  }
  // Rene Boudreaux: New Orleans, LA, highly vulgar with authentic NOLA dialect; works for ES -> EN and FR -> EN.
  assert.match(tp, /reneBoudreaux:\s*\n\s*"Example/);
  assert.match(tp, /reneboudreaux: "reneBoudreaux", rene: "reneBoudreaux", boudreaux: "reneBoudreaux", neworleans: "reneBoudreaux", nola: "reneBoudreaux", yat: "reneBoudreaux"/);
  for (const raw of ["reneBoudreaux", "Rene", "rene boudreaux", "NOLA", "New Orleans", "Yat", " Rene_Boudreaux "]) {
    assert.equal(normalizeEnglishCrew(raw), "reneBoudreaux", String(raw));
  }
  for (const source of ["es", "fr"]) {
    const p = crewPersonaSystemPrompt("reneBoudreaux", source);
    assert.match(p, /Rene Boudreaux/);
    assert.match(p, /New Orleans, Louisiana/);
    assert.match(p, /Ninth Ward/);
    assert.match(p, /ya heard/);
    assert.match(p, /neutral ground/);
    assert.match(p, /NEVER use tourist clichés/);
    assert.match(p, /REQUIRED in every personaLine/);
    assert.match(p, /Rene swears heavily as part of his character/);
    assert.match(p, /HARD LIMIT: no slurs aimed at any group/);
    assert.match(p, /Preserve every technical detail/);
    assert.match(p, /never add a tag on a safety command/i);
  }
  // Ray Delgado: Ybor City retired master electrician; no military wording, no added profanity.
  for (const raw of ["rayDelgado", "Ray", "ray delgado", " RAY_DELGADO "]) {
    assert.equal(normalizeEnglishCrew(raw), "rayDelgado", String(raw));
  }
  for (const source of ["es", "fr"]) {
    const p = crewPersonaSystemPrompt("rayDelgado", source);
    assert.match(p, /Ray Delgado/);
    assert.match(p, /Ybor City/);
    assert.match(p, /NEVER any military or navy wording/);
    assert.match(p, /do not add profanity/);
  }

  // Darlene Guidry: New Orleans St. Claude / Bywater, raspy chain-smoking degenerate who laughs a lot; ES -> EN and FR -> EN.
  assert.match(tp, /darleneGuidry:\s*\n\s*"Example/);
  assert.match(tp, /darleneguidry: "darleneGuidry", darlene: "darleneGuidry", guidry: "darleneGuidry", stclaude: "darleneGuidry", bywater: "darleneGuidry"/);
  for (const raw of ["darleneGuidry", "Darlene", "darlene guidry", "Guidry", "St. Claude", "Bywater", " DARLENE_GUIDRY "]) {
    assert.equal(normalizeEnglishCrew(raw), "darleneGuidry", String(raw));
  }
  assert.equal(normalizeEnglishCrew("NOLA"), "reneBoudreaux");
  for (const source of ["es", "fr"]) {
    const p = crewPersonaSystemPrompt("darleneGuidry", source);
    assert.match(p, /Darlene Guidry/);
    assert.match(p, /New Orleans, Louisiana/);
    assert.match(p, /St\. Claude/);
    assert.match(p, /Bywater/);
    assert.match(p, /dawlin'/);
    assert.match(p, /NEVER use tourist clichés/);
    assert.match(p, /two packs a day/);
    assert.match(p, /REQUIRED in every personaLine/);
    assert.match(p, /Darlene swears heavily and laughs constantly as part of her character/);
    assert.match(p, /HARD LIMIT: no slurs aimed at any group/);
    assert.match(p, /Preserve every technical detail/);
    assert.match(p, /never add a tag on a safety command/i);
  }
  const bodie = crewPersonaSystemPrompt("bodieHale", "es");
  assert.match(bodie, /do not add profanity/);
  assert.match(bodie, /One or two short spoken sentences/);
}

// Junie Pell: backwoods moonshiner restyle.
{
  const tp = require("node:fs").readFileSync(require("node:path").join(__dirname, "..", "src", "prompts", "translatePrompt.ts"), "utf8");
  assert.match(tp, /juniePell:\s*\n\s*"Example: 'Bring more wire\.' -> \\"\[cackles\] Sugar, tote me a mess more/);
  assert.match(tp, /nothing that mocks poverty/);
}

// Gen Z, Millennial, Gen X: workplace-clean generational styles, meaning-first, no group insults.
{
  const tp = require("node:fs").readFileSync(require("node:path").join(__dirname, "..", "src", "prompts", "translatePrompt.ts"), "utf8");
  for (const key of ["genZ", "millennial", "genX", "genAlpha"]) {
    assert.match(tp, new RegExp(`${key}:\\s*\\n\\s*"Example`));
    assert.ok(tp.includes(`${key.toLowerCase()}: "${key}"`), `${key} normalizes`);
  }
  assert.match(tp, /no cap, it's giving, bussin/);
  assert.match(tp, /lowkey, highkey/);
  assert.match(tp, /literally, I can't even, adulting, totes/);
  assert.match(tp, /whatever, meh, back in my day, as if/);
  assert.match(tp, /skibidi \(weird or off, never crude\)/);
  assert.match(tp, /gyatt \(light, non-sexual slang only; never about anyone's body or looks\)/);
  assert.doesNotMatch(tp, /no gyatt/);
  assert.match(tp, /Workplace-clean: no profanity, no insults, no slurs/);
  assert.match(tp, /\[laughs\] No cap/);
  assert.match(tp, /\[chuckles\] That's so random/);
  assert.match(tp, /\[sighs\] As if that wasn't obvious/);
  assert.doesNotMatch(tp, /comedy/i);
}

// Clean mode for Vernon, Rene, Darlene, Dre, and Steve Gagnon removes profanity requirements while keeping regional voice.
{
  for (const crew of ["vernonCrandall", "reneBoudreaux", "darleneGuidry", "dreLacey"]) {
    const cleanEs = crewPersonaSystemPrompt(crew, "es", "clean");
    const cleanFr = crewPersonaSystemPrompt(crew, "fr", "clean");
    assert.match(cleanEs, /Clean mode is ON/);
    assert.match(cleanEs, /ZERO profanity/);
    assert.doesNotMatch(cleanEs, /at least one genuine, forceful swear word/i);
    assert.doesNotMatch(cleanEs, /at least one real swear word/i);
    assert.doesNotMatch(cleanEs, /swears heavily/i);
    assert.match(cleanFr, /Clean mode is ON/);
  }
  const vernonClean = crewPersonaSystemPrompt("vernonCrandall", "es", "clean");
  assert.match(vernonClean, /Granville, NY/);
  assert.match(vernonClean, /expeditiously/);
  assert.match(crewPersonaSystemPrompt("reneBoudreaux", "es", "clean"), /New Orleans/);
  assert.match(crewPersonaSystemPrompt("darleneGuidry", "es", "clean"), /New Orleans/);
  const vernonJobsite = crewPersonaSystemPrompt("vernonCrandall", "es", "jobsite");
  assert.match(vernonJobsite, /Vernon swears as part of his character/);
  const reneJobsite = crewPersonaSystemPrompt("reneBoudreaux", "es", "jobsite");
  assert.match(reneJobsite, /Rene swears heavily/);
  const darleneJobsite = crewPersonaSystemPrompt("darleneGuidry", "es", "jobsite");
  assert.match(darleneJobsite, /Darlene swears heavily/);
  const steveClean = frenchCrewSystemPrompt("steveGagnon", "clean");
  const steveJobsite = frenchCrewSystemPrompt("steveGagnon", "jobsite");
  assert.notEqual(steveClean, steveJobsite);
  assert.match(steveClean, /clean, polite/i);
}
