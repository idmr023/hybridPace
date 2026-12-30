const test = require('node:test');
const assert = require('node:assert/strict');
const { parseBundle } = require('../services/bundleImport');
const { routinesFromBundle, routinesSummary } = require('../services/groupRoutines');

test('plan del grupo: también trae las rutinas de gimnasio y de correr', () => {
  const text = JSON.stringify({
    plan: { sessions: [{ date: '2027-01-05', type: 'easy', km: 8, gym: 'Pierna' }] },
    gym: [{ name: 'Pierna', exercises: [{ name: 'Sentadilla', sets: 4, reps: '8-10', weightKg: 60, restSec: 120 }] }],
    runs: [{ name: '6x800', type: 'intervals', steps: [{ kind: 'interval', repeat: 6, km: 0.8, target: '4:30', restMin: 2 }] }],
  });
  const r = routinesFromBundle(parseBundle(text, { defaultYear: 2027 }));
  assert.ok(r.gymCsv.includes('Pierna'));
  assert.deepEqual(r.runs.map((x) => x.name), ['6x800']);
  assert.deepEqual(routinesSummary(r).runs, ['6x800']);
});

test('plan del grupo sin rutinas: nada que copiar', () => {
  const text = JSON.stringify({ plan: { sessions: [{ date: '2027-01-05', type: 'easy', km: 8 }] }, gym: [], runs: [] });
  assert.equal(routinesFromBundle(parseBundle(text, { defaultYear: 2027 })), null);
  assert.equal(routinesSummary(null), null);
});

test('gimnasio del prompt: pirámide, por lado, superserie, libras y notas', () => {
  const text = JSON.stringify({ gym: [{ name: 'Pierna', exercises: [
    { name: 'Prensa de piernas', sets: [{ reps: 12, weightKg: 100 }, { reps: 10, weightKg: 120 }, { reps: 8, weightKg: 140 }], restSec: 90 },
    { name: 'Zancada con mancuernas', sets: 3, reps: '10 por pierna', weightKg: 12, superset: 'A' },
    { name: 'Curl femoral', sets: 3, reps: '12', weightLb: 50, notes: 'RIR 2' },
  ] }] });
  const csv = parseBundle(text, { defaultYear: 2027 }).gymCsv.split('\n');
  assert.equal(csv[1], 'Pierna;Prensa de piernas;3;8-12;140;90;12×100 / 10×120 / 8×140');
  assert.equal(csv[2], 'Pierna;Zancada con mancuernas;3;10;12;;por lado · Superserie A');
  assert.equal(csv[3], 'Pierna;Curl femoral;3;12;"22,75";;RIR 2');
});

test('el prompt explica todo lo de las rutinas de gimnasio', () => {
  const { buildPrompt } = require('../services/bundleImport');
  const p = buildPrompt({ only: 'gym', today: '2027-01-01' });
  for (const k of ['perSide', 'superset', 'restSec', 'weightKg', 'seconds', 'warmup', 'libras']) assert.ok(p.includes(k), k);
});
