const test = require('node:test');
const assert = require('node:assert/strict');
const mongoose = require('mongoose');
const User = require('../models/User');
const Challenge = require('../models/Challenge');
const StepEntry = require('../models/StepEntry');
const DailyStepCredit = require('../models/DailyStepCredit');
const TrackingSession = require('../models/TrackingSession');
const TrainingSession = require('../models/TrainingSession');
const Workout = require('../models/Workout');
const { syncEarned, getWalletSummary } = require('../services/walletService');

// Contra una base de verdad (crea una temporal y la borra). Se salta si no hay
// TEST_MONGODB_URI. No usar la de producción:
//   TEST_MONGODB_URI=mongodb://127.0.0.1:27017 node --test tests/walletActivity.db.test.js
test('el monedero paga las actividades además de los pasos', { skip: !process.env.TEST_MONGODB_URI }, async (t) => {
  process.env.ACTIVITY_CREDIT_FROM = '2020-01-01';
  await mongoose.connect(process.env.TEST_MONGODB_URI, { dbName: `monedero_${Date.now()}` });
  t.after(async () => {
    await mongoose.connection.dropDatabase();
    await mongoose.disconnect();
  });

  const ana = await User.create({ username: 'ana', password: 'secreta1', displayName: 'Ana' });
  const raw = (Model, doc) => Model.collection.insertOne(doc);
  // Mediodía de Lima de hace `n` días, y la medianoche del servidor de ese
  // mismo día calendario (así guarda la fecha routes/steps.js).
  const limaNoon = (n) => {
    const lima = new Date(Date.now() - 5 * 3600000 - n * 86400000);
    return new Date(Date.UTC(lima.getUTCFullYear(), lima.getUTCMonth(), lima.getUTCDate(), 17));
  };
  const stepDay = (n) => {
    const lima = new Date(limaNoon(n).getTime() - 5 * 3600000);
    return new Date(lima.getUTCFullYear(), lima.getUTCMonth(), lima.getUTCDate());
  };
  const steps = (n, count) => raw(StepEntry, { user: ana._id, challenge: new mongoose.Types.ObjectId(), date: stepDay(n), steps: count });
  const run = (n, km, extra = {}) => raw(TrackingSession, {
    runner: ana._id, roomCode: `R${n}${Math.round(km * 10)}`, status: 'completed', sport: 'run',
    startedAt: limaNoon(n), totalDistance: km, deletedAt: null, ...extra,
  });
  const session = (n, sport, km, source = 'gpx') => raw(TrainingSession, {
    user: ana._id, source, sport, startDate: limaNoon(n), distance: km * 1000,
  });

  // Día 1: solo pasos.
  await steps(1, 9000);
  assert.equal(await syncEarned(ana._id), 9000);

  // Día 2: 15.000 pasos y una carrera en vivo de 10 km → 2.000 + 15.000.
  await steps(2, 15000);
  await run(2, 10);
  assert.equal(await syncEarned(ana._id), 9000 + 17000);
  const day2 = await DailyStepCredit.findOne({ user: ana._id, day: stepDay(2) }).lean();
  assert.equal(day2.steps, 15000, 'los pasos del día siguen siendo los pasos');
  assert.equal(day2.credit, 17000);

  // La misma carrera importada también por Strava no paga otra vez.
  await session(2, 'run', 10, 'strava');
  assert.equal(await syncEarned(ana._id), 26000);

  // Día 3, sin pasos: natación medida + gimnasio.
  await session(3, 'swim', 1.5);
  await raw(Workout, { user: ana._id, date: limaNoon(3), exercises: [] });
  assert.equal(await syncEarned(ana._id), 26000 + 6000 + 500);

  // Día 4: una sesión a mano enorme solo paga el tope.
  await session(4, 'swim', 20, 'manual');
  assert.equal(await syncEarned(ana._id), 32500 + 5000);

  // Borrar la carrera no quita lo ya pagado.
  await TrackingSession.updateMany({ runner: ana._id }, { $set: { deletedAt: new Date() } });
  await TrainingSession.deleteMany({ user: ana._id, source: 'strava' });
  assert.equal(await syncEarned(ana._id), 37500);

  // Una carrera en la papelera o sin terminar no paga.
  await run(5, 8, { deletedAt: new Date() });
  await run(6, 8, { status: 'active' });
  // Ni una actividad de antes de la ventana (historial importado).
  await session(45, 'run', 30, 'strava');
  assert.equal(await syncEarned(ana._id), 37500);

  // Repetir no cambia nada, y el resumen trae las reglas.
  assert.equal(await syncEarned(ana._id), 37500);
  const summary = await getWalletSummary(ana._id);
  assert.equal(summary.earned, 37500);
  assert.equal(summary.balance, 37500);
  assert.ok(summary.earnRules.some((r) => r.key === 'run'));
  assert.ok(Challenge); // modelo usado por la liquidación de apuestas del resumen
});

test('antes del estreno las actividades no pagan', { skip: !process.env.TEST_MONGODB_URI }, async (t) => {
  process.env.ACTIVITY_CREDIT_FROM = '2999-01-01';
  await mongoose.connect(process.env.TEST_MONGODB_URI, { dbName: `monedero_estreno_${Date.now()}` });
  t.after(async () => {
    delete process.env.ACTIVITY_CREDIT_FROM;
    await mongoose.connection.dropDatabase();
    await mongoose.disconnect();
  });
  const beto = await User.create({ username: 'beto', password: 'secreta1', displayName: 'Beto' });
  await TrainingSession.collection.insertOne({ user: beto._id, source: 'gpx', sport: 'run', startDate: new Date(), distance: 10000 });
  assert.equal(await syncEarned(beto._id), 0);
});
