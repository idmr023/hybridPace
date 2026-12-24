const express = require('express');
const auth = require('../middleware/auth');
const Club = require('../models/Club');
const DailyStepCredit = require('../models/DailyStepCredit');
const LiveMessage = require('../models/LiveMessage');
const Route = require('../models/Route');
const RunRecord = require('../models/RunRecord');
const TrackingLocation = require('../models/TrackingLocation');
const TrackingSession = require('../models/TrackingSession');
const TrainingSession = require('../models/TrainingSession');
const Workout = require('../models/Workout');
const { currentRewindYear, yearAvailable, yearRange, buildRewind } = require('../services/rewind');
const { normalizeShape, trackingShape } = require('../services/rewindShapes');

// «Tu Rewind»: el resumen del año. Ver services/rewind.js y docs/REWIND.md.
const router = express.Router();

function tzOf(req) {
  const tz = parseInt(req.query.tz, 10);
  return Number.isFinite(tz) && Math.abs(tz) <= 840 ? tz : -300;
}

/** Forma y desnivel de las carreras que todavía no los tienen: se calculan
 *  desde sus puntos GPS y se guardan en la sesión (la próxima vez ya están). */
async function fillTrackingShapes(runs) {
  const missing = runs.filter((r) => !r.rewindShape);
  for (let i = 0; i < missing.length; i += 5) {
    await Promise.all(missing.slice(i, i + 5).map(async (r) => {
      const locations = await TrackingLocation.find({ roomCode: r.code })
        .sort({ timestamp: 1 })
        .select('latitude longitude altitude accuracy -_id')
        .lean();
      r.rewindShape = trackingShape(locations);
      await TrackingSession.updateOne({ _id: r._id }, { $set: { rewindShape: r.rewindShape } });
    }));
  }
}

/** Formas de las actividades de Strava que tienen su ruta guardada en Rutas. */
async function stravaShapes(user, trainings) {
  const ids = trainings.map((t) => t.stravaActivityId).filter((id) => Number.isFinite(id));
  if (!ids.length) return;
  const routes = await Route.find({ user: user._id, stravaActivityId: { $in: ids } })
    .select('stravaActivityId coordinates.lat coordinates.lng').lean();
  const byId = new Map(routes.map((r) => [r.stravaActivityId, r]));
  for (const t of trainings) {
    const route = byId.get(t.stravaActivityId);
    if (route) t.shape = normalizeShape((route.coordinates || []).map((c) => [c.lat, c.lng]));
  }
}

/** Todo lo del año de [user] y su Rewind (null si no tuvo actividad). */
async function rewindFor(user, year, tz) {
  const { from, to } = yearRange(year, tz);
  const [runs, trainings, workouts, stepDays, records, clubs] = await Promise.all([
    // Sin las salas del simulador de GPS (solo desarrollo, ver lib/utils/gps_simulator.dart).
    TrackingSession.find({ runner: user._id, status: 'completed', deletedAt: null, title: { $ne: 'Prueba simulada' }, startedAt: { $gte: from, $lt: to } })
      .select('code sport startedAt totalDistance avgPace rewindShape').lean(),
    TrainingSession.find({ user: user._id, startDate: { $gte: from, $lt: to } })
      .select('sport startDate distance movingTime elapsedTime elevationGain stravaActivityId').lean(),
    Workout.find({ user: user._id, date: { $gte: from, $lt: to } })
      .select('date duration exercises.exerciseName exercises.setsCompleted exercises.repsCompleted exercises.weightKg exercises.setLogs').lean(),
    DailyStepCredit.find({ user: user._id, day: { $gte: from, $lt: to } }).select('day steps').lean(),
    RunRecord.find({ user: user._id }).select('distance seconds achievedAt history').lean(),
    Club.find({ members: user._id }).select('name').lean(),
  ]);
  await Promise.all([fillTrackingShapes(runs), stravaShapes(user, trainings)]);
  // Ánimos que recibió en sus carreras del año (de los espectadores).
  const codes = runs.map((r) => r.code);
  let cheers = null;
  if (codes.length) {
    const msgs = await LiveMessage.find({ roomCode: { $in: codes }, kind: 'powerUp', senderType: 'spectator' })
      .select('senderName').lean();
    cheers = { total: msgs.length, fans: new Set(msgs.map((m) => (m.senderName || '').trim().toLowerCase()).filter(Boolean)).size };
  }
  const rewind = buildRewind({
    year,
    tz,
    name: user.displayName || user.username,
    runs,
    trainings,
    workouts,
    stepDays,
    records,
    cheers,
    clubs: clubs.map((c) => c.name),
    level: user.level || 0,
  });
  // Para la cabecera del póster: «Arequipa, Perú».
  if (rewind) rewind.place = [user.province || user.department, user.country].filter(Boolean).join(', ') || null;
  return rewind;
}

// GET /api/rewind?tz= → el Rewind del momento: { available, year, rewind }.
// Fuera de temporada (febrero a noviembre) available = false. rewind = null
// si el usuario no tuvo actividad ese año.
router.get('/', auth, async (req, res) => {
  try {
    const year = currentRewindYear();
    if (!year) return res.json({ success: true, available: false, year: null, rewind: null });
    res.json({ success: true, available: true, year, rewind: await rewindFor(req.user, year, tzOf(req)) });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// GET /api/rewind/:year?tz= → el Rewind de un año (pasados o el de la temporada).
router.get('/:year', auth, async (req, res) => {
  try {
    const year = Number(req.params.year);
    if (!yearAvailable(year)) return res.status(404).json({ error: 'Ese Rewind todavía no está disponible' });
    res.json({ success: true, available: true, year, rewind: await rewindFor(req.user, year, tzOf(req)) });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

module.exports = router;
