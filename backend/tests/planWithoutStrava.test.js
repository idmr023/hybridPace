const test = require('node:test');
const assert = require('node:assert');
const { planWithoutStrava, athleteWindow } = require('../utils/coachTools');

// El coach no ve datos de Strava (términos de la API de Strava).
const plan = {
  stravaSyncedAt: new Date(),
  sessions: [
    { _id: 's1', date: '2026-12-01', type: 'easy', distanceKm: 8, done: true, doneKm: 8.2 }, // solo Strava
    { _id: 's2', date: '2026-12-02', type: 'easy', distanceKm: 8, done: true, doneKm: 8.1, sessionCode: 'ABC123' }, // app
    { _id: 's3', date: '2026-12-03', type: 'easy', distanceKm: 10, done: true }, // marcada a mano
    { _id: 's4', date: '2026-12-04', type: 'long', distanceKm: 10, done: true, doneKm: 10.5 }, // Strava + .gpx el mismo día
  ],
  log: [
    { _id: 'l1', date: '2026-12-01', km: 8.2, source: 'strava', externalId: 'strava:1', planSessionId: 's1' },
    { _id: 'l2', date: '2026-12-02', km: 8.1, source: 'app', externalId: 'app:ABC123', planSessionId: 's2' },
    { _id: 'l3', date: '2026-12-04', km: 10.5, source: 'strava', externalId: 'strava:2', planSessionId: 's4' },
    { _id: 'l4', date: '2026-12-04', km: 9.0, source: 'gpx', externalId: 'gpx:x' },
    { _id: 'l5', date: '2026-12-05', km: 5, source: 'strava', externalId: 'strava:3' }, // día libre
  ],
};

test('planWithoutStrava quita la bitácora de Strava y desmarca lo que solo cumplió Strava', () => {
  const p = planWithoutStrava(plan);
  assert.ok(p.log.every((e) => e.source !== 'strava'));
  assert.equal(p.stravaSyncedAt, undefined);
  const by = Object.fromEntries(p.sessions.map((s) => [s._id, s]));
  assert.equal(by.s1.done, false);
  assert.equal(by.s1.doneKm, undefined);
  assert.equal(by.s2.done, true);
  assert.equal(by.s3.done, true);
  assert.equal(by.s4.done, true);
  assert.equal(by.s4.doneKm, 9.0);
  // No modifica el plan original.
  assert.equal(plan.sessions[0].done, true);
  assert.equal(plan.log.length, 5);
});

test('athleteWindow del coach no muestra nada de Strava', () => {
  const w = athleteWindow(planWithoutStrava(plan), [], null, { from: '2026-12-01', to: '2026-12-07', today: '2026-12-07' });
  assert.ok(w.sessions.every((s) => s.source !== 'strava'));
  assert.ok(w.extra.every((e) => e.source !== 'strava'));
  assert.equal(w.sessions.find((s) => s._id === 's1').status, 'missed');
});

test('planWithoutStrava acepta null', () => {
  assert.equal(planWithoutStrava(null), null);
});

test('"¿qué me toca hoy?" para la IA no cuenta lo hecho con Strava', async () => {
  const { resolveIntent } = require('../services/knowledgeBase');
  const { localDateStr } = require('../services/planGenerator');
  const today = localDateStr(new Date(), -300);
  const todayPlan = {
    user: 'u1', tzOffsetMin: -300, goalLabel: '10K', startDate: '2026-01-01', raceDate: '2099-12-31',
    sessions: [{ _id: 't1', date: today, type: 'easy', distanceKm: 6, title: 'Rodaje suave', description: '', done: true, doneKm: 6 }],
    log: [{ _id: 'lt', date: today, km: 6, source: 'strava', externalId: 'strava:9', planSessionId: 't1' }],
  };
  const models = { TrainingPlan: { findOne: () => ({ lean: async () => todayPlan }) } };
  const intent = { name: 'planToday', params: {} };
  const withStrava = await resolveIntent(intent, { _id: 'u1' }, models);
  const forAi = await resolveIntent(intent, { _id: 'u1' }, models, { noStrava: true });
  assert.match(withStrava, /Ya la hiciste/);
  assert.doesNotMatch(forAi, /Ya la hiciste/);
});
