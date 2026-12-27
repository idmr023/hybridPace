// Duelos de repeticiones contadas con la cámara, contra alguien de tu liga.
// Ver docs/DUELS.md y utils/duels.js (reglas).
const express = require('express');
const auth = require('../middleware/auth');
const Duel = require('../models/Duel');
const User = require('../models/User');
const D = require('../utils/duels');
const { getUserXpData, tierForLevel, refreshUserLevel, TIERS } = require('../services/xpService');

const router = express.Router();
const DAY_MS = 86400000;
const MAX_PER_DAY = 10; // duelos por día (crear o aceptar)
const ACTIVE = ['open', 'accepted', 'waiting', 'ready'];

const same = (a, b) => a != null && b != null && String(a?._id || a) === String(b?._id || b);

function publicUser(u) {
  if (!u || !u._id) return null;
  // Solo nombre visible, avatar y nivel: nada de correo ni datos privados.
  return { id: String(u._id), name: u.displayName || u.username || 'Atleta', avatar: u.avatar || 'runner', level: u.level || 0 };
}

function view(d, me, now = new Date()) {
  const mine = same(d.challenger.user, me) ? 'challenger' : 'rival';
  const other = mine === 'challenger' ? 'rival' : 'challenger';
  const done = d.status === 'done';
  const o = d[other] || {};
  // En diferido el rival ve la marca a batir; en vivo, las marcas se ven al final.
  const showOther = done || (d.mode === 'async' && other === 'challenger');
  return {
    id: String(d._id),
    exercise: d.exercise,
    mode: d.mode,
    status: d.status,
    role: mine,
    tier: TIERS[d.tier] || TIERS[0],
    me: { reps: d[mine].reps, points: d[mine].points || 0, played: d[mine].reps != null },
    opponent: o.user ? { ...publicUser(o.user), reps: showOther ? o.reps : null, played: o.reps != null } : null,
    winner: d.winner == null ? null : d.winner === 'draw' ? 'draw' : d.winner === mine ? 'me' : 'opponent',
    expiresAt: d.expiresAt, playBy: d.playBy, startAt: d.startAt, createdAt: d.createdAt,
    serverNow: now,
  };
}

const populate = (q) => q.populate('challenger.user', 'displayName username avatar level').populate('rival.user', 'displayName username avatar level');

/** Suma o resta los puntos del duelo una sola vez. */
async function settle(id) {
  const d = await Duel.findOneAndUpdate({ _id: id, status: 'done', settled: false }, { $set: { settled: true } }, { new: true });
  if (!d) return;
  const pts = D.pointsFor(d.winner, d.challenger.level, d.rival?.level);
  const set = {};
  for (const side of ['challenger', 'rival']) {
    const uid = d[side]?.user;
    let p = pts[side];
    if (!uid || !p) continue;
    const u = await User.findById(uid);
    if (!u) continue;
    if (p < 0) p = Math.max(p, -(u.xp || 0)); // los puntos nunca bajan de 0
    set[`${side}.points`] = p;
    u.rankAdjust = (u.rankAdjust || 0) + p;
    await refreshUserLevel(u);
  }
  if (Object.keys(set).length) await Duel.updateOne({ _id: d._id }, { $set: set });
}

/** Aplica los vencimientos (perezoso, al leer). */
async function refresh(d) {
  const ch = D.lapse(d);
  if (!ch) return d;
  const $set = { status: ch.status };
  if (ch.winner) $set.winner = ch.winner;
  await Duel.updateOne({ _id: d._id, status: d.status }, { $set });
  if (ch.settle) await settle(d._id);
  return populate(Duel.findById(d._id));
}

async function rankOf(user) {
  const data = await getUserXpData(user);
  return { level: data.level, tier: tierForLevel(data.level).index };
}

async function underDailyLimit(userId) {
  const since = new Date(Date.now() - DAY_MS);
  const n = await Duel.countDocuments({ $or: [{ 'challenger.user': userId }, { 'rival.user': userId }], createdAt: { $gte: since } });
  return n < MAX_PER_DAY;
}

