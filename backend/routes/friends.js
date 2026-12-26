// Red de amigos: buscar por usuario, solicitud → aceptar, quitar.
// Solo cuentas con «Retos entre amigos» activo. Ver docs/FRIENDS.md.
const express = require('express');
const mongoose = require('mongoose');
const auth = require('../middleware/auth');
const User = require('../models/User');
const Friendship = require('../models/Friendship');
const { pairOf, otherOf, usesFriends, relationFor, requestDecision, searchPattern, publicUser } = require('../utils/friendships');

const router = express.Router();
const USER_FIELDS = 'username displayName avatar level features';
const isId = (v) => mongoose.isValidObjectId(v);
const mineQuery = (me) => ({ $or: [{ a: me }, { b: me }] });

// GET /api/friends → { friends, incoming, outgoing }
router.get('/', auth, async (req, res) => {
  try {
    const me = req.user._id;
    const list = await Friendship.find(mineQuery(me)).sort({ updatedAt: -1 }).limit(400).lean();
    const users = await User.find({ _id: { $in: list.map((f) => otherOf(f, me)) } }).select(USER_FIELDS).lean();
    const byId = new Map(users.map((u) => [String(u._id), u]));
    const out = { friends: [], incoming: [], outgoing: [] };
    for (const f of list) {
      const u = byId.get(String(otherOf(f, me)));
      if (!u) continue;
      const rel = relationFor(f, me);
      const item = { id: f._id, user: publicUser(u), since: f.acceptedAt || f.createdAt };
      if (rel === 'friends') out.friends.push(item);
      else if (rel === 'incoming') out.incoming.push(item);
      else out.outgoing.push(item);
    }
    out.friends.sort((x, y) => x.user.name.localeCompare(y.user.name, 'es'));
    res.json({ success: true, enabled: usesFriends(req.user), ...out });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// GET /api/friends/search?q=ana → hasta 10 cuentas con su relación conmigo
router.get('/search', auth, async (req, res) => {
  try {
    const re = searchPattern(req.query.q);
    if (!re) return res.json({ success: true, users: [] });
    const me = req.user._id;
    const found = await User.find({
      _id: { $ne: me },
      $or: [{ username: re }, { displayName: re }],
      $and: [{ $or: [{ features: null }, { features: { $size: 0 } }, { features: 'steps' }] }],
    }).select(USER_FIELDS).limit(10).lean();
    const pairs = found.map((u) => pairOf(me, u._id));
    const links = pairs.length ? await Friendship.find({ $or: pairs }).lean() : [];
    const rel = (u) => relationFor(links.find((f) => String(otherOf(f, me)) === String(u._id)) || null, me);
    res.json({ success: true, users: found.map((u) => ({ ...publicUser(u), relation: rel(u) })) });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/friends/request { userId | username } → enviar (o aceptar si ya me la enviaron)
router.post('/request', auth, async (req, res) => {
  try {
    const me = req.user;
    const { userId, username } = req.body || {};
    let target = null;
    if (isId(userId)) target = await User.findById(userId).select(USER_FIELDS).lean();
    else if (typeof username === 'string' && username.trim()) {
      target = await User.findOne({ username: username.trim().replace(/^@/, '') }).select(USER_FIELDS).lean();
    }
    const pair = target ? pairOf(me._id, target._id) : null;
    const [existing, friends, pendingOut] = await Promise.all([
      pair ? Friendship.findOne(pair) : null,
      Friendship.countDocuments({ ...mineQuery(me._id), status: 'accepted' }),
      Friendship.countDocuments({ requester: me._id, status: 'pending' }),
    ]);
    const d = requestDecision({ me, target, existing, counts: { friends, pendingOut } });
    if (d.error) return res.status(d.status).json({ error: d.error });
    if (d.action === 'accept') {
      existing.status = 'accepted';
      existing.acceptedAt = new Date();
      await existing.save();
    } else if (d.action === 'create') {
      try {
        await Friendship.create({ ...pair, requester: me._id });
      } catch (e) {
        if (e.code !== 11000) throw e; // la otra persona la envió a la vez
      }
    }
    res.json({ success: true, relation: d.relation, user: publicUser(target) });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/friends/:id/accept → solo quien la recibió
router.post('/:id/accept', auth, async (req, res) => {
  try {
    if (!isId(req.params.id)) return res.status(404).json({ error: 'Solicitud no encontrada' });
    const me = req.user._id;
    const f = await Friendship.findOne({ _id: req.params.id, ...mineQuery(me), status: 'pending', requester: { $ne: me } });
    if (!f) return res.status(404).json({ error: 'Solicitud no encontrada' });
    if (!usesFriends(req.user)) return res.status(403).json({ error: 'Activa «Retos entre amigos» en Funciones de la app' });
    f.status = 'accepted';
    f.acceptedAt = new Date();
    await f.save();
    res.json({ success: true, relation: 'friends' });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// DELETE /api/friends/:id → rechazar, cancelar o quitar amigo (cualquiera de los dos)
router.delete('/:id', auth, async (req, res) => {
  try {
    if (!isId(req.params.id)) return res.status(404).json({ error: 'No encontrado' });
    const r = await Friendship.deleteOne({ _id: req.params.id, ...mineQuery(req.user._id) });
    if (!r.deletedCount) return res.status(404).json({ error: 'No encontrado' });
    res.json({ success: true, relation: 'none' });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

module.exports = router;
