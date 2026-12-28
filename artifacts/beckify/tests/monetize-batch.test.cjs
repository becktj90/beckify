/* Monetize-without-wrecking-quality batch: photos, affiliate tags, counts, Kestrel Heavy route. */
const fs = require("node:fs");
const path = require("node:path");

const root = path.join(__dirname, "..");
const vespaSrc = fs.readFileSync(path.join(root, "src/components/VespaPartsCatalog.tsx"), "utf8");
const vespaPageSrc = fs.readFileSync(path.join(root, "src/pages/vespa-p200e.tsx"), "utf8");
const siteContent = fs.readFileSync(path.join(root, "src/data/site-content.ts"), "utf8");
const siteStats = fs.readFileSync(path.join(root, "src/data/site-stats.ts"), "utf8");
const homeSrc = fs.readFileSync(path.join(root, "src/pages/home.tsx"), "utf8");
const sitemapSrc = fs.readFileSync(path.join(root, "src/pages/sitemap.tsx"), "utf8");
const footerSrc = fs.readFileSync(path.join(root, "src/components/sections/Footer.tsx"), "utf8");
const houseAds = fs.readFileSync(path.join(root, "src/components/ads/MinimalAdUnit.tsx"), "utf8");
const sitemapGen = fs.readFileSync(path.join(root, "scripts/generate-sitemap.mjs"), "utf8");
const staticRoutes = fs.readFileSync(path.join(root, "scripts/generate-static-routes.mjs"), "utf8");
const toolboxHtml = fs.readFileSync(path.join(root, "public/toolbox/classic/index.html"), "utf8");
const appSrc = fs.readFileSync(path.join(root, "src/App.tsx"), "utf8");

let failures = 0;
function ok(name, condition, detail) {
  if (!condition) failures += 1;
  console.log((condition ? "  PASS  " : "  FAIL  ") + name + (detail ? " — " + detail : ""));
}

