/* NEMA wiring reference: required configs, 200.6 / 250.119 vs convention. */
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const root = path.join(__dirname, '..', 'public', 'toolbox', 'js');
const sandbox = {
  console,
  Math,
  Number,
  String,
  Object,
  Array,
  JSON,
  document: { readyState: 'complete', addEventListener() {}, getElementById() { return null; } },
};
sandbox.window = sandbox;
sandbox.globalThis = sandbox;
vm.createContext(sandbox);
vm.runInContext(fs.readFileSync(path.join(root, 'nema-wiring.js'), 'utf8'), sandbox, { filename: 'nema-wiring.js' });

const api = sandbox.__nemaWiringTestApi;
assert.ok(api);
const ids = api.CONFIGS.map((c) => c.id);
for (const id of ['5-15', '5-20', '6-15', '6-20', 'L5-20', 'L5-30', 'L6-20', 'L6-30', 'L14-20', 'L14-30', 'L15-30']) {
  assert.ok(ids.includes(id), 'missing config ' + id);
}

const five15 = api.configById('5-15');
assert.equal(five15.volts, 125);
assert.equal(five15.amps, 15);
const roles = five15.blades.map((b) => b.kind).sort().join(',');
assert.equal(roles, 'gnd,hot,neu');
assert.ok(five15.blades.some((b) => b.code === 'NEC 200.6'));
assert.ok(five15.blades.some((b) => b.code === 'NEC 250.119'));
assert.ok(five15.blades.some((b) => b.code === 'convention'));

const colors = api.COLOR_SYSTEMS;
assert.ok(colors.some((s) => /120\/240/.test(s.title) && /1/.test(s.title)));
assert.ok(colors.some((s) => /208/.test(s.title)));
assert.ok(colors.some((s) => /high-leg/i.test(s.title)));
assert.ok(colors.some((s) => /480/.test(s.title)));
assert.ok(colors.some((s) => /DC/i.test(s.title)));

const mandates = colors.flatMap((s) => s.rows.map((r) => r.mandate)).join('\n');
assert.match(mandates, /NEC 200\.6/);
assert.match(mandates, /NEC 250\.119/);
assert.match(mandates, /NEC 110\.15/);
assert.match(mandates, /Industry convention/);
assert.doesNotMatch(mandates, /NEC 999/);

const highLeg = colors.find((s) => /high-leg/i.test(s.title));
assert.ok(highLeg.rows.some((r) => /110\.15/.test(r.mandate) && /Orange/i.test(r.color)));

/* Faces are drawn as you look at the receptacle. Straight blades have the ground down. */
const blade = (id, kind) => api.configById(id).blades.find((b) => b.kind === kind);
const hots = (id) => api.configById(id).blades.filter((b) => /^hot/.test(b.kind)).map((b) => b.shape).join();
assert.equal(hots('6-50'), 'slot-tall,slot-tall', '6-50R has two vertical slots');
assert.equal(hots('14-30'), 'slot-tall,slot-tall');
assert.equal(hots('14-50'), 'slot-tall,slot-tall');
assert.equal(blade('14-30', 'neu').shape, 'slot-l', 'the 30 A neutral is L-shaped');
assert.equal(blade('14-50', 'neu').shape, 'slot-tall', 'the 50 A neutral is straight');
assert.equal((api.renderDiagram(Object.assign({}, api.configById('14-30'), { blades: [blade('14-30', 'neu')] })).match(/rx="1.2"/g) || []).length, 2, 'an L has two legs');
for (const id of ['5-15', '5-20', 'TT-30']) assert.ok(blade(id, 'neu').x < blade(id, 'hot').x, id + ': neutral is on the left with the ground down');
const turn = (id, kind) => ((blade(id, kind).angle - blade(id, 'gnd').angle) % 360 + 360) % 360;
for (const id of ['L5-20', 'L5-30']) assert.ok(turn(id, 'neu') < turn(id, 'hot'), id + ': ground, neutral, hot clockwise');
for (const id of ['L14-20', 'L14-30']) assert.ok(Math.abs(turn(id, 'neu') - 180) < 1, id + ': neutral opposite the ground, got ' + turn(id, 'neu'));

{ /* Five-wire twist-locks have the ground in the middle, not hidden behind the neutral. */
  const only = (kind) => api.renderDiagram(Object.assign({}, api.configById('L21-30'), { blades: [blade('L21-30', kind)] }));
  assert.match(only('gnd'), /<circle cx="50.0" cy="50.0" r="6.4"/, 'ground pin in the center');
}

const svg = api.renderDiagram(five15);
assert.match(svg, /<svg/);
assert.match(svg, /receptacle/i);

const l5_20 = api.renderDiagram(api.configById('L5-20'));
const l5_30 = api.renderDiagram(api.configById('L5-30'));
const l6_20 = api.renderDiagram(api.configById('L6-20'));
const l6_30 = api.renderDiagram(api.configById('L6-30'));
const l14_20 = api.renderDiagram(api.configById('L14-20'));
const l14_30 = api.renderDiagram(api.configById('L14-30'));
assert.notEqual(l5_20, l5_30);
assert.notEqual(l6_20, l6_30);
assert.notEqual(l14_20, l14_30);
assert.match(l5_20, /20A/);
assert.match(l5_30, /30A/);

console.log('NEMA wiring reference accuracy checks passed');
