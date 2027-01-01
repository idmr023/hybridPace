const express = require('express');
const auth = require('../middleware/auth');
const summit = require('../services/summitService');
const { nowFromRequest } = require('../services/leagueService');

const router = express.Router();

function fail(res, error, fallback) {
  if (error instanceof summit.SummitError) return res.status(error.status).json({ error: error.message });
  console.error('summit', error.message);
  res.status(500).json({ error: fallback });
}

// GET /api/summit — la montaña de la semana: tramos, yo, quienes suben conmigo y el equipo
router.get('/', auth, async (req, res) => {
  try {
    res.json(await summit.getCurrent(req.userId, nowFromRequest(req)));
  } catch (error) {
    fail(res, error, 'Error al cargar La Expedición');
  }
});

// POST /api/summit/claim { week?: 'last' } — cobra el premio por hacer cumbre
// esta semana o, con week:'last', el que quedó pendiente de la pasada
router.post('/claim', auth, async (req, res) => {
  try {
    res.json(await summit.claim(req.userId, nowFromRequest(req), req.body && req.body.week === 'last' ? 'last' : 'current'));
  } catch (error) {
    fail(res, error, 'Error al cobrar el premio');
  }
});

// POST /api/summit/cheer { userId } — anima a alguien de mi montaña (una vez al día)
router.post('/cheer', auth, async (req, res) => {
  try {
    res.status(201).json(await summit.cheer(req.userId, req.body && req.body.userId, nowFromRequest(req)));
  } catch (error) {
    fail(res, error, 'Error al enviar el ánimo');
  }
});

module.exports = router;
