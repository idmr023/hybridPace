// Retos entre amigos de 10 tipos (1 vs 1 o en grupo, por código o invitación)
// y pruebas personales con niveles. Reglas en utils/arena.js. Ver docs/FRIENDS.md.
const express = require('express');
const mongoose = require('mongoose');
const auth = require('../middleware/auth');
const User = require('../models/User');
const Friendship = require('../models/Friendship');
const ArenaChallenge = require('../models/ArenaChallenge');
const ArenaLog = require('../models/ArenaLog');
const SkillAttempt = require('../models/SkillAttempt');
const A = require('../utils/arena');
const { usesFriends, publicUser } = require('../utils/friendships');

const router = express.Router();
const USER_FIELDS = 'username displayName avatar level features';
const isId = (v) => mongoose.isValidObjectId(v);
const NOT_ENABLED = { error: 'Activa «Retos entre amigos» en Funciones de la app' };

function newCode() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  let code = '';
  for (let i = 0; i < 7; i++) code += chars.charAt(Math.floor(Math.random() * chars.length));
  return code; // 7 letras: los retos de pasos con apuesta usan 6
}

/** Ids de mis amigos aceptados. */
async function friendSet(me) {
  const list = await Friendship.find({ $or: [{ a: me }, { b: me }], status: 'accepted' }).select('a b').lean();
  return new Set(list.map((f) => String(String(f.a) === String(me) ? f.b : f.a)));
}

/** Cierra el reto si ya terminó (una vez): guarda los ganadores. */
async function finalizeIfDue(c, logs) {
  if (c.finishedAt || A.statusOf(c) !== 'finished') return c;
  const rows = A.leaderboard(c.participants, logs || await ArenaLog.find({ challenge: c._id }).select('user amount').lean());
  const winners = A.winnersOf(rows);
  await ArenaChallenge.updateOne({ _id: c._id, finishedAt: null }, { $set: { finishedAt: new Date(), winners } });
  return { ...c, finishedAt: new Date(), winners };
}

/** Resumen para listas. */
function summary(c, me, rows, users) {
  const t = A.TYPE[c.type];
  const mine = rows.find((r) => String(r.user) === String(me));
  const leader = rows[0];
  return {
    id: c._id,
    code: c.code,
    type: c.type,
    typeLabel: t?.label,
    emoji: t?.emoji,
    unit: t?.unit,
    mode: c.mode,
    title: c.title || `${t?.label || 'Reto'} · ${c.durationDays} ${c.durationDays === 1 ? 'día' : 'días'}`,
    durationDays: c.durationDays,
    startDate: c.startDate,
    endDate: c.endDate,
    status: A.statusOf(c),
    participants: c.participants.length,
    capacity: A.capacity(c),
    myTotal: mine?.total || 0,
    myRank: mine?.rank || null,
    leader: leader && users.get(String(leader.user)) ? { ...publicUser(users.get(String(leader.user))), total: leader.total } : null,
    won: (c.winners || []).some((w) => String(w) === String(me)),
  };
}

async function usersById(ids) {
  const list = await User.find({ _id: { $in: ids } }).select(USER_FIELDS).lean();
  return new Map(list.map((u) => [String(u._id), u]));
}

// GET /api/arena/types → tipos de reto, duraciones y pruebas personales
router.get('/types', auth, (req, res) => {
  res.json({ success: true, types: A.TYPES, durations: A.DURATIONS, maxGroup: A.MAX_GROUP, tests: A.TESTS, tiers: A.TIERS });
});

