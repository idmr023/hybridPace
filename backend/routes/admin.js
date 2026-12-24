const express = require('express');
const mongoose = require('mongoose');
const auth = require('../middleware/auth');
const requireAdmin = require('../middleware/requireAdmin');
const Club = require('../models/Club');
const { clubBrand } = require('../utils/clubBranding');
const { STATUSES, verificationView, reviewVerification } = require('../utils/clubVerification');

// Administración de la plataforma. Por ahora: revisar las verificaciones de
// clubes (ver utils/clubVerification.js).
const router = express.Router();
router.use(auth, requireAdmin);

// GET /api/admin/clubs?status=pending|approved|rejected → clubes con ese
// estado y quién pidió la verificación (para poder contactarlo).
router.get('/clubs', async (req, res) => {
  try {
    const status = STATUSES.includes(req.query.status) && req.query.status !== 'none' ? req.query.status : 'pending';
    const clubs = await Club.find({ 'verification.status': status })
      .select('name description accent logoVersion code members owner listed verification createdAt')
      .populate('owner', 'displayName username email phone createdAt')
      .sort({ 'verification.requestedAt': 1 }).limit(100).lean();
    res.json({
      success: true,
      status,
      clubs: clubs.map((c) => ({
        ...clubBrand(c),
        description: c.description || '',
        code: c.code,
        membersCount: c.members.length,
        listed: !!c.listed,
        createdAt: c.createdAt,
        verification: verificationView(c),
        owner: c.owner ? {
          id: String(c.owner._id),
          name: c.owner.displayName || c.owner.username,
          username: c.owner.username,
          email: c.owner.email || '',
          phone: c.owner.phone || '',
          since: c.owner.createdAt,
        } : null,
      })),
    });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// PATCH /api/admin/clubs/:id/verification { status: 'approved'|'rejected', note? }
// Rechazar (también uno ya aprobado) lo saca de la lista pública.
router.patch('/clubs/:id/verification', async (req, res) => {
  try {
    const club = mongoose.isValidObjectId(req.params.id) ? await Club.findById(req.params.id) : null;
    if (!club) return res.status(404).json({ error: 'Club no encontrado' });
    club.verification = reviewVerification(club, req.user._id, req.body?.status, req.body?.note);
    if (club.verification.status !== 'approved') club.listed = false;
    await club.save();
    res.json({ success: true, verification: verificationView(club), listed: club.listed });
  } catch (error) {
    res.status(error.status || 500).json({ error: error.message });
  }
});

module.exports = router;
