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
const Friendship = require('../models/Friendship');
const LeagueGroup = require('../models/LeagueGroup');
const Wallet = require('../models/Wallet');
const SummitCheer = require('../models/SummitCheer');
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
 * Map<userId, Map<'YYYY-MM-DD', { steps, workouts, games, tests, km, duelWins }>>.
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
  const [steps, workouts, games, tests, live, sessions, duels] = await Promise.all([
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
      status: 'done', winner: { $in: ['challenger', 'rival'] }, updatedAt: { $gte: from, $lte: now },
      $or: [{ 'challenger.user': { $in: ids } }, { 'rival.user': { $in: ids } }],
    }, { winner: 1, 'challenger.user': 1, 'rival.user': 1, updatedAt: 1 }).lean(),
  ]);

  const byUser = new Map(ids.map((id) => [String(id), new Map()]));
  const slot = (u, key) => {
    const days = byUser.get(String(u));
    if (!days) return null;
    if (!days.has(key)) days.set(key, { steps: 0, workouts: 0, games: 0, tests: 0, km: {}, live: {}, sessions: {}, duelWins: 0 });
    return days.get(key);
  };
  for (const r of steps) { const s = slot(r._id.u, stepKey(r._id.d)); if (s) s.steps = Math.max(s.steps, r.steps || 0); }
  for (const r of workouts) { const s = slot(r._id.u, r._id.d); if (s) s.workouts = r.n; }
  for (const r of games) { const s = slot(r._id.u, r._id.d); if (s) s.games = r.n; }
  for (const r of tests) { const s = slot(r._id.u, r._id.d); if (s) s.tests = r.n; }
  for (const r of live) { const s = slot(r._id.u, r._id.d); if (s) s.live[r._id.s] = (s.live[r._id.s] || 0) + r.km; }
  for (const r of sessions) { const s = slot(r._id.u, r._id.d); if (s) s.sessions[r._id.s] = (s.sessions[r._id.s] || 0) + r.km; }
  for (const duel of duels) {
    const winner = duel[duel.winner] && duel[duel.winner].user;
    const s = winner && slot(winner, limaKey(duel.updatedAt));
    if (s) s.duelWins += 1;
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

/** Desde qué día (de Lima) tiene cada usuario cada pieza, y sus premios cobrados. */
async function walletsOf(userIds) {
  const wallets = await Wallet.find({ user: { $in: userIds.map(oid) } }, { user: 1, ops: 1 }).lean();
  const out = new Map();
  for (const w of wallets) {
    const gearSince = {};
    const keys = new Set();
    for (const op of w.ops || []) {
      if (op.t === 'purchase' && S.GEAR[op.r]) gearSince[op.r] = op.at ? limaKey(new Date(op.at)) : '2000-01-01';
      if (op.t === 'summit_reward') keys.add(op.k);
    }
    out.set(String(w.user), { gearSince, keys });
  }
  return out;
}

/** Ids de quienes suben conmigo: amigos y, si son pocos, mi grupo de liga. */
async function companyOf(userId, now) {
  const me = String(userId);
  const friendships = await Friendship.find(
    { status: 'accepted', $or: [{ a: userId }, { b: userId }] }, { a: 1, b: 1 }
  ).limit(MAX_FRIENDS).lean();
  const friends = [...new Set(friendships.map((f) => (String(f.a) === me ? String(f.b) : String(f.a))))];
  const ids = [me, ...friends];
  if (friends.length < MIN_COMPANY) {
    try {
      const { membership } = await leagues.ensureMembership(userId, now);
      const group = membership.group && await LeagueGroup.findById(membership.group, { members: 1 }).lean();
      for (const m of (group && group.members) || []) {
        if (ids.length >= MAX_CLIMBERS) break;
        if (!ids.includes(String(m))) ids.push(String(m));
      }
    } catch (e) {
      console.error('summit league:', e.message); // sin liga, la montaña sale solo con amigos
    }
  }
  return { ids, friends: new Set(friends) };
}

/** Estado de un escalador a partir de su actividad y su equipo. */
function climberState(mountain, days, gearSince, weekKeys, todayKey, firstKey) {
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
  const state = S.climb({
    mountain,
    gearSince,
    idleBefore,
    days: weekKeys.filter((k) => k <= todayKey).map((key) => ({
      key, points: pointsOf(key), duelWins: (days.get(key) || {}).duelWins || 0, done: key < todayKey,
    })),
  });
  const todayPoints = pointsOf(todayKey);
  return { ...state, stage: S.bodyStage(activeDays), activeDays, todayPoints };
}

/** ¿Hoy cuenta como día activo? (puntos o un duelo ganado) */
const activeOn = (days, key) => S.dayPoints(days.get(key)) > 0 || ((days.get(key) || {}).duelWins || 0) > 0;

/**
 * Cumbre de la semana pasada sin cobrar: quien llega el domingo no pierde el
 * premio por no abrir la app antes del lunes. null si no llegó o ya la cobró.
 */
function pendingLastWeek(week, days, myWallet, firstKey) {
  const last = leagues.weekInfo(new Date(week.start.getTime() - 1));
  if (myWallet.keys.has(`summit:${last.key}`)) return null;
  const mountain = S.mountainForWeek(last.start);
  const lastMonday = limaKey(last.start);
  const state = climberState(
    mountain, days, myWallet.gearSince,
    Array.from({ length: 7 }, (_, i) => addDays(lastMonday, i)), limaKey(week.start), firstKey
  );
  if (!state.summited) return null;
  return { key: last.key, mountain: { key: mountain.key, name: mountain.name }, reward: S.SUMMIT_REWARD };
}

function warningsFor(state, zones) {
  const warnings = [];
  if (state.suffering) {
    const zone = zones.find((z) => z.kind === state.zone);
    warnings.push({
      kind: 'gear',
      gear: state.missingGear,
      text: `Sin ${S.GEAR[state.missingGear].name.toLowerCase()} tu avatar ${zone.suffer} y sube a la mitad en el tramo de ${zone.label.toLowerCase()}.`,
    });
  }
  if (state.fatigued) {
    warnings.push({ kind: 'fatigue', text: `Llevas ${state.idleDays} días sin entrenar: tu avatar se cansó y está bajando. Entrena hoy para frenarlo.` });
  } else if (!state.summited && state.frac > 0 && state.idleDays === S.REST_DAYS) {
    warnings.push({ kind: 'rest', text: 'Se te acabó el descanso: si hoy no entrenas, mañana tu avatar empieza a bajar.' });
  }
  return warnings;
}

async function getCurrent(userId, now = new Date()) {
  const week = leagues.weekInfo(now);
  const mountain = S.mountainForWeek(week.start);
  const next = S.mountainForWeek(week.end);
  const zones = S.zonesOf(mountain);
  const todayKey = limaKey(now);
  const mondayKey = limaKey(week.start);
  const weekKeys = Array.from({ length: 7 }, (_, i) => addDays(mondayKey, i));
  const firstKey = addDays(todayKey, -(FORM_DAYS - 1)) < mondayKey ? addDays(todayKey, -(FORM_DAYS - 1)) : mondayKey;

  const { ids, friends } = await companyOf(userId, now);
  const [users, activity, wallets, sentToday, received] = await Promise.all([
    User.find({ _id: { $in: ids.map(oid) } }, { displayName: 1, username: 1, look: 1, level: 1 }).lean(),
    activityByDay(ids, firstKey, now),
    walletsOf(ids),
    SummitCheer.find({ from: userId, day: todayKey }, { to: 1 }).lean(),
    SummitCheer.find({ to: userId, week: week.key }).sort({ createdAt: -1 }).limit(20).populate('from', 'displayName username').lean(),
  ]);
  const cheered = new Set(sentToday.map((c) => String(c.to)));
  const me = String(userId);

  const climbers = S.rankClimbers(users.map((u) => {
    const id = String(u._id);
    const w = wallets.get(id) || { gearSince: {}, keys: new Set() };
    const state = climberState(mountain, activity.get(id) || new Map(), w.gearSince, weekKeys, todayKey, firstKey);
    return {
      id,
      name: u.displayName || u.username,
      look: lookOf(u),
      level: u.level || 0,
      isMe: id === me,
      isFriend: friends.has(id),
      cheeredByMe: cheered.has(id),
      ...state,
      gear: Object.keys(w.gearSince),
    };
  })).map((c, i) => ({ ...c, position: i + 1 }));

  const mine = climbers.find((c) => c.isMe);
  const myWallet = wallets.get(me) || { gearSince: {}, keys: new Set() };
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
    },
    next: {
      key: next.key, name: next.name, place: next.place, kind: next.kind,
      gear: S.gearFor(next).map((id) => gearView(id)),
    },
    me: mine && {
      ...mine,
      warnings: warningsFor(mine, zones),
      todayGainMax: S.DAY_CAP,
      todayFilled: Math.min(1, mine.todayPoints / S.FULL_DAY_POINTS),
      restLeft: Math.max(0, S.REST_DAYS - mine.idleDays),
      // Último día para entrenar antes de empezar a bajar (aviso de la app).
      trainBy: S.lastRestDay({ mountain, state: { ...mine, todayActive: activeOn(myDays, todayKey) }, todayKey, dayKeys: weekKeys }),
      reward: S.SUMMIT_REWARD,
      canClaim: mine.summited && !claimed,
      claimed,
    },
    lastWeek: mine ? pendingLastWeek(week, myDays, myWallet, firstKey) : null,
    climbers,
    gear: needed.map((id) => gearView(id, { neededNow: !!mine && mine.missingGear === id })),
    rival: above ? { id: above.id, name: above.name, gapM: Math.max(1, above.altitudeM - mine.altitudeM) } : null,
    cheers: received.map((c) => ({ name: (c.from && (c.from.displayName || c.from.username)) || 'Alguien', at: c.createdAt })),
    rules: {
      fullDayPoints: S.FULL_DAY_POINTS, dayCap: S.DAY_CAP, noGearFactor: S.NO_GEAR_FACTOR,
      restDays: S.REST_DAYS, slide: S.SLIDE, duelBonus: S.DUEL_BONUS, maxDuelBonus: S.MAX_DUEL_BONUS,
      reward: S.SUMMIT_REWARD,
    },
  };
}

/**
 * Cobra el premio de la cumbre (una sola vez por semana): la de esta semana o,
 * con `which: 'last'`, la de la pasada si quedó sin cobrar.
 */
async function claim(userId, now = new Date(), which = 'current') {
  const data = await getCurrent(userId, now);
  const last = which === 'last';
  if (last && !data.lastWeek) throw new SummitError(400, 'No tienes un premio pendiente de la semana pasada');
  if (!last && (!data.me || !data.me.summited)) throw new SummitError(400, 'Todavía no llegas a la cumbre');
  const mountain = last ? data.lastWeek.mountain : data.mountain;
  const res = await wallet.applyOp(userId, {
    key: `summit:${last ? data.lastWeek.key : data.week.key}`, amount: S.SUMMIT_REWARD, type: 'summit_reward', ref: mountain.key,
  });
  if (!res.applied) throw new SummitError(409, 'Ya cobraste el premio de esta cumbre');
  return { reward: S.SUMMIT_REWARD, balance: res.balance, mountain: mountain.name };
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

module.exports = { SummitError, getCurrent, claim, cheer, activityByDay, climberState, limaKey };
