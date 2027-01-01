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
const Friendship = require('../models/Friendship');
const LeagueGroup = require('../models/LeagueGroup');
const Wallet = require('../models/Wallet');
const SummitCheer = require('../models/SummitCheer');
const leagues = require('../services/leagueService');
const wallet = require('../services/walletService');
const summit = require('../services/summitService');
const S = require('../utils/summit');

// Sin base de datos: los modelos se sustituyen para comprobar cómo el servicio
// junta actividad, equipo y escaladores.
const id = () => new mongoose.Types.ObjectId();
const chain = (value) => {
  const q = { lean: async () => value };
  for (const m of ['limit', 'sort', 'populate']) q[m] = () => q;
  return q;
};

// Miércoles 6 de enero de 2027, 15:00 de Lima. La semana empezó el lunes 4.
const NOW = new Date('2027-01-06T20:00:00Z');
const stepDate = (d) => new Date(2027, 0, d);

function setup(t, { friends = [], group = [], users, steps = [], workouts = [], live = [], sessions = [], duels = [], wallets = [], sent = [], received = [] }) {
  const calls = { created: [], ops: [] };
  const swap = (obj, name, fn) => {
    const original = obj[name];
    obj[name] = fn;
    t.after(() => { obj[name] = original; });
  };
  swap(Friendship, 'find', () => chain(friends));
  swap(leagues, 'ensureMembership', async () => ({ membership: { group: 'g1' } }));
  swap(LeagueGroup, 'findById', () => chain({ members: group }));
  swap(User, 'find', () => chain(users));
  swap(StepEntry, 'aggregate', async () => steps);
  swap(Workout, 'aggregate', async () => workouts);
  swap(GameScore, 'aggregate', async () => []);
  swap(SkillAttempt, 'aggregate', async () => []);
  swap(TrackingSession, 'aggregate', async () => live);
  swap(TrainingSession, 'aggregate', async () => sessions);
  swap(Duel, 'find', () => chain(duels));
  swap(Wallet, 'find', () => chain(wallets));
  swap(SummitCheer, 'find', (filter) => chain(filter.from ? sent : received));
  swap(SummitCheer, 'create', async (doc) => { calls.created.push(doc); });
  swap(wallet, 'applyOp', async (_user, op) => { calls.ops.push(op); return { applied: true, balance: 9000 }; });
  return calls;
}

