// Sesiones de correr sin km exactos: series, cuestas, técnica, por tiempo o
// contando pasos. La importación ya no las descarta ("sin km") y una carrera
// de ese día las marca como hechas aunque el GPS no dé los km del plan.
const test = require('node:test');
const assert = require('node:assert/strict');
const { readKm, readMinutes, kmFromText, distanceFromTexts, coversSession, kmLabel } = require('../utils/sessionKm');
const { parseBundle, planFromBundle, buildPrompt } = require('../services/bundleImport');
const { parsePlanTable, typeOf } = require('../services/planImport');
const { markRunInPlan } = require('../services/planGenerator');
const { addLogEntry, removeLogEntry } = require('../services/planJournal');
const { plannedFor, companionState } = require('../services/coachCompanion');
const { templateFromPlan, planFromTemplate } = require('../utils/coachTools');
const { applySessionEdit } = require('../utils/changeRequests');

const r1 = (n) => Math.round(n * 10) / 10;
const importPlan = (sessions, extra = {}) => parseBundle(JSON.stringify({ plan: { raceDate: '2027-05-16', goalKm: 21.1, sessions }, ...extra }), { defaultYear: 2027 });

test('km de un campo: exactos, rango, aproximados y lo que no es distancia', () => {
  assert.deepEqual(readKm(8), { km: 8, approx: false });
  assert.deepEqual(readKm('8,5 km'), { km: 8.5, approx: false });
  assert.deepEqual(readKm('800 m'), { km: 0.8, approx: false });
  assert.deepEqual(readKm('8-10 km'), { km: 9, approx: true });
  assert.deepEqual(readKm('aprox 8'), { km: 8, approx: true });
  assert.deepEqual(readKm('2 km + 5x1 km + 2 km'), { km: 9, approx: true });
  for (const v of [null, '', 0, 'por sensación', '45 min', '200 pasos']) assert.equal(readKm(v), null, String(v));
  assert.equal(readMinutes("45'"), 45);
  assert.equal(readMinutes('40-50 min'), 45);
  assert.equal(readMinutes('1h30'), 90);
  assert.equal(readMinutes('por sensación'), null);
});

test('km aproximados de un entreno escrito', () => {
  const cases = {
    "15 min suave + 6x800 a 4:30 rec 2' + 10 min suave": 8.6,
    '2 km + 6x1km + 2 km': 10,
    '8 cuestas de 100 m': 0.8,
    '10 repeticiones de 400 metros rec 90 s': 4,
    'fartlek 45 min': 6.9,
    'Fondo 90 min (15 km)': 15,
    'Total 9 km: 2 km + 6x800': 9,
    'caminar 10000 pasos': 7.5,
    'caminata 10.000 pasos': 7.5,
    '4 x 1.500 m': 6,
    '6x800 a ritmo 5K': 4.8,
    'Z2, RPE 6': 0,
    'Pierna 4x10': 0,
  };
  for (const [text, km] of Object.entries(cases)) assert.equal(r1(kmFromText(text)), km, text);
  // El total dicho en el texto es exacto; un detalle del rodaje no es su distancia.
  assert.deepEqual(distanceFromTexts('quality', ['Calidad 6x800, 8 km']), { km: 8, approx: false });
  assert.deepEqual(distanceFromTexts('long', ['Fondo 18 km'], ['últimos 5 km a ritmo maratón']), { km: 18, approx: false });
  assert.deepEqual(distanceFromTexts('easy', ['Rodaje suave'], ['con 4 progresivos de 100 m']), { km: 0, approx: true });
});

