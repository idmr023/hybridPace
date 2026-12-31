const test = require('node:test');
const assert = require('node:assert/strict');
const { buildPrompt, parseBundle, planFromBundle } = require('../services/bundleImport');
const { parsePlanTable, buildImportedPlan, yearFor } = require('../services/planImport');
const { carryProgress, keepGroupPast, pastSummary } = require('../services/importedPlan');

// Quien cambia de app a mitad del plan trae también las semanas que ya pasaron.

const today = '2026-12-31';
const J = (sessions, meta = {}) => JSON.stringify({ plan: { raceName: 'Media', raceDate: '2027-01-31', goalKm: 21.1, ...meta, sessions } });
const gen = (text, opts = {}) => planFromBundle(parseBundle(text, { today, ...opts }).plan).gen;
const dates = (g) => g.sessions.map((s) => s.date);
const E = (date, extra = {}) => ({ date, type: 'easy', km: 8, title: 'Rodaje', ...extra });

test('prompt: pide el plan completo, no desde hoy', () => {
  for (const only of [null, 'plan', 'group']) {
    const p = buildPrompt({ only, today });
    assert.match(p, /COMPLETO, desde su primer día/);
    assert.match(p, /NO empieces desde hoy/);
    assert.match(p, /en qué semana voy/);
    assert.match(p, /"doneKm"/);
  }
  assert.doesNotMatch(buildPrompt({ only: 'nutrition', today }), /en qué semana voy/);
  assert.match(buildPrompt({ only: 'gym', today }), /Incluye TODO/);
});

test('las sesiones anteriores a hoy entran, con su semana', () => {
  const g = gen(J([E('2026-12-07'), E('2026-12-14'), E('2026-12-28'), E('2027-01-04')]));
  assert.deepEqual(dates(g), ['2026-12-07', '2026-12-14', '2026-12-28', '2027-01-04']);
  assert.deepEqual(g.sessions.map((s) => s.week), [1, 2, 4, 5]);
  assert.deepEqual(pastSummary(g, today), { count: 3, done: 0, carried: 0, kept: 0 });
});

test('fechas sin año: el plan que empezó en noviembre no se va al año siguiente', () => {
  const sheet = 'Fecha\tEntreno\tKm\n10/11\tRodaje\t8\n12/11\tRodaje\t8\n05/01\tFondo\t12\n14/03\tCarrera\t21';
  const expected = ['2026-11-10', '2026-11-12', '2027-01-05', '2027-03-14'];
  assert.deepEqual(parsePlanTable(sheet, { today: '2027-01-08' }).sessions.map((s) => s.date), expected);
  assert.deepEqual(parsePlanTable(sheet, { today: '2027-01-08', raceDate: '2027-03-14' }).sessions.map((s) => s.date), expected);
  assert.deepEqual(dates(gen(sheet, { today: '2027-01-08' })), expected);
  // JSON de la IA sin año, con la carrera fechada.
  assert.deepEqual(dates(gen(J([E('10/11'), E('05/01')], { raceDate: '2027-03-14' }), { today: '2027-01-08' })), ['2026-11-10', '2027-01-05']);
  assert.equal(gen(J([E('28 dic'), E('4 ene')], { raceDate: '31 ene' })).raceDate, '2027-01-31');
});

test('yearFor: hacia adelante, hacia atrás y sin referencia', () => {
  assert.equal(yearFor({ m: 1, d: 5 }, { today }), 2027); // empieza la próxima semana
  assert.equal(yearFor({ m: 6, d: 1 }, { today }), 2026); // empezó hace 7 meses
  assert.equal(yearFor({ m: 3, d: 1 }, { today }), 2027);
  assert.equal(yearFor({ m: 11, d: 1 }, { raceDate: '2027-03-14' }), 2026);
  assert.equal(yearFor({ m: 11, d: 1 }, { defaultYear: 2030 }), 2030);
});

test('un plan con todo después de la carrera avisa en vez de guardarse vacío', () => {
  assert.throws(() => buildImportedPlan([{ date: '2027-11-10', type: 'easy', distanceKm: 8 }], { raceDate: '2027-03-14' }), /después de la carrera/);
});

test('lo que el plan ya marca como hecho entra hecho, nunca en el futuro', () => {
  const g = gen(J([
    E('2026-12-07', { done: true, doneKm: 7.5 }), E('2026-12-09', { done: 'sí' }), E('2026-12-10', { done: false }), E('2026-12-11', { done: 'no' }),
    E('2026-12-12', { hecho: '✅', kmReales: '9 km' }), E('2027-01-04', { done: true, doneKm: 8 }),
  ]));
  const { gen: out } = carryProgress(g, [], { today });
  assert.deepEqual(out.sessions.map((s) => [s.date.slice(5), s.done, s.doneKm]), [
    ['12-07', true, 7.5], ['12-09', true, undefined], ['12-10', false, undefined], ['12-11', false, undefined], ['12-12', true, 9], ['01-04', false, undefined],
  ]);
  // Dos entrenos el mismo día: hecho solo si hizo los dos.
  assert.equal(gen(J([E('2026-12-07', { done: true }), E('2026-12-07')])).sessions[0].done, false);
  assert.equal(gen(J([E('2026-12-07'), E('2026-12-07', { done: true })])).sessions[0].done, false);
});

