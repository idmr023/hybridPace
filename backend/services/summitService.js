// La Expedición: junta la actividad, el equipo y los escaladores de la montaña de la
// semana. Las reglas están en utils/summit.js; ver docs/EXPEDICION.md.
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
const NutritionDay = require('../models/NutritionDay');
const Friendship = require('../models/Friendship');
const LeagueGroup = require('../models/LeagueGroup');
const Wallet = require('../models/Wallet');
const SummitCheer = require('../models/SummitCheer');
const SummitStop = require('../models/SummitStop');
const leagues = require('./leagueService');
const wallet = require('./walletService');
const S = require('../utils/summit');
const { lookOf } = require('../utils/climberLook');

const DAY_MS = 86400000;
const TZ_OFFSET_MS = -5 * 3600000; // Lima = UTC-5 todo el año
const TZ_MONGO = '-05:00';
const FORM_DAYS = 28;      // ventana de la forma del avatar
const MAX_FRIENDS = 40;
const MIN_COMPANY = 5;     // con menos amigos, la montaña se llena con el grupo de liga
const MAX_CLIMBERS = 20;

class SummitError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const oid = (id) => new mongoose.Types.ObjectId(String(id));
const pad2 = (n) => String(n).padStart(2, '0');
/** Día de Lima (YYYY-MM-DD) de un instante. */
const limaKey = (date) => new Date(date.getTime() + TZ_OFFSET_MS).toISOString().slice(0, 10);
/** StepEntry.date es la medianoche local del servidor de su día calendario. */
const stepKey = (d) => `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
const addDays = (key, n) => new Date(Date.parse(`${key}T00:00:00Z`) + n * DAY_MS).toISOString().slice(0, 10);
const startOfLimaDay = (key) => new Date(Date.parse(`${key}T00:00:00Z`) - TZ_OFFSET_MS);

/**
 * Actividad por usuario y día de Lima desde `fromKey`:
 * Map<userId, Map<'YYYY-MM-DD', { steps, workouts, games, tests, checks, duels, duelWins, km }>>.
 */
async function activityByDay(userIds, fromKey, now) {
  const ids = userIds.map(oid);
  const from = startOfLimaDay(fromKey);
  const [y, m, d] = fromKey.split('-').map(Number);
  const stepsFrom = new Date(y, m - 1, d);
  const day = (field) => ({ $dateToString: { format: '%Y-%m-%d', date: field, timezone: TZ_MONGO } });
  const count = (Model, userField, dateField, extra = {}) => Model.aggregate([
    { $match: { [userField]: { $in: ids }, [dateField]: { $gte: from, $lte: now }, ...extra } },
    { $group: { _id: { u: `$${userField}`, d: day(`$${dateField}`) }, n: { $sum: 1 } } },
  ]);
  const [steps, workouts, games, tests, live, sessions, duels, checks] = await Promise.all([
    StepEntry.aggregate([
      { $match: { user: { $in: ids }, date: { $gte: stepsFrom } } },
      { $group: { _id: { u: '$user', d: '$date' }, steps: { $max: '$steps' } } },
    ]),
    count(Workout, 'user', 'date'),
    count(GameScore, 'user', 'createdAt'),
    count(SkillAttempt, 'user', 'createdAt'),
    TrackingSession.aggregate([
      { $match: { runner: { $in: ids }, status: 'completed', deletedAt: null, endedAt: { $gte: from, $lte: now } } },
      { $group: { _id: { u: '$runner', d: day('$endedAt'), s: { $ifNull: ['$sport', 'run'] } }, km: { $sum: { $ifNull: ['$totalDistance', 0] } } } },
    ]),
    TrainingSession.aggregate([
      { $match: { user: { $in: ids }, distance: { $gt: 0 }, startDate: { $gte: from, $lte: now } } },
      { $group: { _id: { u: '$user', d: day('$startDate'), s: { $ifNull: ['$sport', 'run'] } }, km: { $sum: { $divide: ['$distance', 1000] } } } },
    ]),
    Duel.find({
      status: 'done', winner: { $ne: null }, updatedAt: { $gte: from, $lte: now },
      $or: [{ 'challenger.user': { $in: ids } }, { 'rival.user': { $in: ids } }],
    }, { winner: 1, 'challenger.user': 1, 'rival.user': 1, updatedAt: 1 }).lean(),
    // «Ya lo hice», contado al coach: cumplir lo que tocaba.
    DailyCheck.find({ user: { $in: ids }, status: 'done', date: { $gte: fromKey } }, { user: 1, date: 1 }).lean(),
  ]);

  const byUser = new Map(ids.map((id) => [String(id), new Map()]));
  const slot = (u, key) => {
    const days = byUser.get(String(u));
    if (!days) return null;
    if (!days.has(key)) days.set(key, { steps: 0, workouts: 0, games: 0, tests: 0, checks: 0, duels: 0, km: {}, live: {}, sessions: {}, duelWins: 0 });
    return days.get(key);
  };
  for (const r of steps) { const s = slot(r._id.u, stepKey(r._id.d)); if (s) s.steps = Math.max(s.steps, r.steps || 0); }
  for (const r of workouts) { const s = slot(r._id.u, r._id.d); if (s) s.workouts = r.n; }
  for (const r of games) { const s = slot(r._id.u, r._id.d); if (s) s.games = r.n; }
  for (const r of tests) { const s = slot(r._id.u, r._id.d); if (s) s.tests = r.n; }
  for (const r of live) { const s = slot(r._id.u, r._id.d); if (s) s.live[r._id.s] = (s.live[r._id.s] || 0) + r.km; }
  for (const r of sessions) { const s = slot(r._id.u, r._id.d); if (s) s.sessions[r._id.s] = (s.sessions[r._id.s] || 0) + r.km; }
  for (const r of checks) { const s = slot(r.user, r.date); if (s) s.checks = 1; }
  for (const duel of duels) {
    const key = limaKey(duel.updatedAt);
    for (const side of ['challenger', 'rival']) {
      const s = duel[side] && duel[side].user && slot(duel[side].user, key);
      if (!s) continue;
      s.duels += 1;
      if (duel.winner === side) s.duelWins += 1;
    }
  }
  // La misma salida en vivo y también importada cuenta una vez: el mayor por deporte.
  for (const days of byUser.values()) {
    for (const s of days.values()) {
      for (const sport of new Set([...Object.keys(s.live), ...Object.keys(s.sessions)])) {
        s.km[sport] = Math.max(s.live[sport] || 0, s.sessions[sport] || 0);
      }
    }
  }
  return byUser;
}

/** Desde qué día (de Lima) tiene cada usuario cada pieza, cuándo plantó cada bandera y qué lleva puesto. */
async function walletsOf(userIds) {
  const wallets = await Wallet.find({ user: { $in: userIds.map(oid) } }, { user: 1, ops: 1, equipped: 1 }).lean();
  const out = new Map();
  for (const w of wallets) {
    const gearSince = {};
    const keys = new Map();
    for (const op of w.ops || []) {
      if (op.t === 'purchase' && S.GEAR[op.r]) gearSince[op.r] = op.at ? limaKey(new Date(op.at)) : '2000-01-01';
      if (op.t === 'summit_reward') keys.set(op.k, op.at || null);
    }
    out.set(String(w.user), { gearSince, keys, equipped: w.equipped || {} });
  }
  return out;
}
const noWallet = () => ({ gearSince: {}, keys: new Map(), equipped: {} });

/** Paradas ya pasadas: Map<'usuario|semana', { [parada]: día }>. */
async function stopsOf(userIds, weekKeys) {
  const rows = await SummitStop.find({ user: { $in: userIds.map(oid) }, week: { $in: weekKeys } }, { user: 1, week: 1, stop: 1, day: 1 }).lean();
  const out = new Map();
  for (const r of rows) {
    const key = `${r.user}|${r.week}`;
    if (!out.has(key)) out.set(key, {});
    out.get(key)[r.stop] = r.day;
  }
  return out;
}

/** ¿A esta persona le tocan las paradas esa semana? Desde que usa una app que las tiene. */
const hasStops = (user, weekKey) => !!(user && user.summitStopsFrom) && user.summitStopsFrom <= weekKey;

/**
 * Quienes suben conmigo: mis amigos y gente de mi nivel (mi grupo de la semana).
 * `all` en false (apps anteriores): el grupo solo entra si tengo pocos amigos.
 */
async function companyOf(userId, now, all = true) {
  const me = String(userId);
  const friendships = await Friendship.find(
    { status: 'accepted', $or: [{ a: userId }, { b: userId }] }, { a: 1, b: 1 }
  ).limit(MAX_FRIENDS).lean();
  const friends = [...new Set(friendships.map((f) => (String(f.a) === me ? String(f.b) : String(f.a))))];
  const ids = [me, ...friends];
  let group = [];
  if (all || friends.length < MIN_COMPANY) {
    try {
      const { membership } = await leagues.ensureMembership(userId, now);
      const doc = membership.group && await LeagueGroup.findById(membership.group, { members: 1 }).lean();
      group = ((doc && doc.members) || []).map(String);
      for (const m of group) {
        if (!all && ids.length >= MAX_CLIMBERS) break;
        if (!ids.includes(m)) ids.push(m);
      }
    } catch (e) {
      console.error('summit league:', e.message); // sin grupo, la montaña sale solo con amigos
    }
  }
  return { ids, friends: new Set(friends), group: new Set(group) };
}

/** Estado de un escalador a partir de su actividad y su equipo. */
function climberState(mountain, days, gearSince, weekKeys, todayKey, firstKey, passed = null) {
  const pointsOf = (key) => S.dayPoints(days.get(key));
  // Días seguidos sin entrenar justo antes del lunes.
  let idleBefore = 0;
  for (let key = addDays(weekKeys[0], -1); key >= firstKey; key = addDays(key, -1)) {
    const s = days.get(key);
    if (pointsOf(key) > 0 || (s && s.duelWins > 0)) break;
    idleBefore += 1;
  }
  let activeDays = 0;
  for (let key = firstKey; key <= todayKey; key = addDays(key, 1)) {
    if (pointsOf(key) > 0) activeDays += 1;
  }
  let state = S.climb({
    mountain,
    gearSince,
    idleBefore,
    days: weekKeys.filter((k) => k <= todayKey).map((key) => ({
      key, points: pointsOf(key), duelWins: (days.get(key) || {}).duelWins || 0, done: key < todayKey,
    })),
  });
  if (passed) state = S.applyStops({ mountain, state, passed, gearSince });
  const todayPoints = pointsOf(todayKey);
  return { ...state, stage: S.bodyStage(activeDays), activeDays, todayPoints };
}

const weekDays = (mondayKey) => Array.from({ length: 7 }, (_, i) => addDays(mondayKey, i));

/** ¿Hoy cuenta como día activo? (puntos o un duelo ganado) */
const activeOn = (days, key) => S.dayPoints(days.get(key)) > 0 || ((days.get(key) || {}).duelWins || 0) > 0;

/**
 * Cumbre de la semana pasada sin cobrar: quien llega el domingo no pierde el
 * premio por no abrir la app antes del lunes. null si no llegó o ya la cobró.
 */
function pendingLastWeek(week, days, myWallet, firstKey, passedOf) {
  const last = leagues.weekInfo(new Date(week.start.getTime() - 1));
  if (myWallet.keys.has(`summit:${last.key}`)) return null;
  const mountain = S.mountainForWeek(last.start);
  const lastMonday = limaKey(last.start);
  const state = climberState(
    mountain, days, myWallet.gearSince,
    weekDays(lastMonday), limaKey(week.start), firstKey, passedOf(last.key)
  );
  if (!state.summited) return null;
  return { key: last.key, mountain: { key: mountain.key, name: mountain.name }, reward: S.SUMMIT_REWARD };
}

/** Avisos de la montaña (apps sin actualizar). Siempre dicen qué se gana, nunca qué se pierde. */
function warningsFor(state, zones) {
  const warnings = [];
  if (state.suffering) {
    const zone = zones.find((z) => z.kind === state.zone);
    warnings.push({
      kind: 'gear',
      gear: state.missingGear,
      text: `Con ${S.GEAR[state.missingGear].name.toLowerCase()} tu avatar sube el doble en este tramo (${zone.label.toLowerCase()}).`,
    });
  }
  if (state.fatigued) {
    warnings.push({ kind: 'fatigue', text: 'La montaña te espera: entrena hoy y tu avatar vuelve a subir.' });
  } else if (!state.summited && state.stop == null && state.frac > 0 && state.idleDays === S.REST_DAYS) {
    warnings.push({ kind: 'rest', text: 'Ya descansaste bien: entrena hoy y tu avatar sigue subiendo.' });
  }
  return warnings;
}

// ───── Paradas ─────

const FEATURES = ['steps', 'nutrition'];
/** Funciones que usa la cuenta (sin lista = todas). */
const featuresOf = (user) => (user && user.features && user.features.length ? user.features : FEATURES);

/** Cuántas veces hizo esta semana lo que pide una tarea. «Afiche» lo sabe solo la app. */
async function taskProgress(userId, id, week) {
  const since = { $gte: week.start, $lt: week.end };
  const days = { $in: weekDays(limaKey(week.start)) };
  switch (id) {
    case 'food': return NutritionDay.countDocuments({ user: userId, date: days, $or: [{ waterMl: { $gt: 0 } }, { 'meals.0': { $exists: true } }] });
    case 'test': return SkillAttempt.countDocuments({ user: userId, createdAt: since });
    case 'checkin': return DailyCheck.countDocuments({ user: userId, date: days });
    case 'cheer': return SummitCheer.countDocuments({ from: userId, week: week.key });
    case 'duel': return Duel.countDocuments({ $or: [{ 'challenger.user': userId }, { 'rival.user': userId }], createdAt: since });
    default: return 0;
  }
}

/** La parada en la que espero: el juego y la tarea que la abren. */
async function stopView(userId, user, mine, mountain, week, company) {
  const stop = mountain.stops[mine.stop];
  const id = S.taskFor({ weekStart: week.start, stop: mine.stop, features: featuresOf(user), company });
  const task = S.TASKS[id];
  const done = Math.min(task.need, await taskProgress(userId, id, week));
  return {
    index: mine.stop, title: stop.title, text: stop.text, at: stop.at, waitingM: mine.waitingM,
    game: stop.game, goal: S.GAMES[stop.game].goal,
    task: { id, title: task.title, text: task.text, place: task.place, need: task.need, done },
  };
}

/**
 * Primera vez con una app que tiene paradas: las que ya dejó atrás cuentan como
 * pasadas, para que nadie baje al actualizar.
 */
async function startStops(user, week, mountain, rawFrac, todayKey) {
  const passed = {};
  const docs = mountain.stops.map((s, i) => ({ s, i })).filter(({ s }) => rawFrac >= s.at - 1e-9)
    .map(({ i }) => { passed[i] = todayKey; return { user: user._id, week: week.key, stop: i, how: 'before', day: todayKey }; });
  if (docs.length) {
    await SummitStop.insertMany(docs, { ordered: false }).catch((e) => { if (e.code !== 11000) throw e; });
  }
  await User.updateOne({ _id: user._id }, { $set: { summitStopsFrom: week.key } });
  user.summitStopsFrom = week.key;
  return passed;
}

/**
 * La montaña de la semana. `stops`: la app que pregunta sabe de paradas; `all`:
 * siempre con la gente de mi nivel, aunque tenga muchos amigos.
 */
async function getCurrent(userId, now = new Date(), { stops = false, all = stops } = {}) {
  const week = leagues.weekInfo(now);
  const lastKey = leagues.weekInfo(new Date(week.start.getTime() - 1)).key;
  const mountain = S.mountainForWeek(week.start);
  const next = S.mountainForWeek(week.end);
  const zones = S.zonesOf(mountain);
  const todayKey = limaKey(now);
  const mondayKey = limaKey(week.start);
  const weekKeys = weekDays(mondayKey);
  const firstKey = addDays(todayKey, -(FORM_DAYS - 1)) < mondayKey ? addDays(todayKey, -(FORM_DAYS - 1)) : mondayKey;

  const { ids, friends, group } = await companyOf(userId, now, all);
  const [users, activity, wallets, sentToday, received, stopRows] = await Promise.all([
    User.find({ _id: { $in: ids.map(oid) } }, { displayName: 1, username: 1, look: 1, level: 1, features: 1, summitStopsFrom: 1 }).lean(),
    activityByDay(ids, firstKey, now),
    walletsOf(ids),
    SummitCheer.find({ from: userId, day: todayKey }, { to: 1 }).lean(),
    SummitCheer.find({ to: userId, week: week.key }).sort({ createdAt: -1 }).limit(20).populate('from', 'displayName username').lean(),
    stopsOf(ids, [week.key, lastKey]),
  ]);
  const cheered = new Set(sentToday.map((c) => String(c.to)));
  const me = String(userId);
  const meUser = users.find((u) => String(u._id) === me);
  const passedOf = (user, weekKey) => (hasStops(user, weekKey) ? stopRows.get(`${user._id}|${weekKey}`) || {} : null);

  if (stops && meUser && !meUser.summitStopsFrom) {
    const raw = climberState(mountain, activity.get(me) || new Map(), (wallets.get(me) || noWallet()).gearSince, weekKeys, todayKey, firstKey);
    stopRows.set(`${me}|${week.key}`, await startStops(meUser, week, mountain, raw.frac, todayKey));
  }

  const climbers = S.rankClimbers(users.map((u) => {
    const id = String(u._id);
    const w = wallets.get(id) || noWallet();
    const state = climberState(mountain, activity.get(id) || new Map(), w.gearSince, weekKeys, todayKey, firstKey, passedOf(u, week.key));
    return {
      id,
      name: u.displayName || u.username,
      // La equipación de la tienda viste al avatar, y la estela pinta su camino.
      look: { ...lookOf(u), ...(w.equipped.skin && w.equipped.skin !== 'skin_classic' ? { outfit: w.equipped.skin } : {}) },
      trail: w.equipped.trail || null,
      level: u.level || 0,
      isMe: id === me,
      isFriend: friends.has(id),
      isRival: group.has(id) && id !== me,
      cheeredByMe: cheered.has(id),
      plantedAt: w.keys.get(`summit:${week.key}`) || null,
      ...state,
      gear: Object.keys(w.gearSince),
    };
  })).map((c, i) => ({ ...c, position: i + 1 }));

  const mine = climbers.find((c) => c.isMe);
  const myWallet = wallets.get(me) || noWallet();
  const myDays = activity.get(me) || new Map();
  const claimed = myWallet.keys.has(`summit:${week.key}`);
  // Rival sugerido: quien va justo por encima.
  const above = mine ? climbers.filter((c) => !c.isMe && c.frac > mine.frac).pop() : null;
  const span = mountain.summitM - mountain.baseM;
  const needed = S.gearFor(mountain);
  const owned = new Set(Object.keys(myWallet.gearSince));
  const gearView = (id, extra = {}) => ({
    id, name: S.GEAR[id].name, description: wallet.CATALOG_BY_ID[id].description,
    price: wallet.CATALOG_BY_ID[id].price, owned: owned.has(id), ...extra,
  });

  const myPassed = passedOf(meUser, week.key);
  const [stop, result] = stops && mine ? await Promise.all([
    mine.stop == null ? null : stopView(userId, meUser, mine, mountain, week, climbers.length - 1),
    leagues.pendingResult(userId, now),
  ]) : [null, null];
  const { promote, demote } = leagues.zoneCounts(group.size);

  return {
    week: { key: week.key, endsAt: week.end, daysLeft: Math.max(0, Math.ceil((week.end - now) / DAY_MS)) },
    mountain: {
      key: mountain.key, name: mountain.name, place: mountain.place, kind: mountain.kind,
      baseM: mountain.baseM, summitM: mountain.summitM,
      zones: zones.map((z) => ({
        kind: z.kind, label: z.label, from: z.from, to: z.to,
        fromM: Math.round(mountain.baseM + z.from * span), toM: Math.round(mountain.baseM + z.to * span),
        gear: z.gear ? gearView(z.gear) : null,
      })),
      stops: (myPassed ? mountain.stops : []).map((p, i) => ({
        index: i, at: p.at, atM: Math.round(mountain.baseM + p.at * span), title: p.title, game: p.game, passed: !!myPassed[i],
      })),
    },
    next: {
      key: next.key, name: next.name, place: next.place, kind: next.kind,
      gear: S.gearFor(next).map((id) => gearView(id)),
    },
    me: mine && {
      ...mine,
      stop, // en qué parada espero, o null
      warnings: warningsFor(mine, zones),
      todayGainMax: S.DAY_CAP,
      todayFilled: Math.min(1, mine.todayPoints / S.FULL_DAY_POINTS),
      restLeft: Math.max(0, S.REST_DAYS - mine.idleDays),
      // Último día para entrenar antes de empezar a bajar (aviso de la app).
      trainBy: mine.stop != null ? null : S.lastRestDay({ mountain, state: { ...mine, todayActive: activeOn(myDays, todayKey) }, todayKey, dayKeys: weekKeys }),
      reward: S.SUMMIT_REWARD,
      // Lo que se suma por el puesto si planta la bandera ahora.
      placeBonus: mine.summited && !claimed ? bonusNow(climbers, now).bonus : 0,
      canClaim: mine.summited && !claimed,
      claimed,
    },
    lastWeek: mine ? pendingLastWeek(week, myDays, myWallet, firstKey, (key) => passedOf(meUser, key)) : null,
    // Cómo quedé la semana pasada con la gente de mi nivel (se enseña una vez).
    result,
    // Con la gente de mi nivel: los primeros suman puntos de nivel y los últimos pierden.
    group: { size: group.size, promote, demote },
    climbers,
    gear: needed.map((id) => gearView(id, { neededNow: !!mine && mine.missingGear === id })),
    rival: above ? { id: above.id, name: above.name, gapM: Math.max(1, above.altitudeM - mine.altitudeM) } : null,
    cheers: received.map((c) => ({ name: (c.from && (c.from.displayName || c.from.username)) || 'Alguien', at: c.createdAt })),
    rules: {
      fullDayPoints: S.FULL_DAY_POINTS, dayCap: S.DAY_CAP, noGearFactor: S.NO_GEAR_FACTOR,
      restDays: S.REST_DAYS, slide: S.SLIDE, duelBonus: S.DUEL_BONUS, maxDuelBonus: S.MAX_DUEL_BONUS,
      reward: S.SUMMIT_REWARD, placeBonus: S.PLACE_BONUS, minRace: S.MIN_RACE,
    },
  };
}

/** Puesto y premio extra si yo plantara mi bandera en este momento. */
function bonusNow(climbers, now) {
  const ranked = S.rankClimbers(climbers.map((c) => (c.isMe && !c.plantedAt ? { ...c, plantedAt: now } : c)));
  const position = ranked.findIndex((c) => c.isMe) + 1;
  const racers = climbers.filter((c) => c.points > 0).length;
  return { position, racers, bonus: S.placeBonus(position, racers) };
}

/**
 * Cómo va cada uno en una semana, para la tabla con gente de tu nivel
 * (leagueService): Map<userId, { frac, summitDay, plantedAt, points }>.
 */
async function raceStates(userIds, week, now = new Date()) {
  const over = now >= week.end;
  const end = over ? new Date(week.end.getTime() - 1) : now;
  const todayKey = limaKey(over ? week.end : now); // cerrada: el domingo también terminó
  const mountain = S.mountainForWeek(week.start);
  const mondayKey = limaKey(week.start);
  const firstKey = addDays(mondayKey, -7);
  const ids = userIds.map(String);
  const [users, activity, wallets, stopRows] = await Promise.all([
    User.find({ _id: { $in: ids.map(oid) } }, { summitStopsFrom: 1 }).lean(),
    activityByDay(ids, firstKey, end),
    walletsOf(ids),
    stopsOf(ids, [week.key]),
  ]);
  const byId = new Map(users.map((u) => [String(u._id), u]));
  return new Map(ids.map((id) => {
    const w = wallets.get(id) || noWallet();
    const passed = hasStops(byId.get(id), week.key) ? stopRows.get(`${id}|${week.key}`) || {} : null;
    const state = climberState(mountain, activity.get(id) || new Map(), w.gearSince, weekDays(mondayKey), todayKey, firstKey, passed);
    return [id, { ...state, plantedAt: w.keys.get(`summit:${week.key}`) || null }];
  }));
}

/**
 * Pasa la parada en la que espero: jugando (`how: 'game'`) o con su tarea hecha.
 * Devuelve la montaña ya con lo que tenía guardado.
 */
async function passStop(userId, { stop, how } = {}, now = new Date()) {
  const data = await getCurrent(userId, now, { stops: true });
  const here = data.me && data.me.stop;
  if (!here || here.index !== stop) throw new SummitError(409, 'Esa parada ya la pasaste');
  if (how !== 'game') {
    if (how !== here.task.id) throw new SummitError(400, 'Esa tarea no es de esta parada');
    if (how !== 'poster' && here.task.done < here.task.need) throw new SummitError(400, `Todavía falta: ${here.task.title.toLowerCase()}`);
  }
  try {
    await SummitStop.create({ user: userId, week: data.week.key, stop, how, day: limaKey(now) });
  } catch (e) {
    if (e.code !== 11000) throw e; // tocó dos veces: ya quedó pasada
  }
  return getCurrent(userId, now, { stops: true });
}

/**
 * Planta la bandera y cobra (una sola vez por semana): la de esta semana, con lo
 * que toque por el puesto, o, con `which: 'last'`, la de la pasada si quedó sin
 * cobrar (sin premio por puesto: esa carrera ya terminó).
 */
async function claim(userId, now = new Date(), which = 'current') {
  const data = await getCurrent(userId, now, { all: true });
  const last = which === 'last';
  if (last && !data.lastWeek) throw new SummitError(400, 'No tienes un premio pendiente de la semana pasada');
  if (!last && (!data.me || !data.me.summited)) throw new SummitError(400, 'Todavía no llegas a la cumbre');
  const mountain = last ? data.lastWeek.mountain : data.mountain;
  const { position, racers, bonus } = last ? { position: null, racers: 0, bonus: 0 } : bonusNow(data.climbers, now);
  const res = await wallet.applyOp(userId, {
    key: `summit:${last ? data.lastWeek.key : data.week.key}`, amount: S.SUMMIT_REWARD + bonus, type: 'summit_reward', ref: mountain.key,
  });
  if (!res.applied) throw new SummitError(409, 'Ya cobraste el premio de esta cumbre');
  return { reward: S.SUMMIT_REWARD + bonus, bonus, position, racers, balance: res.balance, mountain: mountain.name };
}

/** Anima a alguien que sube en mi montaña: una vez al día por persona. */
async function cheer(userId, targetId, now = new Date()) {
  if (!mongoose.isValidObjectId(targetId)) throw new SummitError(400, 'Escalador inválido');
  if (String(targetId) === String(userId)) throw new SummitError(400, 'No puedes animarte a ti mismo');
  const { ids } = await companyOf(userId, now);
  if (!ids.includes(String(targetId))) throw new SummitError(403, 'Esa persona no sube en tu montaña');
  const week = leagues.weekInfo(now);
  try {
    await SummitCheer.create({ from: userId, to: targetId, week: week.key, day: limaKey(now) });
  } catch (e) {
    if (e.code === 11000) throw new SummitError(409, 'Ya lo animaste hoy');
    throw e;
  }
  return { ok: true };
}

module.exports = { SummitError, getCurrent, claim, cheer, passStop, raceStates, taskProgress, activityByDay, climberState, limaKey };