console.log("\n--- Removed product catalogs ---");
const catalogPath = /(?:["'`])\/(?:gear|made-in-america)(?:["'`/])/;
const publicSurface = [homeSrc, siteContent, sitemapSrc, footerSrc, houseAds].join("\n");
ok("removed /gear and /made-in-america from public links", !catalogPath.test(publicSurface));
// Affiliate paths redirect to toolbox; merchandise paths open Shopify.
// made-in-america stays fully gone. No catalog page modules.
const redirectPaths = ["gear", "products"];
ok(
  "removed catalog page modules from the React router",
  !/pages\/(?:gear|made-in-america|products|shop|store)/.test(appSrc) &&
    !/path=["']\/made-in-america["']/.test(appSrc),
);
ok(
  "legacy catalog paths redirect to /toolbox/",
  redirectPaths.every(
    (seg) =>
      new RegExp(`path=["']/${seg}["'][\\s\\S]{0,120}Redirect to=["']/toolbox/["']`).test(appSrc),
  ),
);
ok("removed catalog URLs from the XML sitemap generator", !catalogPath.test(sitemapGen));
const publicSitemap = fs.readFileSync(path.join(root, "public/sitemap.xml"), "utf8");
ok(
  "removed catalog URLs from the published sitemap.xml",
  !/beckify\.com\/(?:gear|made-in-america)(?:\/|<|\?|#|$)/.test(publicSitemap),
);
ok(
  "static route shells keep redirect stubs only",
  redirectPaths.every((seg) => new RegExp(`\\["${seg}", "/toolbox/"\\]`).test(staticRoutes)) &&
    !/\["made-in-america"/.test(staticRoutes),
);
ok("catalog page modules are gone", !fs.existsSync(path.join(root, "src/pages/gear.tsx")) && !fs.existsSync(path.join(root, "src/pages/made-in-america.tsx")));
ok("lookbook data and GearCard are gone", !fs.existsSync(path.join(root, "src/data/gear-recommendations.ts")) && !fs.existsSync(path.join(root, "src/components/gear/GearCard.tsx")));

ok("shop and store open the external storefront", ["shop", "shop/", "store", "store/"].every((slug) => appSrc.includes(`<Route path="/${slug}" component={StoreRedirect} />`)) && ["shop", "store"].every((slug) => staticRoutes.includes(`["${slug}", SHOP_ORIGIN]`)));

console.log("\n--- Vespa BOM ---");
const amazonAsins = [...vespaSrc.matchAll(/amazonAffiliateUrl\("([A-Z0-9]{10})"\)/g)].map((m) => m[1]);
ok("vespa has contextual Amazon product links", amazonAsins.length >= 20, String(amazonAsins.length));
ok("Amazon URL construction is centralized", vespaSrc.includes('const AMAZON_ASSOCIATE_TAG = "beckify-20"') && vespaSrc.includes("https://www.amazon.com/dp/${asin}?tag=${AMAZON_ASSOCIATE_TAG}"));
ok("all affiliate ASINs use the validated helper", !/href:\s*"https:\/\/www\.amazon\.com/.test(vespaSrc));
ok("affiliate ASINs are unique", new Set(amazonAsins).size === amazonAsins.length);
ok("order-history ref params removed", !/ppx_od|ppx_yo|gp\/product/.test(vespaSrc));
ok("BOM disclosure sits above the parts table", vespaSrc.indexOf("As an Amazon Associate") < vespaSrc.indexOf("Bill of materials table"));
ok("Amazon table links keep rel=sponsored", vespaSrc.includes('part.href.includes("amazon.com") ? "sponsored noopener noreferrer"'));
ok("Amazon actions disclose paid links inline", vespaSrc.includes('"Amazon (paid link)"'));
ok("Amazon prices are not rendered from stale catalog data", vespaSrc.includes("See retailer") && /supplier === "Amazon"|isAmazonSourcedPart\(/.test(vespaSrc));
ok("price column is explicitly historical", vespaSrc.includes("Build cost (historical)"));
ok("unverified DZ47 listing is withheld", !amazonAsins.includes("B07QWWPXLZ") && /DZ47-125 2P circuit breaker — DC suitability unverified[\s\S]{0,220}Installed part; listing withheld/.test(vespaSrc));
ok("DC breaker warning covers the required checks", ["DC voltage", "interrupting rating", "polarity requirements", "fault-current coordination"].every((term) => vespaSrc.includes(term)));

function partSlug(name) {
  return name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
}
function catalogPartBlocks(src) {
  return [...src.matchAll(/\n  \{\n    category:[\s\S]*?\n  \},/g)].map((match) => match[0]);
}
const catalogBlocks = catalogPartBlocks(vespaSrc);
const catalogUsesStableSlug = /part\.slug \?\? partSlug\(part\.name\)/.test(vespaSrc);
const catalogAnchors = new Set();
for (const block of catalogBlocks) {
  const name = (block.match(/\n    name: "([^"]+)"/) || [])[1];
  const slug = (block.match(/\n    slug: "([^"]+)"/) || [])[1];
  if (slug && catalogUsesStableSlug) catalogAnchors.add(slug);
  else if (name) catalogAnchors.add(partSlug(name));
}
const narrativePartNames = [...vespaPageSrc.matchAll(/<Part name="([^"]+)"/g)].map((match) => match[1]);
const unresolvedNarrativeParts = [...new Set(narrativePartNames.filter((name) => !catalogAnchors.has(partSlug(name))))];
ok("narrative part links resolve to catalog row anchors", catalogBlocks.length > 0 && narrativePartNames.length > 0 && unresolvedNarrativeParts.length === 0, unresolvedNarrativeParts.join(", "));
ok("both narrative breaker links still target the historical DZ47 row", narrativePartNames.filter((name) => name === "DZ47-125 2P circuit breaker").length === 2 && catalogAnchors.has("dz47-125-2p-circuit-breaker"));

const renderUsesAmazonSourceHelper = /isAmazonSourcedPart\(part\) \? \(/.test(vespaSrc);
const amazonPriceLeaks = catalogBlocks.flatMap((block) => {
  const name = (block.match(/\n    name: "([^"]+)"/) || [])[1] || "(unnamed)";
  const supplier = (block.match(/\n    supplier: "([^"]+)"/) || [])[1] || "";
  const price = (block.match(/\n    price: "([^"]+)"/) || [])[1] || "";
  const amazonHref = /amazonAffiliateUrl\(|amazon\.com/.test(block);
  const markedAmazonSourced = /\n    amazonSourced: true/.test(block);
  const withheldAmazonPrice = /DZ47-125/.test(name) && Boolean(price);
  const amazonSourced = supplier === "Amazon" || amazonHref || markedAmazonSourced || withheldAmazonPrice;
  if (!amazonSourced) return [];
  const helperRecognizesRow = supplier === "Amazon" || amazonHref || markedAmazonSourced;
  const hidden = /See retailer/.test(vespaSrc) && (renderUsesAmazonSourceHelper ? helperRecognizesRow : supplier === "Amazon");
  return hidden ? [] : [`${name} ${price}`.trim()];
});
ok("no Amazon-sourced catalog price can render", catalogBlocks.length > 0 && amazonPriceLeaks.length === 0, amazonPriceLeaks.join(", "));
ok("QS motor row is linked", vespaSrc.includes("qs-motor.com/product/10inch-4000w-v3-type-e-scooter-hub-motor"));
ok("VOTOL controller row is linked", vespaSrc.includes("qsmotor.com/product/votol-controller-em-100"));
ok("Daly BMS row is linked to manufacturer", vespaSrc.includes("dalybms.com"));
ok("eBay-only rows stay Not linked rather than guessed ASINs", vespaSrc.includes("25mm three-wire twist throttle") && vespaSrc.includes("LED headlight") && !/name: "25mm three-wire twist throttle"[\s\S]{0,180}href:/.test(vespaSrc));

console.log("\n--- Counts ---");
const { PUBLIC_CALCULATOR_COUNT } = require(path.join(root, "src/data/toolbox-tools.mjs"));
const navTargets = [...toolboxHtml.matchAll(/<button class="nav-btn"[^>]*data-target="([^"]+)"/g)].map((m) => m[1]);
const excludedNav = new Set([
  "sec-wire-ref", "sec-conduit-ref", "sec-conduit-guide",
  "sec-ip-rating", "sec-nema-class", "sec-nema-wiring", "sec-wire-colors", "sec-nec-tables", "sec-projects",
]);
const liveCalculatorCount = new Set(navTargets.filter((id) => !excludedNav.has(id))).size;
ok("calculator count is derived from toolbox-tools", /from "\.\/toolbox-tools\.mjs"/.test(siteStats));
ok("game count constant is 2", /PUBLIC_GAME_COUNT: number = 2/.test(siteStats));
ok("calculator count matches live toolbox nav", PUBLIC_CALCULATOR_COUNT === liveCalculatorCount, `${PUBLIC_CALCULATOR_COUNT} vs nav ${liveCalculatorCount}`);
ok("home toolbox copy uses the calculator constant", homeSrc.includes("PUBLIC_CALCULATOR_COUNT") && homeSrc.includes("calculators"));
ok("home names EMP/EMC, homework EE, LP, and number-base", /EMP\/EMC/.test(homeSrc) && /homework EE/.test(homeSrc) && /linear-programming optimizer/.test(homeSrc) && /number-base converter/.test(homeSrc));
ok("home deep-links EMP, homework EE, LP, and number-base through canonical pages", homeSrc.includes("HOME_MORE_TOOLS") && homeSrc.includes("toolboxPermalink") && [
  "emp-emc-shielding",
  "magnetic-circuit",
  "transient-circuits",
  "phasor-diagram",
  "semiconductor-iv",
  "fiber-link",
  "gaussian-beam",
  "lp-optimizer",
  "number-base-converter",
  "pitch-hum-identifier",
  "audio-spectrum-analyzer",
  "sound-level-meter",
  "lux-light-meter",
].every((slug) => homeSrc.includes(slug) || fs.readFileSync(path.join(root, "src/data/seo-copy.mjs"), "utf8").includes(`slug: "${slug}"`)));
ok("sitemap chips link canonical tool pages", sitemapSrc.includes("return match ? `/toolbox/${match[0]}/#${anchor}` : `/toolbox/classic/#${anchor}`"));
ok("home games copy uses the game constant", homeSrc.includes("PUBLIC_GAME_COUNT") && homeSrc.includes("browser game"));
ok("toolbox header uses the shared calculator count", toolboxHtml.includes(`${PUBLIC_CALCULATOR_COUNT} calculators plus reference tables`));
ok("sitemap uses PUBLIC_CALCULATOR_COUNT", sitemapSrc.includes("PUBLIC_CALCULATOR_COUNT"));
ok("sitemap games line includes Kestrel Heavy", sitemapSrc.includes("Kestrel Heavy") && !sitemapSrc.includes("Toot Troopers"));
ok("sitemap lists EMP/EMC with a working hash link", sitemapSrc.includes('t("EMP / EMC Shielding", "sec-emp-emc")'));
ok("sitemap lists LP optimizer with a working hash link", sitemapSrc.includes('t("Linear Programming Optimizer", "sec-lp-optimizer")'));
ok("sitemap lists phone sensor field tools", [
  't("Pitch / Hum Identifier", "sec-pitch-hum")',
  't("FFT / Audio Spectrum", "sec-audio-spectrum")',
  't("Sound Level Meter", "sec-sound-level")',
  't("Lux / Light Meter", "sec-lux-meter")',
].every((entry) => sitemapSrc.includes(entry)));
ok("sitemap lists cable schedule with a working hash link", sitemapSrc.includes('t("Cable Schedule Generator", "sec-cable-schedule")'));
ok("sitemap lists battery bank with a working hash link", sitemapSrc.includes('t("Battery Bank Calculator", "sec-battery-bank")'));
ok("sitemap lists Battery Pack Designer in the e-bike group", sitemapSrc.includes('t("Battery Pack Designer", "sec-ebike-tools")'));
ok("sitemap lists motor nameplate with a working hash link", sitemapSrc.includes('t("Motor Nameplate Analyzer", "sec-motor-nameplate")'));
ok("sitemap lists NEMA wiring with a working hash link", sitemapSrc.includes('t("NEMA Wiring & Color Codes", "sec-nema-wiring")'));
ok("sitemap lists the homework EE set", [
  't("Magnetic Circuit Workbench", "sec-magnetic-circuit")',
  't("Phasor Diagram Workbench", "sec-phasor-diagram")',
  't("Transient Circuit Lab", "sec-transient-circuits")',
  't("Semiconductor Device I-V", "sec-semiconductor-iv")',
  't("Fiber Link / NA", "sec-fiber-link")',
  't("Gaussian Beam", "sec-gaussian-beam")',
].every((entry) => sitemapSrc.includes(entry)));
const gameNames = [...siteContent.matchAll(/name: "([^"]+)"/g)].map((m) => m[1]).filter((name) => ["Kestrel Heavy"].includes(name));
ok("site-content lists 1 game", gameNames.length === 1, gameNames.join(", "));
ok("removed titles are not listed", !["Cosmic Cadet", "Booty Butt Scooter", "Finger Runner", "Toot Troopers", "Apollo & Rocco Run", "Pup Planet"].some((name) => siteContent.includes(`name: "${name}"`)));
ok("HexGL is not listed", !/name: "HexGL"/.test(siteContent));

console.log("\n--- Kestrel Heavy route ---");
ok("hub Play Now points at /games/kestrel-heavy", /name: "Kestrel Heavy"[\s\S]{0,400}url: "\/games\/kestrel-heavy"/.test(siteContent));
ok("React route exists", appSrc.includes('path="/games/kestrel-heavy"'));
ok("standalone Unity arcade page exists", fs.existsSync(path.join(root, "public/arcade/kestrel-heavy/index.html")));
ok("toolbox no longer embeds the full arcade canvas", !/id="arcadeCanvas"/.test(toolboxHtml));
ok("toolbox keeps a games-page link", toolboxHtml.includes("/games/kestrel-heavy/"));
ok("toolbox no longer loads arcade.js", !/src="js\/arcade\.js"/.test(toolboxHtml));

console.log("\n--- E-bike Battery Pack Designer ---");
ok("e-bike tools listed under Specialist tools; section holds Battery Pack Designer", /07 · Specialist tools<\/span>[\s\S]{0,400}href="#sec-ebike-tools"/.test(toolboxHtml) && /Battery Pack Designer/.test(toolboxHtml));
ok("e-bike section has a Battery Pack Designer canvas", /id="eb-battery-designer"/.test(toolboxHtml) && /id="ebd_canvas"/.test(toolboxHtml));
ok("pack designer includes a 3D inspect canvas", /id="ebd_canvas_3d"/.test(toolboxHtml) && /id="ebd_view_3d"/.test(toolboxHtml));
ok("toolbox loads the pack designer script", /src="js\/ebike-battery-designer\.js"/.test(toolboxHtml));
ok("no external batterydesigner.com launch CTA", !/href="https:\/\/batterydesigner\.com"/.test(toolboxHtml));
ok("home chip deep-links the battery pack designer", fs.readFileSync(path.join(root, "src/data/seo-copy.mjs"), "utf8").includes('slug: "battery-build-designer"') && homeSrc.includes("HOME_MORE_TOOLS"));

process.exitCode = failures ? 1 : 0;
