const Route = require('../models/Route');
const RunRecord = require('../models/RunRecord');
const TrackingLocation = require('../models/TrackingLocation');
const TrackingSession = require('../models/TrackingSession');
const TrainingSession = require('../models/TrainingSession');
const { normalizeShape, trackingShape } = require('./rewindShapes');

// Carga de salidas con su forma para el póster animado (Rewind y resumen en
// video). Ver docs/REWIND.md.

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
async function stravaShapes(userId, trainings) {
  const ids = trainings.map((t) => t.stravaActivityId).filter((id) => Number.isFinite(id));
  if (!ids.length) return;
  const routes = await Route.find({ user: userId, stravaActivityId: { $in: ids } })
    .select('stravaActivityId coordinates.lat coordinates.lng').lean();
  const byId = new Map(routes.map((r) => [r.stravaActivityId, r]));
  for (const t of trainings) {
    const route = byId.get(t.stravaActivityId);
    if (route) t.shape = normalizeShape((route.coordinates || []).map((c) => [c.lat, c.lng]));
  }
}

/** Carreras de la app que cuentan (sin las salas del simulador de GPS, solo
 *  desarrollo: lib/utils/gps_simulator.dart). */
function runsQuery(userId, from, to) {
  return TrackingSession.find({ runner: userId, status: 'completed', deletedAt: null, title: { $ne: 'Prueba simulada' }, startedAt: { $gte: from, $lt: to } })
    .select('code sport startedAt totalDistance avgPace rewindShape').lean();
}

/**
 * Salidas de [userId] entre [from] y [to] con su forma, y sus marcas.
 * strava: false deja fuera lo que vino de Strava (sus términos no dejan
 * mostrárselo a terceros, como el coach); quedan la app, .gpx y a mano.
 */
async function loadOutings(userId, from, to, { strava = true } = {}) {
  const trainingFilter = { user: userId, startDate: { $gte: from, $lt: to } };
  if (!strava) Object.assign(trainingFilter, { source: { $ne: 'strava' }, stravaActivityId: null });
  const [runs, trainings, records] = await Promise.all([
    runsQuery(userId, from, to),
    TrainingSession.find(trainingFilter)
      .select('sport startDate distance movingTime elapsedTime elevationGain stravaActivityId').lean(),
    RunRecord.find({ user: userId }).select('distance seconds achievedAt history').lean(),
  ]);
  await Promise.all([fillTrackingShapes(runs), strava ? stravaShapes(userId, trainings) : null]);
  return { runs, trainings, records };
}

module.exports = { fillTrackingShapes, stravaShapes, runsQuery, loadOutings };