/** Rivales recientes: no se repite el mismo rival en 12 h (no se "regalan" puntos). */
async function recentRivals(userId) {
  const since = new Date(Date.now() - DAY_MS / 2);
  const list = await Duel.find({ $or: [{ 'challenger.user': userId }, { 'rival.user': userId }], createdAt: { $gte: since } }).select('challenger.user rival.user').lean();
  return [...new Set(list.flatMap((d) => [d.challenger.user, d.rival?.user]).filter((u) => u && !same(u, userId)).map(String))];
}

// GET /api/duels → ejercicios, mi liga, lo que está en juego, récord y mis duelos
router.get('/', auth, async (req, res) => {
  try {
    const me = req.user._id;
    const { level, tier } = await rankOf(req.user);
    let list = await populate(Duel.find({ $or: [{ 'challenger.user': me }, { 'rival.user': me }] }).sort({ createdAt: -1 }).limit(40));
    list = await Promise.all(list.map(refresh));
    const done = list.filter((d) => d.status === 'done');
    const views = list.map((d) => view(d, me));
    const record = { wins: 0, losses: 0, draws: 0 };
    for (const v of views.filter((x) => x.status === 'done')) {
      if (v.winner === 'me') record.wins++;
      else if (v.winner === 'opponent') record.losses++;
      else record.draws++;
    }
    const waiting = await Duel.countDocuments({ mode: 'async', status: 'open', tier, 'challenger.user': { $ne: me }, expiresAt: { $gt: new Date() } });
    res.json({
      success: true,
      exercises: D.EXERCISES,
      setSeconds: D.SET_MS / 1000,
      level,
      tier: TIERS[tier],
      stake: D.stake(level),
      record,
      waiting, // retos abiertos de tu liga esperando rival
      active: views.filter((v) => ACTIVE.includes(v.status)),
      history: views.filter((v) => !ACTIVE.includes(v.status)).slice(0, 20),
      played: done.length,
    });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/duels/find { exercise } → acepta un reto abierto de tu liga (o null si no hay)
router.post('/find', auth, async (req, res) => {
  try {
    const ex = D.EXERCISE[req.body?.exercise];
    if (!ex) return res.status(400).json({ error: 'Elige un ejercicio' });
    if (!(await underDailyLimit(req.user._id))) return res.status(429).json({ error: `Máximo ${MAX_PER_DAY} duelos por día` });
    const { level, tier } = await rankOf(req.user);
    const now = new Date();
    const avoid = await recentRivals(req.user._id);
    const d = await Duel.findOneAndUpdate(
      {
        mode: 'async', status: 'open', exercise: ex.key, tier, expiresAt: { $gt: now },
        'challenger.user': { $nin: [req.user._id, ...avoid] },
      },
      { $set: { status: 'accepted', rival: { user: req.user._id, level }, playBy: new Date(now.getTime() + D.ASYNC_PLAY_MS) } },
      { sort: { createdAt: 1 }, new: true },
    );
    if (!d) return res.json({ success: true, duel: null });
    res.json({ success: true, duel: view(await populate(Duel.findById(d._id)), req.user._id) });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/duels { exercise, set } → deja tu serie como reto abierto 24 h
router.post('/', auth, async (req, res) => {
  try {
    const exercise = req.body?.exercise;
    const v = D.validateSet(exercise, req.body?.set);
    if (v.error) return res.status(400).json({ error: v.error });
    if (v.reps < 1) return res.status(400).json({ error: 'Haz al menos una repetición para retar' });
    if (!(await underDailyLimit(req.user._id))) return res.status(429).json({ error: `Máximo ${MAX_PER_DAY} duelos por día` });
    const open = await Duel.countDocuments({ 'challenger.user': req.user._id, status: 'open' });
    if (open >= D.MAX_OPEN) return res.status(409).json({ error: `Ya tienes ${D.MAX_OPEN} retos esperando rival` });
    const { level, tier } = await rankOf(req.user);
    const now = new Date();
    const d = await Duel.create({
      exercise, mode: 'async', tier, status: 'open',
      challenger: { user: req.user._id, level, reps: v.reps, at: now },
      expiresAt: new Date(now.getTime() + D.ASYNC_OPEN_MS),
    });
    res.status(201).json({ success: true, duel: view(await populate(Duel.findById(d._id)), req.user._id) });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/duels/live { exercise } → empareja con alguien conectado o espera
router.post('/live', auth, async (req, res) => {
  try {
    const ex = D.EXERCISE[req.body?.exercise];
    if (!ex) return res.status(400).json({ error: 'Elige un ejercicio' });
    if (!(await underDailyLimit(req.user._id))) return res.status(429).json({ error: `Máximo ${MAX_PER_DAY} duelos por día` });
    const me = req.user._id;
    const { level, tier } = await rankOf(req.user);
    const now = new Date();
    // Deja de esperar en cualquier búsqueda anterior.
    await Duel.updateMany({ mode: 'live', status: 'waiting', 'challenger.user': me }, { $set: { status: 'cancelled' } });
    const avoid = await recentRivals(me);
    let d = await Duel.findOneAndUpdate(
      {
        mode: 'live', status: 'waiting', exercise: ex.key, tier,
        createdAt: { $gte: new Date(now.getTime() - D.LIVE_WAIT_MS) },
        'challenger.user': { $nin: [me, ...avoid] },
      },
      { $set: { status: 'ready', rival: { user: me, level }, startAt: new Date(now.getTime() + D.LIVE_COUNTDOWN_MS) } },
      { sort: { createdAt: 1 }, new: true },
    );
    if (!d) d = await Duel.create({ exercise: ex.key, mode: 'live', tier, status: 'waiting', challenger: { user: me, level } });
    res.status(d.status === 'ready' ? 200 : 201).json({ success: true, duel: view(await populate(Duel.findById(d._id)), me) });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

async function loadMine(req, res) {
  const d0 = await populate(Duel.findById(req.params.id)).catch(() => null);
  if (!d0 || !(same(d0.challenger.user, req.user._id) || same(d0.rival?.user, req.user._id))) {
    res.status(404).json({ error: 'Duelo no encontrado' });
    return null;
  }
  return refresh(d0);
}

// GET /api/duels/:id → estado (la app lo consulta mientras espera)
router.get('/:id', auth, async (req, res) => {
  try {
    const d = await loadMine(req, res);
    if (d) res.json({ success: true, duel: view(d, req.user._id) });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/duels/:id/play { set } → envía tu serie
router.post('/:id/play', auth, async (req, res) => {
  try {
    const d = await loadMine(req, res);
    if (!d) return;
    const side = same(d.challenger.user, req.user._id) ? 'challenger' : 'rival';
    const v = D.validateSet(d.exercise, req.body?.set);
    if (v.error) return res.status(400).json({ error: v.error });
    const now = new Date();
    if (d.mode === 'async') {
      if (side !== 'rival' || d.status !== 'accepted') return res.status(409).json({ error: 'Este duelo ya no espera tu serie' });
      await Duel.updateOne({ _id: d._id, status: 'accepted' }, {
        $set: { 'rival.reps': v.reps, 'rival.at': now, status: 'done', winner: D.outcome(d.challenger.reps, v.reps) },
      });
    } else {
      if (d.status !== 'ready' || d[side].reps != null) return res.status(409).json({ error: 'Este duelo ya no espera tu serie' });
      if (now < new Date(new Date(d.startAt).getTime() + D.SET_MS - 5000)) return res.status(409).json({ error: 'La serie aún no termina' });
      const r = await Duel.findOneAndUpdate({ _id: d._id, status: 'ready', [`${side}.reps`]: null }, { $set: { [`${side}.reps`]: v.reps, [`${side}.at`]: now } }, { new: true });
      if (r && r.challenger.reps != null && r.rival.reps != null) {
        await Duel.updateOne({ _id: d._id, status: 'ready' }, { $set: { status: 'done', winner: D.outcome(r.challenger.reps, r.rival.reps) } });
      }
    }
    await settle(d._id);
    const fresh = await populate(Duel.findById(d._id));
    res.json({ success: true, duel: view(fresh, req.user._id) });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/duels/:id/cancel → retira tu reto mientras nadie lo aceptó
router.post('/:id/cancel', auth, async (req, res) => {
  try {
    const r = await Duel.updateOne(
      { _id: req.params.id, 'challenger.user': req.user._id, status: { $in: ['open', 'waiting'] } },
      { $set: { status: 'cancelled' } },
    );
    if (!r.modifiedCount) return res.status(409).json({ error: 'Ya no se puede retirar' });
    res.json({ success: true });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

module.exports = router;
module.exports._test = { view, settle, refresh };
