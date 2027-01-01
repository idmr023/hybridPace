const test = require('node:test');
const assert = require('node:assert/strict');
const { todayCard, sessionToMark, plannedMinutes, usualPace } = require('../services/todayCard');

// 2027-03-09 es martes.
const TODAY = '2027-03-09';
const base = () => ({
  raceDate: '2027-04-11',
  sessions: [
    { _id: 's1', date: '2027-03-09', type: 'easy', title: 'Rodaje suave', distanceKm: 8 },
    { _id: 's2', date: '2027-03-11', type: 'intervals', title: 'Series 6x800', distanceKm: 9, kmEstimated: true },
  ],
});
const profile = { paces: { easy: ['7:00', '7:30'], tempo: ['6:00', '6:10'] } };
const input = (over = {}) => ({ today: TODAY, plan: base(), profile: null, routines: [], todayRuns: [], ...over });

test('sabe cuánto dura: con tus ritmos, o con tus últimas carreras', () => {
  assert.equal(todayCard(input({ profile })).minutes, 60); // 8 km a 7:15
  assert.equal(todayCard(input()).minutes, null); // sin ritmos ni carreras no se inventa
  const plan = { ...base(), log: [
    { date: '2027-03-01', km: 5, durationSec: 5 * 360 }, { date: '2027-03-03', km: 8, durationSec: 8 * 390 },
    { date: '2027-03-05', km: 6, durationSec: 6 * 380 }, { date: '2027-03-06', km: 0.3, durationSec: 20 }, { date: '2027-03-07', km: 10 },
  ] };
  assert.ok(Math.abs(usualPace(plan) - 380 / 60) < 1e-9);
  assert.equal(todayCard(input({ plan })).minutes, 50);
  assert.equal(plannedMinutes({ kind: 'run', type: 'intervals', km: 9, kmEstimated: true }, { plan, profile }), null); // km aproximados
  assert.equal(plannedMinutes({ kind: 'gym', km: 0 }, { plan, profile }), null);
});

test('pasar a mañana: solo plan propio y con mañana libre', () => {
  assert.equal(todayCard(input()).moveTo, '2027-03-10');
  assert.equal(todayCard(input()).sessionId, 's1');
  const off = (change) => { const plan = base(); change(plan); return todayCard(input({ plan })).moveTo; };
  assert.equal(off((p) => { p.group = 'g1'; }), null); // lo lleva su coach
  assert.equal(off((p) => { p.sessions[0].done = true; }), null);
  assert.equal(off((p) => { p.sessions[1].date = '2027-03-10'; }), null); // mañana ya tiene sesión
  assert.equal(off((p) => { p.gymDays = [{ date: '2027-03-10', routine: 'Pierna' }]; }), null); // mañana toca gimnasio
  assert.equal(off((p) => { p.raceDate = '2027-03-10'; }), null); // mañana es la carrera
  assert.equal(off((p) => { p.sessions[0].type = 'race'; }), null);
  assert.equal(off((p) => { p.sessions.shift(); }), null); // hoy no hay nada que mover
});

test('dice qué viene después y salta los descansos', () => {
  const c = todayCard(input({ todayGym: true, todayCheck: { status: 'done' } }));
  assert.deepEqual([c.next.date, c.next.title, c.gymDone, c.status], ['2027-03-11', 'Series 6x800', true, 'done']);
  assert.equal(todayCard(input({ today: '2027-03-20' })).next, null); // nada en 7 días
  assert.equal(todayCard({ today: TODAY, plan: null, profile: null }).next, null);
  assert.equal(todayCard(input({ plan: null, routines: ['Pierna (miércoles)'] })).next.title, 'Gym: Pierna (miércoles)');
});

test('«ya lo hice» marca la sesión solo si no hay carrera grabada', () => {
  assert.equal(sessionToMark(input(), { status: 'done' })._id, 's1');
  assert.equal(sessionToMark(input({ todayRuns: [{ km: 2 }] }), { status: 'done' }), null);
  assert.equal(sessionToMark(input(), { status: 'skipped' }), null);
  assert.equal(sessionToMark(input({ today: '2027-03-10' }), { status: 'done' }), null);
  assert.equal(sessionToMark(input({ plan: null }), { status: 'done' }), null);
});