// ───── Reimportar sin perder lo anterior ─────

const plan = (sessions, extra = {}) => ({ active: true, raceDate: '2027-01-31', startDate: sessions[0].date, sessions, log: [], ...extra });
const D = (date, extra = {}) => ({ _id: `old-${date}`, date, type: 'easy', distanceKm: 8, title: 'Vieja', done: false, ...extra });
let n = 0;
const carry = (g, plans) => carryProgress(g, plans, { today, newId: () => `new-${n++}` });

test('reimportar: un día ya marcado sigue hecho y la bitácora se queda', () => {
  const old = plan([D('2026-12-28', { done: true, doneKm: 7.8, sessionCode: 'ABC' }), D('2027-01-04')], {
    log: [
      { _id: 'e1', date: '2026-12-28', km: 7.8, source: 'app', externalId: 'app:ABC', planSessionId: 'old-2026-12-28' },
      { _id: 'e2', date: '2026-12-29', km: 5, source: 'manual' },
    ],
  });
  const { gen: g, carried, kept } = carry(gen(J([E('2026-12-07'), E('2026-12-28'), E('2027-01-04')])), [old]);
  assert.deepEqual([carried, kept], [1, 0]);
  const s = g.sessions.find((x) => x.date === '2026-12-28');
  assert.deepEqual([s.title, s.done, s.doneKm, s.sessionCode], ['Rodaje', true, 7.8, 'ABC']);
  assert.deepEqual(g.log.map((e) => [e.date, e.km, e._id, e.planSessionId]), [['2026-12-28', 7.8, undefined, s._id], ['2026-12-29', 5, undefined, undefined]]);
});

test('reimportar solo lo que falta: las semanas anteriores de esa carrera se quedan', () => {
  const old = plan([D('2026-12-07', { done: true }), D('2026-12-09'), D('2026-12-30'), D('2027-01-04')]);
  const { gen: g, carried, kept } = carry(gen(J([E('2026-12-31'), E('2027-01-11')])), [old]);
  assert.deepEqual(dates(g), ['2026-12-07', '2026-12-09', '2026-12-30', '2026-12-31', '2027-01-11']);
  assert.deepEqual([carried, kept, g.startDate], [1, 3, '2026-12-07']);
  assert.deepEqual(g.weeks.map((w) => [w.index, w.targetKm]), [[1, 16], [4, 16], [6, 8]]);
});

test('otra carrera: no arrastra las sesiones del plan anterior', () => {
  const old = plan([D('2026-12-07', { done: true }), D('2026-12-28', { done: true, doneKm: 8 })], { raceDate: '2027-05-16' });
  const { gen: g, kept } = carry(gen(J([E('2026-12-28'), E('2027-01-11')])), [old]);
  assert.deepEqual(dates(g), ['2026-12-28', '2027-01-11']);
  assert.equal(kept, 0);
  assert.equal(g.sessions[0].done, true); // ese día sí corrió
});

test('recupera lo hecho en un plan anterior de la misma carrera que ya no está activo', () => {
  // Ayer importó desde la mitad y el plan bueno (con 2 semanas hechas) quedó inactivo.
  const active = plan([D('2026-12-30', { done: true, doneKm: 6 }), D('2027-01-04')]);
  const before = plan([D('2026-12-07', { done: true, doneKm: 8.1 }), D('2026-12-14', { done: true }), D('2026-12-16'), D('2026-12-30', { done: true, doneKm: 99 })], { active: false });
  const { gen: g } = carry(gen(J([E('2026-12-07'), E('2026-12-16'), E('2026-12-30'), E('2027-01-04')])), [active, before]);
  assert.deepEqual(g.sessions.map((s) => [s.date.slice(5), s.done, s.doneKm]), [
    ['12-07', true, 8.1], ['12-14', true, undefined], ['12-16', false, undefined], ['12-30', true, 6], ['01-04', false, undefined],
  ]);
});

test('plan de grupo que se vuelve a subir a mitad: conserva las semanas pasadas', () => {
  const prev = { raceDate: '2027-01-31', startDate: '2026-12-07', sessions: [D('2026-12-07'), D('2026-12-30'), D('2027-01-02'), D('2027-01-04')] };
  const fresh = gen(J([E('2027-01-04'), E('2027-01-11')]));
  const { gen: g, kept } = keepGroupPast(prev, fresh, today);
  assert.deepEqual(dates(g), ['2026-12-07', '2026-12-30', '2027-01-04', '2027-01-11']); // el 2 de enero lo quitó el coach
  assert.deepEqual([kept, g.startDate], [2, '2026-12-07']);
  assert.equal(keepGroupPast({ ...prev, raceDate: '2027-06-01' }, fresh, today).kept, 0);
  assert.equal(keepGroupPast(null, fresh, today).gen, fresh);
});