test('la montaña reúne a los amigos, calcula alturas y avisa del equipo que falta', async (t) => {
  const me = id();
  const ana = id();
  const beto = id();
  setup(t, {
    friends: [{ a: me, b: ana }, { a: beto, b: me }],
    group: [id()], // con menos de 5 amigos se suma el grupo de liga
    users: [
      { _id: me, displayName: 'Yo', level: 3 },
      { _id: ana, displayName: 'Ana', level: 8, look: { color: 4 } },
      { _id: beto, username: 'beto' },
    ],
    steps: [
      { _id: { u: me, d: stepDate(4) }, steps: 15000 },  // lunes: día lleno
      { _id: { u: me, d: stepDate(5) }, steps: 15000 },  // martes: entra al tramo siguiente
      { _id: { u: ana, d: stepDate(4) }, steps: 15000 },
    ],
    live: [{ _id: { u: ana, d: '2027-01-05', s: 'run' }, km: 10 }],
    sessions: [{ _id: { u: ana, d: '2027-01-05', s: 'run' }, km: 10.2 }], // la misma, importada
    workouts: [{ _id: { u: ana, d: '2027-01-06' }, n: 1 }],
    wallets: [{ user: ana, ops: Object.keys(S.GEAR).map((g) => ({ t: 'purchase', r: g, at: new Date('2026-12-01T12:00:00Z') })) }],
    received: [{ from: { displayName: 'Ana' }, createdAt: NOW }],
  });

  const data = await summit.getCurrent(me, NOW);
  const mountain = S.mountainForWeek(leagues.weekInfo(NOW).start);
  assert.equal(data.mountain.key, mountain.key);
  assert.equal(data.mountain.zones[0].kind, 'base');
  assert.equal(data.week.daysLeft, 5);
  assert.equal(data.next.key, S.mountainForWeek(leagues.weekInfo(NOW).end).key);

  const byName = Object.fromEntries(data.climbers.map((c) => [c.name, c]));
  assert.deepEqual(Object.keys(byName).sort(), ['Ana', 'Yo', 'beto']);
  // Ana: lunes 0,2 + martes 0,2 + miércoles un entrenamiento (50 pts), con todo el equipo.
  assert.ok(Math.abs(byName.Ana.frac - (0.4 + (50 / 150) * 0.2)) < 1e-9);
  assert.equal(byName.Ana.suffering, false);
  assert.equal(byName.Ana.isFriend, true);
  assert.equal(byName.Ana.look.color, 4);
  assert.equal(byName.Ana.position, 1);
  // Yo, sin equipo: el martes entro a un tramo que pide una pieza y subo a la mitad.
  assert.equal(data.me.isMe, true);
  assert.ok(data.me.frac > 0.2 && data.me.frac < 0.4);
  assert.equal(data.me.suffering, true);
  assert.equal(data.me.warnings[0].kind, 'gear');
  assert.equal(data.gear.find((g) => g.neededNow).id, data.me.missingGear);
  assert.equal(data.me.canClaim, false);
  // Beto no entrenó: sigue en la base.
  assert.equal(byName.beto.frac, 0);
  assert.equal(byName.beto.altitudeM, mountain.baseM);
  // Rival sugerido: quien va justo arriba.
  assert.equal(data.rival.name, 'Ana');
  assert.ok(data.rival.gapM > 0);
  assert.deepEqual(data.cheers.map((c) => c.name), ['Ana']);
  // La forma sale de los días activos: 2 días → etapa 0.
  assert.equal(data.me.stage, 0);
});

test('el premio de la cumbre se cobra una vez y solo al llegar', async (t) => {
  const me = id();
  const allGear = Object.keys(S.GEAR).map((g) => ({ t: 'purchase', r: g, at: new Date('2026-12-01T12:00:00Z') }));
  const fullWeek = [4, 5, 6, 7, 8].map((d) => ({ _id: { u: me, d: stepDate(d) }, steps: 15000 }));
  const sunday = new Date('2027-01-10T20:00:00Z');

  const calls = setup(t, { users: [{ _id: me, displayName: 'Yo' }], steps: fullWeek, wallets: [{ user: me, ops: allGear }] });
  const data = await summit.getCurrent(me, sunday);
  assert.equal(data.me.summited, true);
  assert.equal(data.me.summitDay, '2027-01-08');
  assert.equal(data.me.canClaim, true);
  const res = await summit.claim(me, sunday);
  assert.equal(res.reward, S.SUMMIT_REWARD);
  assert.deepEqual(calls.ops, [{ key: 'summit:2027-W01', amount: S.SUMMIT_REWARD, type: 'summit_reward', ref: data.mountain.key }]);

  // Ya cobrado: no se ofrece de nuevo.
  Wallet.find = () => chain([{ user: me, ops: [...allGear, { t: 'summit_reward', k: 'summit:2027-W01' }] }]);
  assert.equal((await summit.getCurrent(me, sunday)).me.canClaim, false);
  // Sin cumbre no hay premio.
  StepEntry.aggregate = async () => [];
  await assert.rejects(() => summit.claim(me, sunday), /cumbre/);
});

