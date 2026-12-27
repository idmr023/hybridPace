// Duelos de repeticiones: validación de la serie, puntos y vencimientos.
const test = require('node:test');
const assert = require('node:assert/strict');
const D = require('../utils/duels');

const times = (n, gap = 1000) => Array.from({ length: n }, (_, i) => 500 + i * gap);

test('solo vale una serie contada con la cámara y creíble', () => {
  assert.deepEqual(D.validateSet('pushups', { verified: true, reps: 3, repTimes: times(3) }), { reps: 3 });
  assert.match(D.validateSet('pushups', { verified: false, reps: 3, repTimes: times(3) }).error, /cámara/);
  assert.match(D.validateSet('pushups', { verified: true, reps: 5, repTimes: times(3) }).error, /no coincide/);
  assert.match(D.validateSet('pushups', { verified: true, reps: 81, repTimes: times(81, 600) }).error, /creíble/);
  assert.match(D.validateSet('pushups', { verified: true, reps: 3, repTimes: [500, 600, 700] }).error, /seguidas/);
  assert.match(D.validateSet('squats', { verified: true, reps: 2, repTimes: [500, 70000] }).error, /fuera/);
  assert.match(D.validateSet('yoga', { verified: true, reps: 0, repTimes: [] }).error, /Ejercicio/);
  assert.deepEqual(D.validateSet('jumping_jacks', { verified: true, reps: 0, repTimes: [] }), { reps: 0 });
});

test('el ganador suma lo de su nivel y el perdedor resta lo del suyo', () => {
  assert.equal(D.outcome(20, 18), 'challenger');
  assert.equal(D.outcome(20, 21), 'rival');
  assert.equal(D.outcome(15, 15), 'draw');
  assert.equal(D.outcome(5, null), 'challenger');
  assert.equal(D.stake(0), 50);
  assert.equal(D.stake(19), 1000);
  assert.deepEqual(D.pointsFor('rival', 0, 19), { challenger: -50, rival: 1000 });
  assert.deepEqual(D.pointsFor('draw', 3, 4), { challenger: 0, rival: 0 });
});

test('vencimientos: reto sin aceptar, rival que no juega y vivo abandonado', () => {
  const t0 = new Date('2026-12-01T10:00:00Z');
  const at = (ms) => new Date(t0.getTime() + ms);
  const open = { status: 'open', expiresAt: at(D.ASYNC_OPEN_MS), challenger: { reps: 10 } };
  assert.equal(D.lapse(open, at(1000)), null);
  assert.deepEqual(D.lapse(open, at(D.ASYNC_OPEN_MS + 1)), { status: 'expired' });
  const accepted = { status: 'accepted', playBy: at(D.ASYNC_PLAY_MS), challenger: { reps: 10 }, rival: {} };
  assert.deepEqual(D.lapse(accepted, at(D.ASYNC_PLAY_MS + 1)), { status: 'done', winner: 'challenger', settle: true });
  const waiting = { status: 'waiting', createdAt: t0, challenger: {} };
  assert.deepEqual(D.lapse(waiting, at(D.LIVE_WAIT_MS + 1)), { status: 'expired' });
  const ready = { status: 'ready', startAt: t0, challenger: { reps: null }, rival: { reps: 12 } };
  assert.equal(D.lapse(ready, at(D.SET_MS)), null);
  assert.deepEqual(D.lapse(ready, at(D.SET_MS + D.LIVE_GRACE_MS + 1)), { status: 'done', winner: 'rival', settle: true });
  assert.deepEqual(D.lapse({ ...ready, rival: { reps: null } }, at(D.SET_MS + D.LIVE_GRACE_MS + 1)), { status: 'expired' });
});
