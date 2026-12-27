/* Torque lookup, NEC 220 load worksheet, and NEC / UL 508A wire colors. */
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

function load(filename, exportName) {
  const sandbox = {
    console,
    Math,
    Number,
    String,
    Object,
    Array,
    JSON,
    isFinite,
    parseFloat,
    parseInt,
    document: {
      getElementById() { return null; },
      querySelector() { return null; },
      addEventListener() {},
      readyState: 'complete',
    },
  };
  sandbox.window = sandbox;
  sandbox.globalThis = sandbox;
  vm.createContext(sandbox);
  vm.runInContext(
    fs.readFileSync(path.join(__dirname, '..', 'public', 'toolbox', 'js', filename), 'utf8'),
    sandbox,
    { filename: filename }
  );
  const api = sandbox[exportName];
  assert.ok(api, exportName + ' exported from ' + filename);
  return api;
}

const html = fs.readFileSync(path.join(__dirname, '..', 'public', 'toolbox', 'classic', 'index.html'), 'utf8');

let fails = 0;
function ok(name, condition, detail) {
  if (!condition) fails += 1;
  console.log((condition ? '  PASS  ' : '  FAIL  ') + name.padEnd(72) + (detail ?? ''));
}

const torque = load('torque-lookup.js', '__torqueLookupTestApi');
const loadWs = load('load-worksheet.js', '__loadWorksheetTestApi');
const colors = load('wire-colors.js', '__wireColorsTestApi');

console.log('\n--- Torque: UL 486A-B typical AWG lookup ---');
{
  const r = torque.lookupLug('8 AWG', 'slotNarrow');
  ok('8 AWG narrow slot is 25 in-lb', r.ok && r.inLb === 25, JSON.stringify(r));
  ok('8 AWG reports N·m', r.ok && Math.abs(r.nm - (25 / 8.8507457676)) < 1e-9);
  ok('citation names UL 486A-B', /UL 486A-B/.test(r.citation));
  ok('manufacturer marking wins', /Manufacturer marking/.test(r.caveat));
}
{
  const r = torque.lookupLug('4/0', 'splitBolt');
  ok('4/0 split-bolt is 500 in-lb', r.ok && r.inLb === 500, JSON.stringify(r));
}
{
  const r = torque.lookupLug('1 AWG', 'slotNarrow');
  ok('1 AWG narrow slot is not listed', !r.ok && /does not list/i.test(r.error));
}

console.log('\n--- Load worksheet: Table 220.45 lighting demand ---');
{
  const fixtures = {
    method: 'commercial',
    occupancy: 'dwelling',
    voltage: 240,
    system: '1ph',
    sparePct: 0,
    rows: [
      { id: 'a', description: 'Living room cans', type: 'lighting', qty: 10, value: 60, unit: 'W', phase: '1ph', dfOverride: '' },
      { id: 'b', description: 'Hall', type: 'lighting', qty: 4, value: 40, unit: 'W', phase: '1ph', dfOverride: '' },
    ],
  };
  const connected = 10 * 60 + 4 * 40; /* 760 VA */
  const r = loadWs.computeSheet(fixtures);
  ok('small fixture list connected VA is 760', r.connectedVA === connected, String(r.connectedVA));
  /* Table 220.45 dwelling: first 3000 @ 100%. 760 < 3000 → demand = 760 */
  ok('dwelling lighting under 3 kVA is 100%', Math.abs(r.demandVA - 760) < 0.01, String(r.demandVA));
  ok('cites the 2023 table, 220.45', r.cited.indexOf('220.45') !== -1 && r.cited.indexOf('220.42') === -1, r.cited.join());
}
{
  const lighting = loadWs.lightingDemand220_42(10000, 'dwelling');
  /* first 3000 @ 100% = 3000; remaining 7000 @ 35% = 2450; total 5450 */
  ok('10 kVA dwelling lighting demand is 5450 VA', Math.abs(lighting.demandVA - 5450) < 0.01, String(lighting.demandVA));
}
{
  const r = loadWs.computeSheet({
    method: 'commercial',
    occupancy: 'other',
    voltage: 208,
    system: '3ph',
    sparePct: 10,
    rows: [
      { id: 'a', description: 'Office lights', type: 'lighting', qty: 1, value: 5000, unit: 'VA', phase: '3ph', dfOverride: '' },
    ],
  });
  ok('commercial "all others" lighting stays 100%', Math.abs(r.demandVA - 5000) < 0.01, String(r.demandVA));
  ok('spare adder is applied to feeder', Math.abs(r.demandWithSpareVA - 5500) < 0.01, String(r.demandWithSpareVA));
}

