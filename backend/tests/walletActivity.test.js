const test = require('node:test');
const assert = require('node:assert/strict');
const mongoose = require('mongoose');
const Wallet = require('../models/Wallet');
const StepEntry = require('../models/StepEntry');
const DailyStepCredit = require('../models/DailyStepCredit');
const TrackingSession = require('../models/TrackingSession');
const TrainingSession = require('../models/TrainingSession');
const Workout = require('../models/Workout');
const { syncEarned } = require('../services/walletService');

// Sin base de datos: los modelos se sustituyen para comprobar cómo syncEarned
// junta pasos y actividades por día. La versión contra Mongo real está en
// walletActivity.db.test.js.
function stubModels(t, { steps = [], live = [], sessions = [], workouts = [], credited = [] }) {
  const calls = { bulk: null, earned: null, pipelines: {} };
  const swap = (Model, name, fn) => {
    const original = Model[name];
    Model[name] = fn;
    t.after(() => { Model[name] = original; });
  };
  swap(StepEntry, 'aggregate', async () => steps);
  swap(TrackingSession, 'aggregate', async (p) => { calls.pipelines.live = p; return live; });
  swap(TrainingSession, 'aggregate', async (p) => { calls.pipelines.sessions = p; return sessions; });
  swap(Workout, 'aggregate', async (p) => { calls.pipelines.workouts = p; return workouts; });
  swap(DailyStepCredit, 'find', () => ({ lean: async () => credited }));
  swap(DailyStepCredit, 'bulkWrite', async (ops) => { calls.bulk = ops; });
  swap(DailyStepCredit, 'aggregate', async () => {
    const total = (calls.bulk || []).reduce((sum, op) => {
      const m = op.updateOne.update.$max;
      return sum + Math.max(m.steps, m.credit || 0);
    }, 0);
    return [{ total }];
  });
  swap(Wallet, 'updateOne', async (_filter, update) => { if (update.$max) calls.earned = update.$max.earned; });
  return calls;
}

const uid = new mongoose.Types.ObjectId();
const day = (y, m, d) => new Date(y, m - 1, d); // medianoche del servidor, como StepEntry.date

test('syncEarned junta pasos y actividad del mismo día y paga el día entero', async (t) => {
  const calls = stubModels(t, {
    steps: [{ _id: day(2027, 1, 5), steps: 15000 }, { _id: day(2027, 1, 6), steps: 9000 }],
    live: [{ _id: { day: '2027-01-05', sport: 'run' }, km: 10 }],
    sessions: [
      { _id: { day: '2027-01-05', sport: 'run', manual: false }, km: 10.1 }, // la misma, por Strava
      { _id: { day: '2027-01-07', sport: 'swim', manual: false }, km: 1.5 },
      { _id: { day: '2027-01-08', sport: 'swim', manual: true }, km: 20 },
    ],
    workouts: [{ _id: '2027-01-07', n: 1 }],
  });
  const earned = await syncEarned(uid);

  const byDay = new Map(calls.bulk.map((op) => [op.updateOne.filter.day.getTime(), op.updateOne]));
  assert.equal(byDay.size, 4);
  for (const op of byDay.values()) {
    assert.equal(String(op.filter.user), String(uid));
    assert.equal(op.upsert, true);
  }
  // 15.000 pasos y 10,1 km: 15.000 − 13.130 pasos + 15.150 de la carrera.
  assert.deepEqual(byDay.get(day(2027, 1, 5).getTime()).update, { $max: { steps: 15000, credit: 1870 + 15150 } });
  // Día solo de pasos: no se le pone `credit`.
  assert.deepEqual(byDay.get(day(2027, 1, 6).getTime()).update, { $max: { steps: 9000 } });
  // Día sin pasos: natación + gimnasio.
  assert.deepEqual(byDay.get(day(2027, 1, 7).getTime()).update, { $max: { steps: 0, credit: 6500 } });
  // A mano: el tope.
  assert.deepEqual(byDay.get(day(2027, 1, 8).getTime()).update, { $max: { steps: 0, credit: 5000 } });

  assert.equal(earned, 17020 + 9000 + 6500 + 5000);
  assert.equal(calls.earned, earned);
});

test('syncEarned respeta los pasos ya acreditados aunque el reto se haya borrado', async (t) => {
  const calls = stubModels(t, {
    live: [{ _id: { day: '2027-01-05', sport: 'ride' }, km: 20 }],
    credited: [{ day: day(2027, 1, 5), steps: 12000 }],
  });
  await syncEarned(uid);
  assert.deepEqual(calls.bulk[0].updateOne.update, { $max: { steps: 12000, credit: 18000 } });
});

test('syncEarned sin nada que acreditar no escribe días', async (t) => {
  const calls = stubModels(t, {});
  assert.equal(await syncEarned(uid), 0);
  assert.equal(calls.bulk, null);
});

test('las actividades se piden solo de la ventana reciente y sin la papelera', async (t) => {
  const calls = stubModels(t, {});
  const before = Date.now();
  await syncEarned(uid);
  const liveMatch = calls.pipelines.live[0].$match;
  assert.equal(liveMatch.status, 'completed');
  assert.equal(liveMatch.deletedAt, null);
  for (const from of [liveMatch.startedAt.$gte, calls.pipelines.sessions[0].$match.startDate.$gte, calls.pipelines.workouts[0].$match.date.$gte]) {
    assert.ok(from instanceof Date);
    assert.ok(before - from.getTime() <= 30 * 86400000 + 1000, 'como mucho 30 días atrás');
    assert.ok(from >= new Date('2026-12-30T00:00:00-05:00'), 'nunca antes del estreno');
  }
});