// GET /api/arena → { invites, active, finished }
router.get('/', auth, async (req, res) => {
  try {
    const me = req.user._id;
    const since = new Date(Date.now() - 60 * A.DAY_MS);
    const [mine, invites] = await Promise.all([
      ArenaChallenge.find({ 'participants.user': me, endDate: { $gte: since } }).sort({ endDate: -1 }).limit(60).lean(),
      ArenaChallenge.find({ invited: me, endDate: { $gt: new Date() } }).sort({ createdAt: -1 }).limit(20).lean(),
    ]);
    const logs = mine.length
      ? await ArenaLog.aggregate([
        { $match: { challenge: { $in: mine.map((c) => c._id) } } },
        { $group: { _id: { c: '$challenge', u: '$user' }, amount: { $sum: '$amount' } } },
      ])
      : [];
    const byChallenge = new Map();
    for (const l of logs) {
      const k = String(l._id.c);
      if (!byChallenge.has(k)) byChallenge.set(k, []);
      byChallenge.get(k).push({ user: l._id.u, amount: l.amount });
    }
    const users = await usersById([...new Set([...mine, ...invites].flatMap((c) => [c.creator, ...c.participants.map((p) => p.user)]).map(String))]);
    const out = { active: [], finished: [] };
    for (let c of mine) {
      const cl = byChallenge.get(String(c._id)) || [];
      c = await finalizeIfDue(c, cl);
      const s = summary(c, me, A.leaderboard(c.participants, cl), users);
      (s.status === 'finished' ? out.finished : out.active).push(s);
    }
    out.active.sort((a, b) => new Date(a.endDate) - new Date(b.endDate));
    res.json({
      success: true,
      enabled: usesFriends(req.user),
      invites: invites.map((c) => ({ ...summary(c, me, [], users), from: publicUser(users.get(String(c.creator))) })),
      ...out,
    });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/arena { type, mode, durationDays, title?, invite: [userId] }
router.post('/', auth, async (req, res) => {
  try {
    if (!usesFriends(req.user)) return res.status(403).json(NOT_ENABLED);
    const v = A.validateCreate(req.body);
    if (v.error) return res.status(400).json({ error: v.error });
    const { type, mode, durationDays, title, invite } = v.value;
    const friends = invite.length ? await friendSet(req.user._id) : new Set();
    const notFriend = invite.find((id) => !isId(id) || !friends.has(id));
    if (notFriend) return res.status(400).json({ error: 'Solo puedes invitar a tus amigos' });
    const active = await ArenaChallenge.countDocuments({ 'participants.user': req.user._id, endDate: { $gt: new Date() } });
    if (active >= 20) return res.status(400).json({ error: 'Máximo 20 retos activos a la vez' });
    const now = new Date();
    let code;
    do code = newCode(); while (await ArenaChallenge.exists({ code }));
    const c = await ArenaChallenge.create({
      code, creator: req.user._id, type, mode, title, durationDays,
      startDate: now, endDate: new Date(now.getTime() + durationDays * A.DAY_MS),
      participants: [{ user: req.user._id, joinedAt: now }],
      invited: invite,
    });
    res.status(201).json({ success: true, id: c._id, code: c.code });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

/** Entra al reto si hay cupo (atómico). → documento | null */
function joinAtomic(filter, userId, cap) {
  return ArenaChallenge.findOneAndUpdate(
    { ...filter, endDate: { $gt: new Date() }, 'participants.user': { $ne: userId }, [`participants.${cap - 1}`]: { $exists: false } },
    { $push: { participants: { user: userId, joinedAt: new Date() } }, $pull: { invited: userId } },
    { new: true },
  );
}

// POST /api/arena/join { code }
router.post('/join', auth, async (req, res) => {
  try {
    if (!usesFriends(req.user)) return res.status(403).json(NOT_ENABLED);
    const code = String(req.body?.code || '').trim().toUpperCase();
    if (!/^[A-Z0-9]{7}$/.test(code)) return res.status(400).json({ error: 'El código tiene 7 letras' });
    const c = await ArenaChallenge.findOne({ code }).lean();
    if (!c) return res.status(404).json({ error: 'Código inválido' });
    if (A.isIn(c, req.user._id)) return res.json({ success: true, id: c._id, already: true });
    if (A.statusOf(c) === 'finished') return res.status(400).json({ error: 'Este reto ya terminó' });
    const joined = await joinAtomic({ _id: c._id }, req.user._id, A.capacity(c));
    if (!joined) return res.status(400).json({ error: c.mode === 'duel' ? 'Este 1 vs 1 ya tiene rival' : 'El reto está lleno' });
    res.json({ success: true, id: c._id });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/arena/:id/accept | /decline → responder una invitación
router.post('/:id/:answer', auth, async (req, res, next) => {
  if (!['accept', 'decline'].includes(req.params.answer)) return next();
  try {
    if (!isId(req.params.id)) return res.status(404).json({ error: 'Invitación no encontrada' });
    const c = await ArenaChallenge.findOne({ _id: req.params.id, invited: req.user._id }).lean();
    if (!c) return res.status(404).json({ error: 'Invitación no encontrada' });
    if (req.params.answer === 'decline') {
      await ArenaChallenge.updateOne({ _id: c._id }, { $pull: { invited: req.user._id } });
      return res.json({ success: true });
    }
    if (!usesFriends(req.user)) return res.status(403).json(NOT_ENABLED);
    const joined = await joinAtomic({ _id: c._id }, req.user._id, A.capacity(c));
    if (!joined) {
      await ArenaChallenge.updateOne({ _id: c._id }, { $pull: { invited: req.user._id } });
      return res.status(400).json({ error: A.statusOf(c) === 'finished' ? 'Este reto ya terminó' : 'El reto está lleno' });
    }
    res.json({ success: true, id: c._id });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

/** Reto donde participo, o responde 404. */
async function loadMine(req, res) {
  if (!isId(req.params.id)) { res.status(404).json({ error: 'Reto no encontrado' }); return null; }
  const c = await ArenaChallenge.findOne({ _id: req.params.id, 'participants.user': req.user._id }).lean();
  if (!c) res.status(404).json({ error: 'Reto no encontrado' });
  return c;
}

// GET /api/arena/:id?tz= → detalle: ranking, mi día y lo último anotado
router.get('/:id', auth, async (req, res) => {
  try {
    let c = await loadMine(req, res);
    if (!c) return;
    const me = req.user._id;
    const today = A.localDay(new Date(), A.tzOf(req.query.tz));
    const logs = await ArenaLog.find({ challenge: c._id }).sort({ createdAt: -1 }).limit(2000).lean();
    c = await finalizeIfDue(c, logs);
    const rows = A.leaderboard(c.participants, logs);
    const users = await usersById([...new Set([...c.participants.map((p) => String(p.user)), ...c.invited.map(String)])]);
    const t = A.TYPE[c.type];
    const myToday = logs.filter((l) => String(l.user) === String(me) && l.day === today);
    // Cada día del reto con el total de cada uno (para la gráfica).
    const days = [];
    for (let d = new Date(c.startDate); d < new Date(c.endDate) && days.length < 31; d = new Date(d.getTime() + A.DAY_MS)) {
      days.push(A.localDay(d, A.tzOf(req.query.tz)));
    }
    res.json({
      success: true,
      challenge: {
        ...summary(c, me, rows, users),
        isCreator: String(c.creator) === String(me),
        type: t,
        today,
        canLog: A.statusOf(c) === 'active',
        myToday: Math.round(myToday.reduce((a, l) => a + l.amount, 0) * 100) / 100,
        myTodayLogs: myToday.map((l) => ({ id: l._id, amount: l.amount, at: l.createdAt })),
        winners: (c.winners || []).map(String),
        leaderboard: rows.map((r) => ({ ...publicUser(users.get(String(r.user))), total: r.total, rank: r.rank, isMe: String(r.user) === String(me) })),
        invited: c.invited.map((id) => publicUser(users.get(String(id)))).filter(Boolean),
        recent: logs.slice(0, 20).map((l) => ({ user: publicUser(users.get(String(l.user))), amount: l.amount, day: l.day, at: l.createdAt })),
        days,
      },
    });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/arena/:id/log { amount, tz } → anotar (pasos: el total del día)
router.post('/:id/log', auth, async (req, res) => {
  try {
    const c = await loadMine(req, res);
    if (!c) return;
    if (A.statusOf(c) !== 'active') return res.status(400).json({ error: 'Este reto ya terminó' });
    const v = A.validateAmount(c.type, req.body?.amount);
    if (v.error) return res.status(400).json({ error: v.error });
    const day = A.localDay(new Date(), A.tzOf(req.body?.tz));
    const todayLogs = await ArenaLog.find({ challenge: c._id, user: req.user._id, day }).lean();
    const dayTotal = A.TYPE[c.type].mode === 'daily'
      ? Math.max(0, ...todayLogs.map((l) => l.amount))
      : todayLogs.reduce((a, l) => a + l.amount, 0);
    const d = A.applyDayCap(c.type, v.amount, dayTotal);
    if (d.error) return res.status(400).json({ error: d.error });
    if (d.replace) {
      await ArenaLog.deleteMany({ challenge: c._id, user: req.user._id, day });
    }
    const log = await ArenaLog.create({ challenge: c._id, user: req.user._id, day, amount: d.amount });
    res.status(201).json({ success: true, id: log._id, amount: d.amount, trimmed: d.amount < v.amount });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// DELETE /api/arena/:id/logs/:logId → deshacer un registro mío de hoy
router.delete('/:id/logs/:logId', auth, async (req, res) => {
  try {
    const c = await loadMine(req, res);
    if (!c) return;
    if (!isId(req.params.logId)) return res.status(404).json({ error: 'Registro no encontrado' });
    const day = A.localDay(new Date(), A.tzOf(req.query.tz));
    const r = await ArenaLog.deleteOne({ _id: req.params.logId, challenge: c._id, user: req.user._id, day });
    if (!r.deletedCount) return res.status(404).json({ error: 'Solo puedes deshacer lo de hoy' });
    res.json({ success: true });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/arena/:id/invite { userIds } → invitar a más amigos
router.post('/:id/invite', auth, async (req, res) => {
  try {
    const c = await loadMine(req, res);
    if (!c) return;
    if (A.statusOf(c) !== 'active') return res.status(400).json({ error: 'Este reto ya terminó' });
    const ids = Array.isArray(req.body?.userIds) ? [...new Set(req.body.userIds.map(String))] : [];
    const friends = await friendSet(req.user._id);
    if (!ids.length || ids.some((id) => !isId(id) || !friends.has(id))) return res.status(400).json({ error: 'Solo puedes invitar a tus amigos' });
    const fresh = ids.filter((id) => !A.isIn(c, id));
    if (c.participants.length + fresh.length > A.capacity(c)) {
      return res.status(400).json({ error: c.mode === 'duel' ? 'Un 1 vs 1 es con una sola persona' : `Máximo ${A.MAX_GROUP} personas` });
    }
    await ArenaChallenge.updateOne({ _id: c._id }, { $addToSet: { invited: { $each: fresh } } });
    res.json({ success: true, invited: fresh.length });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/arena/:id/leave → salir (si quedo solo, se borra)
router.post('/:id/leave', auth, async (req, res) => {
  try {
    const c = await loadMine(req, res);
    if (!c) return;
    const me = String(req.user._id);
    const rest = c.participants.filter((p) => String(p.user) !== me);
    await ArenaLog.deleteMany({ challenge: c._id, user: req.user._id });
    if (!rest.length) {
      await ArenaLog.deleteMany({ challenge: c._id });
      await ArenaChallenge.deleteOne({ _id: c._id });
      return res.json({ success: true, deleted: true });
    }
    await ArenaChallenge.updateOne({ _id: c._id }, {
      $set: { participants: rest, ...(String(c.creator) === me ? { creator: rest[0].user } : {}) },
      $pull: { winners: req.user._id },
    });
    res.json({ success: true });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// ───── Pruebas personales ─────

/** Mejor intento de cada prueba. → {test: value} */
async function bestsOf(userId) {
  const rows = await SkillAttempt.aggregate([
    { $match: { user: new mongoose.Types.ObjectId(String(userId)) } },
    { $group: { _id: '$test', best: { $max: '$value' }, attempts: { $sum: 1 }, last: { $max: '$createdAt' } } },
  ]);
  return new Map(rows.map((r) => [r._id, r]));
}

// GET /api/arena/skills/me → cada prueba con mi mejor marca y nivel
router.get('/skills/me', auth, async (req, res) => {
  try {
    const bests = await bestsOf(req.user._id);
    const tests = A.TESTS.map((t) => {
      const b = bests.get(t.key);
      const value = b?.best || 0;
      return { ...t, best: value || null, attempts: b?.attempts || 0, lastAt: b?.last || null, ...A.tierProgress(t.key, value), done: !!value };
    });
    const overall = A.overallTier(Object.fromEntries([...bests].map(([k, v]) => [k, v.best])));
    res.json({ success: true, tests, overall, tiers: A.TIERS });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// GET /api/arena/skills/:test/history → mis últimos intentos
router.get('/skills/:test/history', auth, async (req, res) => {
  try {
    if (!A.TEST[req.params.test]) return res.status(404).json({ error: 'Prueba no encontrada' });
    const list = await SkillAttempt.find({ user: req.user._id, test: req.params.test }).sort({ createdAt: -1 }).limit(30).lean();
    res.json({ success: true, attempts: list.map((a) => ({ value: a.value, at: a.createdAt })) });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/arena/skills/:test { value } → guardar un intento
router.post('/skills/:test', auth, async (req, res) => {
  try {
    const v = A.validateAttempt(req.params.test, req.body?.value);
    if (v.error) return res.status(400).json({ error: v.error });
    const since = new Date(Date.now() - A.DAY_MS);
    if (await SkillAttempt.countDocuments({ user: req.user._id, createdAt: { $gte: since } }) >= 30) {
      return res.status(429).json({ error: 'Muchos intentos por hoy: descansa y vuelve mañana' });
    }
    const prev = (await bestsOf(req.user._id)).get(req.params.test)?.best || 0;
    await SkillAttempt.create({ user: req.user._id, test: req.params.test, value: v.value });
    const before = A.tierIndex(req.params.test, prev);
    const after = A.tierIndex(req.params.test, Math.max(prev, v.value));
    res.status(201).json({
      success: true,
      value: v.value,
      best: Math.max(prev, v.value),
      isRecord: v.value > prev,
      levelUp: after > before,
      ...A.tierProgress(req.params.test, Math.max(prev, v.value)),
    });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

module.exports = router;