{
  /* 2020 dropped the hospital row and raised the hotel steps from 50/40/30 to 60/50/35. */
  const near = (a, b) => Math.abs(a - b) < 0.01;
  ok('hospital lighting is 100%', near(loadWs.lightingDemand220_42(80000, 'hospital').demandVA, 80000));
  ok('hotel lighting is 60 / 50 / 35%', near(loadWs.lightingDemand220_42(120000, 'hotel').demandVA, 12000 + 40000 + 7000));
  const sheet = (rows, method) => loadWs.computeSheet({ method: method || 'commercial', occupancy: 'other', voltage: 480, system: '3ph', sparePct: 0,
    rows: rows.map((r, i) => Object.assign({ id: 'r' + i, description: '', qty: 1, unit: 'VA', phase: '3ph', dfOverride: '' }, r)) });
  const recep = sheet([{ type: 'receptacle', qty: 100, value: 180 }]);
  ok('220.47: receptacles over 10 kVA take 50%', near(recep.demandVA, 14000), String(recep.demandVA));
  ok('the row shows the same demand', near(recep.rows[0].demandVA, 14000), String(recep.rows[0].demandVA));
  const motors = sheet([{ type: 'motor', qty: 2, value: 10000 }, { type: 'motor', value: 4000 }]);
  ok('430.24: 25% of the largest motor is added once', near(motors.demandVA, 24000 + 2500), String(motors.demandVA));
  ok('the rows add up to the total', near(motors.rows.reduce((s, r) => s + r.demandVA, 0), 26500));
  const mixed = sheet([{ type: 'receptacle', qty: 100, value: 180 }, { type: 'motor', value: 10000 }, { type: 'other', value: 1000, dfOverride: 50 }]);
  ok('an override on one row leaves the others alone', near(mixed.demandVA, 14000 + 12500 + 500), String(mixed.demandVA));
  const home = sheet([{ type: 'motor', value: 1000 }], 'dwelling');
  ok('a dwelling adds it too', near(home.demandVA, 1250), String(home.demandVA));
  ok('220.42(A) unit loads', JSON.stringify(loadWs.UNIT_LOADS) === JSON.stringify({ industrial: 2.2, office: 1.3, warehouse: 1.2, retail: 1.9, school: 1.5, hospital: 1.6 }), JSON.stringify(loadWs.UNIT_LOADS));
  const app = fs.readFileSync(path.join(__dirname, '..', 'public/toolbox/js/app.js'), 'utf8');
  const page = fs.readFileSync(path.join(__dirname, '..', 'public/toolbox/classic/index.html'), 'utf8');
  Object.keys(loadWs.UNIT_LOADS || {}).forEach((id) => {
    const rate = loadWs.UNIT_LOADS[id];
    ok(id + ' has one rate everywhere', new RegExp(id + ':\\s+' + rate + '0?,?\\n').test(app) && new RegExp('value="' + id + '">[^<]*\\(' + rate + ' VA').test(page));
  });
  ok('the 125% in the unit loads is not applied twice', !/designAmps = serviceAmps \* 1\.25/.test(app));
}

console.log('\n--- Wire colors: high-leg is CODE; UL 508A yellow interlock ---');
{
  const high = colors.highLegRow();
  ok('high-leg row exists', !!high);
  ok('high-leg color is orange', high && /orange/i.test(high.color));
  ok('high-leg is labeled code', high && high.mandate === 'code');
  ok('high-leg cites 110.15', high && /110\.15/.test(high.cite));
  ok('high-leg text says this one is code, not convention', high && /code, not convention/i.test(high.cite));
}
{
  const yel = colors.ulYellowInterlock();
  ok('UL 508A yellow interlock row present', !!yel);
  ok('yellow interlock is a safety callout', yel && yel.safety === true);
  ok('yellow note mentions disconnect off / live', yel && /disconnect/i.test(yel.note) && /energized|live/i.test(yel.role + yel.note));
  ok('UL 508A section is cited', yel && /66\./.test(yel.section));
}
{
  const grounded = colors.NEC_SYSTEMS[0].rows.filter((r) => r.mandate === 'code');
  ok('NEC 120/240 marks grounded and EGC as code', grounded.length >= 2);
}

console.log('\n--- Markup wiring ---');
ok('torque section exists', /id="sec-torque-lookup"/.test(html));
ok('wire-colors section exists', /id="sec-wire-colors"/.test(html));
ok('load worksheet host exists', /id="lw_rows"/.test(html));
ok('torque script is loaded', /js\/torque-lookup\.js/.test(html));
ok('load worksheet script is loaded', /js\/load-worksheet\.js/.test(html));
ok('wire-colors script is loaded', /js\/wire-colors\.js/.test(html));
ok('nav has torque lookup', /data-target="sec-torque-lookup"/.test(html));
ok('nav has wire colors', /data-target="sec-wire-colors"/.test(html));
ok('UL 508A tab exists', /UL 508A/.test(html));

console.log(fails ? `\n${fails} FAILURE(S)` : '\nAll field-lookup checks passed');
process.exitCode = fails ? 1 : 0;
