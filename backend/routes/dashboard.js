// «Mi panel»: plan, mapa muscular, última carrera, nutrición y recuperación
// en una pantalla. Ver docs/DASHBOARD.md.
const express = require('express');
const auth = require('../middleware/auth');
const User = require('../models/User');
const { buildDashboard } = require('../services/dashboardData');

const router = express.Router();
const tzOf = (v) => {
  const n = Number(v);
  return Number.isFinite(n) && Math.abs(n) <= 840 ? Math.round(n) : -300;
};

// GET /api/dashboard?tz=-300 → todas las vistas (con Strava: es tu propio panel)
router.get('/', auth, async (req, res) => {
  try {
    const data = await buildDashboard(req.user._id, { tz: tzOf(req.query.tz) });
    res.json({ success: true, shareWithCoach: req.user.shareDashboardWithCoach === true, ...data });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// PUT /api/dashboard/share { shareWithCoach } → que mis coaches vean gimnasio, comidas y recuperación
router.put('/share', auth, async (req, res) => {
  try {
    if (typeof req.body?.shareWithCoach !== 'boolean') return res.status(400).json({ error: 'shareWithCoach debe ser true o false' });
    await User.updateOne({ _id: req.user._id }, { $set: { shareDashboardWithCoach: req.body.shareWithCoach } });
    res.json({ success: true, shareWithCoach: req.body.shareWithCoach });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

module.exports = router;