test('importación: series, técnica, por tiempo y por pasos entran al plan', () => {
  const b = importPlan([
    { date: '2027-01-04', type: 'easy', km: 8, title: 'Rodaje suave' },
    { date: '2027-01-05', type: 'intervals', km: null, title: '6x800', notes: "15 min suave + 6x800 a 4:30 rec 2' + 10 min suave" },
    { date: '2027-01-06', type: 'technique', km: null, title: 'Técnica', run: 'Técnica A' },
    { date: '2027-01-07', type: 'quality', title: 'Fartlek', min: 45 },
    { date: '2027-01-08', type: 'quality', km: 0, title: 'Escaleras', notes: 'contar pasos, 10 subidas' },
    { date: '2027-01-09', type: 'easy', km: '8-10', title: 'Rodaje' },
    { date: '2027-01-10', type: 'long', title: 'Fondo 18 km' },
    { date: '2027-05-16', type: 'race', title: 'Lima 21K', km: null },
  ], {
    runs: [{ name: 'Técnica A', type: 'technique', steps: [{ kind: 'warmup', min: 10 }, { kind: 'drill', name: 'Skipping A', sets: 3, reps: '20 pasos' }, { kind: 'drill', name: 'Carioca', min: 5 }] }],
  });
  assert.deepEqual(b.plan.skipped, []);
  assert.deepEqual(b.plan.sessions.map((s) => [s.date, s.distanceKm, !!s.kmEstimated]), [
    ['2027-01-04', 8, false],
    ['2027-01-05', 8.6, true],
    ['2027-01-06', 2.4, true],
    ['2027-01-07', 6.9, true],
    ['2027-01-08', 0, true], // no dice cuánto: entra sin km, no se inventa
    ['2027-01-09', 9, true],
    ['2027-01-10', 18, false],
    ['2027-05-16', 21.1, false], // la carrera toma los km de la meta
  ]);
  assert.equal(b.plan.sessions[3].description, '45 min');
  const { summary } = planFromBundle(b.plan);
  assert.equal(summary.count, 8);
  assert.equal(summary.estimatedCount, 5);
});

test('importación: gym, otros deportes y lo que no es de correr siguen fuera del plan', () => {
  const b = importPlan([
    { date: '2027-01-04', type: 'gym', gym: 'Pierna' },
    { date: '2027-01-05', gym: 'Empuje' },
    { date: '2027-01-06', type: 'easy', gym: 'Core', km: null },
    { date: '2027-01-07', type: 'technique', title: 'Técnica', gym: 'Pierna' },
    { date: '2027-01-08', type: 'gym', gym: 'Pierna', run: 'Escaleras' },
    { date: '2027-01-09', title: 'Bici 60 min' },
    { date: '2027-01-10', title: 'Cita con el fisio' },
    { date: '2027-01-11', type: 'easy', km: 800 },
    { date: '2027-01-12', type: 'race', title: 'Carrera sorpresa' },
  ]);
  assert.deepEqual(b.plan.gymOnlyDays.map((g) => g.date), ['2027-01-04', '2027-01-05', '2027-01-06']);
  assert.deepEqual(b.plan.sessions.map((s) => [s.date, s.type, s.gymRoutine]), [['2027-01-07', 'technique', 'Pierna'], ['2027-01-08', 'technique', 'Pierna']]);
  assert.deepEqual(b.plan.skipped.map((s) => s.reason), ['no es de correr', 'sin km', 'km fuera de rango', 'sin km']);
});

test('importación: correr y gimnasio el mismo día entran los dos, aunque correr no diga los km', () => {
  const b = parseBundle(JSON.stringify({ plan: { sessions: [
    { date: '2027-01-05', type: 'easy', km: null, title: 'Trote suave', gym: 'Pierna' },
    { date: '2027-01-06', type: 'easy', km: null, title: 'Pierna y core', gym: 'Pierna' },
    { date: '2027-01-07', type: 'recovery', km: null, notes: 'Salir a correr sin reloj', gym: 'Torso' },
  ] } }));
  assert.deepEqual(b.plan.sessions.map((x) => [x.date, x.gymRoutine]), [['2027-01-05', 'Pierna'], ['2027-01-07', 'Torso']]);
  assert.deepEqual(b.plan.gymOnlyDays, [{ date: '2027-01-06', gym: 'Pierna' }]);
});

test('importación: un paso contado o sin medida no invalida la rutina', () => {
  const { runs } = parseBundle(JSON.stringify({ runs: [
    { name: 'Técnica', type: 'technique', steps: [{ kind: 'drill', name: 'Skipping', sets: 3, reps: '20 pasos' }, { kind: 'drill', reps: 20, note: 'Pasos al muslo' }, { kind: 'drill', name: 'Braceo', min: 2 }] },
    { name: 'Cuestas', type: 'hills', steps: [{ kind: 'warmup', min: '10-15 min' }, { kind: 'cuestas', repeat: 8, note: 'cuesta corta' }] },
    { name: '6x400', type: 'series', steps: [{ kind: 'interval', repeat: 6, m: '400 m', restMin: '1:30' }] },
    { name: 'Mal', steps: [{ kind: 'volar' }] },
  ] }));
  assert.deepEqual(runs[0].value.steps.map((s) => [s.note, s.durationMin]), [['Skipping · 3 × 20 pasos', 0.5], ['Pasos al muslo · 20 reps', 0.33], ['Braceo · 2 min', 2]]);
  assert.equal(runs[0].estimated, undefined);
  assert.equal(runs[1].estimated, true);
  assert.equal(runs[1].value.steps[0].durationMin, 12.5);
  assert.equal(runs[1].value.steps[1].note, 'cuesta corta · tiempo aprox.');
  assert.deepEqual([runs[2].value.steps[0].distanceKm, runs[2].value.steps[0].restDurationMin], [0.4, 1.5]);
  assert.ok(runs[3].error);
});

