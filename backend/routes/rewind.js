const express = require('express');
const auth = require('../middleware/auth');
const Club = require('../models/Club');
const DailyStepCredit = require('../models/DailyStepCredit');
const LiveMessage = require('../models/LiveMessage');
const RunRecord = require('../models/RunRecord');
const User = require('../models/User');
const TrainingSession = require('../models/TrainingSession');
const Workout = require('../models/Workout');
const { currentRewindYear, yearAvailable, yearRange, buildRewind } = require('../services/rewind');
const { fillTrackingShapes, stravaShapes, runsQuery, loadOutings } = require('../services/activityLoad');
const { periodOf, buildPeriodSummary } = require('../services/periodSummary');

// «Tu Rewind»: el resumen del año. Ver services/rewind.js y docs/REWIND.md.
const { backfillStrava } = require('../services/stravaBackfill');
const router = express.Router();

function tzOf(req) {
  const tz = parseInt(req.query.tz, 10);
  return Number.isFinite(tz) && Math.abs(tz) <= 840 ? tz : -300;
}

/** Todo lo del año de [user] y su Rewind (null si no tuvo actividad). */
async function rewindFor(user, year, tz) {
  const { from, to } = yearRange(year, tz);
  // Todo el año de Strava, no solo lo sincronizado desde que se conectó.
  await backfillStrava(user, from, to);
  const [runs, trainings, workouts, stepDays, records, clubs] = await Promise.all([
    runsQuery(user._id, from, to),
    TrainingSession.find({ user: user._id, startDate: { $gte: from, $lt: to } })
      .select('sport startDate distance movingTime elapsedTime elevationGain stravaActivityId').lean(),
    Workout.find({ user: user._id, date: { $gte: from, $lt: to } })
      .select('date duration exercises.exerciseName exercises.setsCompleted exercises.repsCompleted exercises.weightKg exercises.setLogs').lean(),
    DailyStepCredit.find({ user: user._id, day: { $gte: from, $lt: to } }).select('day steps').lean(),
    RunRecord.find({ user: user._id }).select('distance seconds achievedAt history').lean(),
    Club.find({ members: user._id }).select('name').lean(),
  ]);
  await Promise.all([fillTrackingShapes(runs), stravaShapes(user._id, trainings)]);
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
  if (rewind) rewind.place = placeOf(user);
  return rewind;
}

const placeOf = (user) => [user.province || user.department, user.country].filter(Boolean).join(', ') || null;

/** Resumen en video de [user] para [period] (de periodOf). strava: false para
 *  el coach. null si no hubo salidas con distancia. */
async function summaryFor(user, period, tz, { strava = true } = {}) {
  if (strava) await backfillStrava(user, period.from, period.to);
  const data = await loadOutings(user._id, period.from, period.to, { strava });
  return buildPeriodSummary({ period, tz, name: user.displayName || user.username, place: placeOf(user), ...data });
}

/** Período de la consulta (?kind=month|year&year=&month=), o responde 400. */
function periodFromQuery(req, res) {
  const tz = tzOf(req);
  const period = periodOf({ kind: req.query.kind, year: req.query.year, month: req.query.month }, new Date(), tz);
  if (!period) res.status(400).json({ error: 'Período no válido' });
  return period;
}

// GET /api/rewind/summary?kind=month|year&year=&month=&tz= → resumen en video
// del mes o del año (cualquier época del año, incluye Strava porque lo ve el
// propio atleta): { success, period, summary (null sin salidas), shareWithCoach }.
router.get('/summary', auth, async (req, res) => {
  try {
    const period = periodFromQuery(req, res);
    if (!period) return;
    const summary = await summaryFor(req.user, period, tzOf(req));
    res.json({ success: true, period: summary?.period ?? { kind: period.kind, year: period.year, month: period.month, days: period.days, label: period.label }, summary, shareWithCoach: req.user.shareSummaryWithCoach === true });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// PUT /api/rewind/summary/sharing { shareWithCoach } → el atleta deja (o no)
// que sus coaches vean su resumen en video (sin Strava). Apagado por defecto.
router.put('/summary/sharing', auth, async (req, res) => {
  try {
    if (typeof req.body?.shareWithCoach !== 'boolean') return res.status(400).json({ error: 'shareWithCoach debe ser true o false' });
    await User.updateOne({ _id: req.user._id }, { $set: { shareSummaryWithCoach: req.body.shareWithCoach } });
    res.json({ success: true, shareWithCoach: req.body.shareWithCoach });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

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
module.exports.summaryFor = summaryFor;
module.exports.periodFromQuery = periodFromQuery;