test('la cumbre del domingo se puede cobrar la semana siguiente, una sola vez', async (t) => {
  const me = id();
  const allGear = Object.keys(S.GEAR).map((g) => ({ t: 'purchase', r: g, at: new Date('2026-12-01T12:00:00Z') }));
  const steps = [6, 7, 8, 9, 10].map((d) => ({ _id: { u: me, d: stepDate(d) }, steps: 15000 })); // llega el domingo 10
  const monday = new Date('2027-01-11T15:00:00Z');
  const calls = setup(t, { users: [{ _id: me, displayName: 'Yo' }], steps, wallets: [{ user: me, ops: allGear }] });

  const data = await summit.getCurrent(me, monday);
  const before = S.mountainForWeek(leagues.weekInfo(new Date('2027-01-10T15:00:00Z')).start);
  assert.equal(data.me.canClaim, false, 'la montaña nueva empieza de cero');
  assert.deepEqual(data.lastWeek, { key: '2027-W01', mountain: { key: before.key, name: before.name }, reward: S.SUMMIT_REWARD });
  await assert.rejects(() => summit.claim(me, monday), /Todavía no llegas/);
  const res = await summit.claim(me, monday, 'last');
  assert.equal(res.mountain, before.name);
  assert.deepEqual(calls.ops, [{ key: 'summit:2027-W01', amount: S.SUMMIT_REWARD, type: 'summit_reward', ref: before.key }]);

  Wallet.find = () => chain([{ user: me, ops: [...allGear, { t: 'summit_reward', k: 'summit:2027-W01' }] }]);
  assert.equal((await summit.getCurrent(me, monday)).lastWeek, null);
  await assert.rejects(() => summit.claim(me, monday, 'last'), /pendiente/);
  // Dos semanas después ya no se ofrece.
  Wallet.find = () => chain([{ user: me, ops: allGear }]);
  assert.equal((await summit.getCurrent(me, new Date('2027-01-18T15:00:00Z'))).lastWeek, null);
});

test('se avisa hasta qué día entrenar para no bajar', async (t) => {
  const me = id();
  const day = (d) => ({ _id: { u: me, d: stepDate(d) }, steps: 15000 });
  setup(t, { users: [{ _id: me, displayName: 'Yo' }], steps: [day(4), day(5)] });
  const at = (iso) => summit.getCurrent(me, new Date(iso));
  assert.equal((await at('2027-01-06T20:00:00Z')).lastWeek, null);
  // Entrenó el martes 5; descansa miércoles y jueves: el viernes 8 es el último día.
  for (const iso of ['2027-01-05T20:00:00Z', '2027-01-06T20:00:00Z', '2027-01-08T15:00:00Z']) {
    assert.equal((await at(iso)).me.trainBy, '2027-01-08', iso);
  }
  const friday = await at('2027-01-08T15:00:00Z');
  assert.match(friday.me.warnings.find((w) => w.kind === 'rest').text, /si hoy no entrenas, mañana/);
  const saturday = await at('2027-01-09T15:00:00Z');
  assert.equal(saturday.me.fatigued, true);
  assert.ok(saturday.me.frac < friday.me.frac, 'bajó de verdad al día siguiente');
  assert.equal(saturday.me.trainBy, null);
  // Si el último día cae en domingo no se avisa: el lunes cambia la montaña.
  StepEntry.aggregate = async () => [day(4), day(5), day(7)];
  assert.equal((await at('2027-01-08T15:00:00Z')).me.trainBy, null);
  // Sin altura que perder, tampoco.
  StepEntry.aggregate = async () => [];
  const idle = await at('2027-01-06T20:00:00Z');
  assert.equal(idle.me.trainBy, null);
  assert.ok(!idle.me.warnings.some((w) => w.kind === 'rest'));
});

test('animar: solo a quien sube en mi montaña, y una vez al día', async (t) => {
  const me = id();
  const ana = id();
  const calls = setup(t, { friends: [{ a: me, b: ana }], users: [] });
  await assert.rejects(() => summit.cheer(me, me, NOW), /ti mismo/);
  await assert.rejects(() => summit.cheer(me, id(), NOW), /no sube en tu montaña/);
  await assert.rejects(() => summit.cheer(me, 'x', NOW), /inválido/);
  assert.deepEqual(await summit.cheer(me, ana, NOW), { ok: true });
  assert.equal(calls.created[0].day, '2027-01-06');
  assert.equal(calls.created[0].week, '2027-W01');
  SummitCheer.create = async () => { const e = new Error('dup'); e.code = 11000; throw e; };
  await assert.rejects(() => summit.cheer(me, ana, NOW), /Ya lo animaste/);
});