test('hoja pegada: series y técnica sin km entran; con total en otra celda manda el total', () => {
  const { sessions, skipped } = parsePlanTable('5 ene\tMar\tRodaje suave\t6\n6 ene\tMié\t2 km + 6x800 + 2 km\t9\n7 ene\tJue\tFartlek 40 min\t\n8 ene\tVie\tTécnica de carrera\t\n9 ene\tSáb\tCumpleaños\t', { defaultYear: 2027 });
  assert.deepEqual(sessions.map((s) => [s.distanceKm, !!s.kmEstimated]), [[6, false], [9, false], [6.2, true], [0, true]]);
  assert.equal(skipped.length, 1);
  // "de carrera" no la vuelve competencia.
  assert.equal(sessions[3].type, 'technique');
  assert.equal(typeOf('Carrera continua 40 min'), 'easy');
  assert.equal(typeOf('Carrera 10K'), 'race');
});

test('una carrera marca la sesión sin km exactos aunque el GPS dé otra distancia', () => {
  const plan = () => ({ sessions: [{ _id: 'a', date: '2027-01-05', type: 'intervals', distanceKm: 8.6, kmEstimated: true }, { _id: 'b', date: '2027-01-06', type: 'easy', distanceKm: 8 }] });
  assert.ok(markRunInPlan(plan(), '2027-01-05', 2.2));
  assert.equal(markRunInPlan(plan(), '2027-01-06', 2.2), null); // con km exactos sigue el 60 %
  assert.equal(coversSession({ distanceKm: 0, kmEstimated: true }, 0.4), true);
  assert.equal(coversSession({ distanceKm: 8, kmEstimated: true }, 0), false);
  // Al borrar una entrada, otra del mismo día la sigue cumpliendo.
  const p = plan();
  addLogEntry(p, { date: '2027-01-05', km: 3 });
  addLogEntry(p, { date: '2027-01-05', km: 1 });
  p.log.forEach((e, i) => { e._id = String(i); });
  removeLogEntry(p, '0');
  assert.deepEqual([p.sessions[0].done, p.sessions[0].doneKm], [true, 1]);
});

test('el coach ve la sesión sin km (no dice descanso) y no reclama los km aproximados', () => {
  const plan = { sessions: [{ date: '2027-01-05', type: 'technique', title: 'Técnica', distanceKm: 0, kmEstimated: true }, { date: '2027-01-06', type: 'intervals', title: '6x800', distanceKm: 8.6, kmEstimated: true }] };
  assert.equal(plannedFor('2027-01-05', { plan }).kind, 'run');
  assert.match(companionState({ today: '2027-01-06', name: 'ana', plan }).bubble, /6x800 ≈ 8,6 km/);
  assert.doesNotMatch(companionState({ today: '2027-01-06', name: 'ana', plan, todayRuns: [{ km: 2 }] }).bubble, /tocaban/);
  assert.equal(kmLabel({ distanceKm: 0, kmEstimated: true }), '');
  assert.equal(kmLabel({ distanceKm: 8 }), '8 km');
});

test('plantillas y ajustes del coach conservan (o quitan) la marca de aproximado', () => {
  const src = { startDate: '2027-01-04', raceDate: '2027-01-05', sessions: [{ date: '2027-01-05', type: 'intervals', distanceKm: 8.6, kmEstimated: true }] };
  assert.equal(planFromTemplate(templateFromPlan(src, 'Base'), { startDate: '2027-02-01' }).sessions[0].kmEstimated, true);
  const s = { ...src.sessions[0] };
  applySessionEdit({}, s, { title: 'Series', distanceKm: 8.6 });
  assert.equal(s.kmEstimated, true);
  applySessionEdit({}, s, { distanceKm: 7 });
  assert.equal(s.kmEstimated, false);
});

test('el prompt pide no omitir ni inventar los km de series, técnica o pasos', () => {
  const p = buildPrompt({ today: '2026-12-31' });
  assert.ok(p.includes('NO tienen km exactos'));
  assert.ok(p.includes('"km": null'));
  assert.ok(p.includes('20 pasos'));
});
