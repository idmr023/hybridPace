const test = require('node:test');
const assert = require('node:assert/strict');
const mongoose = require('mongoose');
const User = require('../models/User');
const StepEntry = require('../models/StepEntry');
const Workout = require('../models/Workout');
const GameScore = require('../models/GameScore');
const SkillAttempt = require('../models/SkillAttempt');
const TrackingSession = require('../models/TrackingSession');
const TrainingSession = require('../models/TrainingSession');
const Duel = require('../models/Duel');
const DailyCheck = require('../models/DailyCheck');
const Wallet = require('../models/Wallet');
const Friendship = require('../models/Friendship');
const S = require('../utils/summit');
const leagues = require('../services/leagueService');
const summit = require('../services/summitService');

// Las consultas de La Expedición contra MongoDB de verdad (crea una base temporal y
// la borra). Se salta sin TEST_MONGODB_URI. No usar la de producción:
//   TEST_MONGODB_URI=mongodb://127.0.0.1:27017 node --test tests/summitActivity.db.test.js
test('La Expedición junta la actividad real por persona y día de Lima', { skip: !process.env.TEST_MONGODB_URI }, async (t) => {
  await mongoose.connect(process.env.TEST_MONGODB_URI, { dbName: `cumbre_${Date.now()}` });
  t.after(async () => {
    await mongoose.connection.dropDatabase();
    await mongoose.disconnect();
  });
  const NOW = new Date('2027-01-06T20:00:00Z'); // miércoles 15:00 de Lima
  const raw = (Model, doc) => Model.collection.insertOne(doc);
  const ana = await User.create({ username: 'ana', password: 'secreta1', displayName: 'Ana' });
  const beto = await User.create({ username: 'beto', password: 'secreta1', displayName: 'Beto' });
  await Friendship.create({ a: ana._id, b: beto._id, requester: ana._id, status: 'accepted' });
  const steps = (user, d, n) => raw(StepEntry, { user: user._id, challenge: new mongoose.Types.ObjectId(), date: new Date(2027, 0, d), steps: n });

  await steps(ana, 4, 9000);
  await steps(ana, 4, 15000); // el mismo día en dos retos: cuenta el mayor
  // 23:30 del martes en Lima ya es miércoles en UTC: cuenta para el martes.
  const tueNight = new Date('2027-01-06T04:30:00Z');
  await raw(TrackingSession, { runner: ana._id, roomCode: 'AAA111', status: 'completed', sport: 'run', endedAt: tueNight, totalDistance: 5, deletedAt: null });
  await raw(TrackingSession, { runner: ana._id, roomCode: 'AAA112', status: 'completed', sport: 'run', endedAt: tueNight, totalDistance: 30, deletedAt: NOW });
  await raw(TrainingSession, { user: ana._id, source: 'strava', sport: 'run', startDate: tueNight, distance: 5200 }); // la misma, importada
  await raw(TrainingSession, { user: ana._id, source: 'gpx', sport: 'ride', startDate: tueNight, distance: 20000 });
  await raw(Workout, { user: ana._id, date: new Date('2027-01-06T15:00:00Z') });
  await raw(GameScore, { user: ana._id, createdAt: new Date('2027-01-06T16:00:00Z') });
  await raw(SkillAttempt, { user: ana._id, createdAt: new Date('2027-01-06T16:30:00Z') });
  await raw(Duel, { status: 'done', winner: 'rival', challenger: { user: ana._id }, rival: { user: beto._id }, updatedAt: new Date('2027-01-05T18:00:00Z') });

  await raw(DailyCheck, { user: ana._id, date: '2027-01-05', status: 'done' });
  await raw(DailyCheck, { user: beto._id, date: '2027-01-05', status: 'skipped' });

  const days = await summit.activityByDay([ana._id, beto._id], '2026-12-20', NOW);
  const a = days.get(String(ana._id));
  assert.equal(a.get('2027-01-04').steps, 15000);
  assert.deepEqual(a.get('2027-01-05').km, { run: 5.2, ride: 20 });
  assert.deepEqual([a.get('2027-01-05').duelWins, a.get('2027-01-05').duels, a.get('2027-01-05').checks], [0, 1, 1]);
  assert.equal(days.get(String(beto._id)).get('2027-01-05').checks, 0);
  assert.deepEqual([a.get('2027-01-06').workouts, a.get('2027-01-06').games, a.get('2027-01-06').tests], [1, 1, 1]);
  assert.equal(days.get(String(beto._id)).get('2027-01-05').duelWins, 1);

  const data = await summit.getCurrent(ana._id, NOW);
  assert.equal(data.climbers[0].name, 'Ana');
  assert.ok(Math.abs(data.climbers.find((c) => c.name === 'Beto').frac - (S.DUEL_BONUS + (S.DAY_POINTS.perDuel / S.FULL_DAY_POINTS) * S.DAY_CAP)) < 1e-9); // jugarlo suma y ganarlo empuja
  assert.ok(data.me.frac > 0.2);

  // Cumbre del domingo 3, cobrada en la semana del 4: se paga una sola vez.
  const gear = Object.keys(S.GEAR).map((g) => ({ k: `buy:${g}`, t: 'purchase', r: g, a: 0, at: new Date('2026-12-01T12:00:00Z') }));
  await Wallet.updateOne({ user: ana._id }, { $push: { ops: { $each: gear } } }, { upsert: true });
  for (const d of [30, 31, 32, 33, 34]) await raw(StepEntry, { user: ana._id, challenge: new mongoose.Types.ObjectId(), date: new Date(2026, 11, d), steps: 15000 });
  const pending = (await summit.getCurrent(ana._id, NOW)).lastWeek;
  assert.equal(pending.mountain.key, S.mountainForWeek(leagues.weekInfo(new Date('2027-01-01T12:00:00Z')).start).key);
  const tries = await Promise.allSettled([1, 2, 3].map(() => summit.claim(ana._id, NOW, 'last')));
  assert.equal(tries.filter((r) => r.status === 'fulfilled').length, 1);
  assert.equal((await summit.getCurrent(ana._id, NOW)).lastWeek, null);
});
