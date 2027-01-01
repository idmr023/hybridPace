const test = require('node:test');
const assert = require('node:assert/strict');
const mongoose = require('mongoose');
const User = require('../models/User');
const StepEntry = require('../models/StepEntry');
const SummitStop = require('../models/SummitStop');
const LeagueMembership = require('../models/LeagueMembership');
const NutritionDay = require('../models/NutritionDay');
const Wallet = require('../models/Wallet');
const S = require('../utils/summit');
const leagues = require('../services/leagueService');
const summit = require('../services/summitService');

// Una carrera completa contra MongoDB de verdad: paradas, cumbre, premio y cierre
// de semana. Se salta sin TEST_MONGODB_URI (ver summitActivity.db.test.js).
test('una semana de carrera: paradas, bandera, premio y resultado', { skip: !process.env.TEST_MONGODB_URI }, async (t) => {
  await mongoose.connect(process.env.TEST_MONGODB_URI, { dbName: `carrera_${Date.now()}` });
  t.after(async () => {
    await mongoose.connection.dropDatabase();
    await mongoose.disconnect();
  });
  await SummitStop.init();
  const at = (d, h = 20) => new Date(Date.UTC(2027, 0, d, h));
  const people = [];
  for (const name of ['ana', 'beto', 'caro', 'dani']) people.push(await User.create({ username: name, password: 'secreta1', displayName: name }));
  const [ana, beto, caro, dani] = people;
  const gear = Object.keys(S.GEAR).map((g) => ({ k: `p:${g}`, a: -1, t: 'purchase', r: g, at: at(1) }));
  for (const u of people) await Wallet.create({ user: u._id, earned: 100000, ops: gear });
  const steps = (u, d, n = 15000) => StepEntry.collection.insertOne({ user: u._id, challenge: new mongoose.Types.ObjectId(), date: new Date(2027, 0, d), steps: n });
  for (const d of [4, 5, 6, 7, 8]) await steps(ana, d);
  await steps(beto, 4, 30000); // mucho, pero en un solo día
  for (const d of [4, 5]) await steps(caro, d, 12000);

  // Todos entran a la semana con la app nueva, antes de la primera parada.
  for (const u of people) await summit.getCurrent(u._id, at(4, 6), { stops: true });
  assert.equal(await SummitStop.countDocuments({}), 0);

  const friday = at(8);
  const mountain = S.mountainForWeek(leagues.weekInfo(friday).start);
  let data = await summit.getCurrent(ana._id, friday, { stops: true });
  assert.equal(data.climbers.length, 4); // sin amigos: la gente de su nivel
  assert.equal(data.me.stop.index, 0);
  await assert.rejects(summit.claim(ana._id, friday), /Todavía no llegas/);

  // Dos toques a la vez: la parada se pasa una sola vez.
  await Promise.allSettled([1, 2].map(() => summit.passStop(ana._id, { stop: 0, how: 'game' }, friday)));
  assert.equal(await SummitStop.countDocuments({ user: ana._id }), 1);
  for (let i = 1; i < mountain.stops.length; i++) data = await summit.passStop(ana._id, { stop: i, how: 'game' }, friday);
  assert.equal(data.me.summited, true);
  assert.equal(data.me.placeBonus, 2000);
  assert.equal((await summit.claim(ana._id, friday)).bonus, 2000);
  await assert.rejects(summit.claim(ana._id, friday), /Ya cobraste/);

  // Las tareas se cuentan de verdad.
  await NutritionDay.create({ user: beto._id, date: '2027-01-04', waterMl: 250 });
  await NutritionDay.create({ user: beto._id, date: '2027-01-05', waterMl: 0 });
  for (const id of Object.keys(S.TASKS)) assert.equal(typeof (await summit.taskProgress(beto._id, id, leagues.weekInfo(friday))), 'number');
  assert.equal(await summit.taskProgress(beto._id, 'food', leagues.weekInfo(friday)), 1);

  // La tabla de la gente de tu nivel es la misma montaña: Caro entrenó menos
  // puntos que Beto pero más días.
  const table = await leagues.getCurrent(caro._id, friday);
  const mine = await summit.getCurrent(caro._id, friday, { stops: true });
  assert.deepEqual(table.standings.map((s) => s.displayName), mine.climbers.map((c) => c.name));
  assert.equal(table.standings[0].displayName, 'ana');

  // El lunes se cierra: Ana suma puntos de nivel y lo ve una vez.
  const monday = at(12);
  const next = await summit.getCurrent(ana._id, monday, { stops: true });
  assert.equal(next.result.finalRank, 1);
  assert.equal(next.result.result, 'promoted');
  assert.ok(next.result.pointsDelta > 0);
  assert.equal(await leagues.ackResult(ana._id, null, monday), 1);
  assert.equal((await summit.getCurrent(ana._id, monday, { stops: true })).result, null);
  assert.equal((await LeagueMembership.findOne({ user: dani._id, week: '2027-W01' })).result, 'demoted');
});
