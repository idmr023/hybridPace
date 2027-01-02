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
const SummitStop = require('../models/SummitStop');
const DailyCheck = require('../models/DailyCheck');
const NutritionDay = require('../models/NutritionDay');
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

function setup(t, { friends = [], group = [], users, steps = [], workouts = [], live = [], sessions = [], duels = [], wallets = [], sent = [], received = [], checks = [], stops = [], done = 0, result = null }) {
  const calls = { created: [], ops: [], stops: [], users: [] };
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
  swap(DailyCheck, 'find', () => chain(checks));
  swap(SummitStop, 'find', () => chain(stops));
  swap(SummitStop, 'create', async (doc) => { calls.stops.push(doc); stops.push(doc); });
  swap(SummitStop, 'insertMany', async (docs) => { calls.stops.push(...docs); });
  swap(User, 'updateOne', async (_f, u) => { calls.users.push(u.$set); });
  for (const M of [NutritionDay, SkillAttempt, DailyCheck, SummitCheer, Duel]) swap(M, 'countDocuments', async () => calls.done ?? done);
  swap(leagues, 'pendingResult', async () => result);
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
  assert.match(friday.me.warnings.find((w) => w.kind === 'rest').text, /entrena hoy y tu avatar sigue subiendo/);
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

// ───── Paradas, premio por puesto y tabla única ─────

const allGear = Object.keys(S.GEAR).map((g) => ({ t: 'purchase', r: g, at: new Date('2026-12-01T12:00:00Z') }));
const full = (u, ...days) => days.map((d) => ({ _id: { u, d: stepDate(d) }, steps: 15000 }));
const WEEK = leagues.weekInfo(NOW).key;
const MOUNTAIN = S.mountainForWeek(leagues.weekInfo(NOW).start);

test('en una parada se espera sin perder nada, y al pasarla se sube de golpe', async (t) => {
  const me = id();
  const second = MOUNTAIN.stops[1].at;
  const calls = setup(t, {
    users: [{ _id: me, displayName: 'Yo', summitStopsFrom: '2026-W50' }],
    steps: full(me, 4, 5, 6), // tres días llenos: 60 % de la montaña
    wallets: [{ user: me, ops: allGear }],
  });
  const at = await summit.getCurrent(me, NOW, { stops: true });
  assert.equal(at.me.stop.index, 0);
  assert.equal(at.me.stop.title, MOUNTAIN.stops[0].title);
  assert.equal(at.me.stop.goal, S.GAMES[MOUNTAIN.stops[0].game].goal);
  assert.ok(at.me.frac < MOUNTAIN.stops[0].at && at.me.frac > MOUNTAIN.stops[0].at - 0.01);
  assert.ok(at.me.stop.waitingM > 0);
  assert.equal(at.me.trainBy, null);
  assert.deepEqual(at.mountain.stops.map((s) => s.passed), MOUNTAIN.stops.map(() => false));

  await assert.rejects(summit.passStop(me, { stop: 1, how: 'game' }, NOW), /ya la pasaste/);
  const after = await summit.passStop(me, { stop: 0, how: 'game' }, NOW);
  assert.deepEqual(calls.stops.map((s) => [s.stop, s.how, s.week, s.day]), [[0, 'game', WEEK, '2027-01-06']]);
  assert.ok(after.me.frac > at.me.frac + 0.1);
  assert.equal(after.mountain.stops[0].passed, true);
  if (second <= 0.6) assert.equal(after.me.stop.index, 1);
  else assert.ok(Math.abs(after.me.frac - 0.6) < 1e-9 && after.me.stop === null);
});

test('la tarea de la parada pide haberla hecho; el afiche lo sabe la app', async (t) => {
  const me = id();
  const calls = setup(t, {
    users: [{ _id: me, displayName: 'Yo', summitStopsFrom: '2026-W50' }],
    steps: full(me, 4, 5, 6), wallets: [{ user: me, ops: allGear }],
  });
  const { task } = (await summit.getCurrent(me, NOW, { stops: true })).me.stop;
  assert.ok(S.TASKS[task.id]);
  await assert.rejects(summit.passStop(me, { stop: 0, how: 'otra' }, NOW), /no es de esta parada/);
  if (task.id !== 'poster') {
    await assert.rejects(summit.passStop(me, { stop: 0, how: task.id }, NOW), /Todavía falta/);
    calls.done = 5;
  }
  await summit.passStop(me, { stop: 0, how: task.id }, NOW);
  assert.equal(calls.stops[0].how, task.id);
});

test('quien actualiza la app a mitad de semana no baja; quien no la tiene no se detiene', async (t) => {
  const me = id();
  const old = id();
  const calls = setup(t, {
    friends: [{ a: me, b: old }],
    users: [{ _id: me, displayName: 'Yo' }, { _id: old, displayName: 'Ana' }],
    steps: [...full(me, 4, 5, 6), ...full(old, 4, 5, 6)],
    wallets: [{ user: me, ops: allGear }, { user: old, ops: allGear }],
  });
  const before = await summit.getCurrent(me, NOW); // app anterior
  assert.equal(before.me.stop, null);
  assert.deepEqual(before.mountain.stops, []);
  const now = await summit.getCurrent(me, NOW, { stops: true });
  assert.equal(now.me.frac, before.me.frac);
  assert.deepEqual(calls.users, [{ summitStopsFrom: WEEK }]);
  assert.ok(calls.stops.length >= 1 && calls.stops.every((s) => s.how === 'before'));
  assert.ok(Math.abs(now.climbers.find((c) => c.name === 'Ana').frac - 0.6) < 1e-9);
});

test('ganar: primero quien llega antes; el mismo día, quien planta antes', async (t) => {
  const me = id(); const ana = id(); const beto = id(); const caro = id();
  const friday = new Date('2027-01-08T20:00:00Z');
  const planted = { t: 'summit_reward', k: `summit:${WEEK}`, r: MOUNTAIN.key, at: new Date('2027-01-08T15:00:00Z') };
  const calls = setup(t, {
    friends: [{ a: me, b: ana }, { a: me, b: beto }, { a: me, b: caro }],
    users: [me, ana, beto, caro].map((_id, i) => ({ _id, displayName: ['Yo', 'Ana', 'Beto', 'Caro'][i] })),
    steps: [...full(me, 4, 5, 6, 7, 8), ...full(ana, 4, 5, 6, 7, 8), ...full(beto, 4, 5, 6, 7, 8), ...full(caro, 4)],
    wallets: [{ user: me, ops: allGear }, { user: ana, ops: [...allGear, planted] }, { user: beto, ops: allGear }],
  });
  const data = await summit.getCurrent(me, friday);
  assert.equal(data.climbers[0].name, 'Ana');
  assert.equal(data.me.placeBonus, S.PLACE_BONUS[1]); // Ana ya plantó; Beto todavía no
  const res = await summit.claim(me, friday);
  assert.deepEqual([res.position, res.racers, res.bonus, res.reward], [2, 4, 1000, S.SUMMIT_REWARD + 1000]);
  assert.equal(calls.ops[0].amount, S.SUMMIT_REWARD + 1000);
});

test('subiendo en solitario también se cobra, sin premio por puesto', async (t) => {
  const me = id();
  setup(t, { users: [{ _id: me, displayName: 'Yo' }], steps: full(me, 4, 5, 6, 7, 8), wallets: [{ user: me, ops: allGear }] });
  const res = await summit.claim(me, new Date('2027-01-08T20:00:00Z'));
  assert.deepEqual([res.bonus, res.reward], [0, S.SUMMIT_REWARD]);
});

test('todo suma: cumplir el plan, jugar un duelo, y lo comprado en la tienda se ve', async (t) => {
  const me = id(); const ana = id();
  setup(t, {
    friends: [{ a: me, b: ana }],
    users: [{ _id: me, displayName: 'Yo' }, { _id: ana, displayName: 'Ana' }],
    checks: [{ user: me, date: '2027-01-05' }],
    duels: [{ winner: 'rival', challenger: { user: me }, rival: { user: ana }, updatedAt: new Date('2027-01-06T15:00:00Z') }],
    wallets: [{ user: ana, ops: [], equipped: { skin: 'skin_oro', trail: 'trail_fuego' } }, { user: me, ops: [], equipped: { skin: 'skin_classic' } }],
  });
  const data = await summit.getCurrent(me, NOW);
  assert.equal(data.me.points, S.DAY_POINTS.perCheck + S.DAY_POINTS.perDuel);
  const her = data.climbers.find((c) => c.name === 'Ana');
  assert.equal(her.points, S.DAY_POINTS.perDuel);
  assert.ok(her.frac > data.me.frac); // el duelo ganado empuja más
  assert.deepEqual([her.look.outfit, her.trail], ['skin_oro', 'trail_fuego']);
  assert.equal(data.me.look.outfit, undefined);
});

test('con muchos amigos, la app nueva también ve a la gente de su nivel', async (t) => {
  const me = id(); const friends = Array.from({ length: 6 }, id); const other = id();
  setup(t, {
    friends: friends.map((f) => ({ a: me, b: f })), group: [me, other, friends[0]],
    users: [me, ...friends, other].map((_id, i) => ({ _id, displayName: `P${i}`, summitStopsFrom: '2026-W50' })),
    result: { finalRank: 2, pointsDelta: 250 },
  });
  const data = await summit.getCurrent(me, NOW, { stops: true });
  const by = Object.fromEntries(data.climbers.map((c) => [c.id, c]));
  assert.equal(by[String(other)].isRival, true);
  assert.equal(by[String(friends[0])].isRival && by[String(friends[0])].isFriend, true);
  assert.equal(by[String(friends[1])].isRival, false);
  assert.equal(data.me.isRival, false);
  assert.equal(data.group.size, 3);
  assert.equal(data.result.pointsDelta, 250);
});

test('la tabla con gente de tu nivel usa la altura de la montaña', async (t) => {
  const a = id(); const b = id(); const c = id();
  // Mucho en un solo día sube menos que tres días parejos.
  setup(t, { users: [{ _id: a }, { _id: b }, { _id: c }], steps: [{ _id: { u: a, d: stepDate(4) }, steps: 30000 }, ...full(b, 4, 5, 6)] });
  const week = leagues.weekInfo(NOW);
  const states = await summit.raceStates([a, b, c], week, NOW);
  const order = S.rankClimbers([a, b, c].map((i) => ({ id: String(i), ...states.get(String(i)) }))).map((r) => r.id);
  assert.equal(order[0], String(b));
  assert.equal(order[1], String(a));
  assert.equal(states.get(String(c)).points, 0);
  // Con la semana cerrada se calcula hasta el domingo inclusive.
  const closed = await summit.raceStates([b], week, new Date('2027-01-20T12:00:00Z'));
  assert.equal(closed.get(String(b)).idleDays, 4);
});
