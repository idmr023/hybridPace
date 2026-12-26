// Trae de Strava todas las actividades de un rango (por páginas) y las guarda
// como TrainingSession sin duplicar. La sincronización automática solo mira
// hacia adelante desde la última importada (o 30 días la primera vez), así
// que el historial anterior quedaba fuera del Rewind y del resumen del año.
const TrainingSession = require('../models/TrainingSession');
const { getStravaAccessToken, stravaGet, hasStrava } = require('./stravaClient');

const PER_PAGE = 100;
const MAX_PAGES = 10; // hasta 1000 actividades por rango
const EVERY_MS = 6 * 3600 * 1000; // el mismo rango, como mucho cada 6 h por usuario
const recent = new Map();

/**
 * Importa las actividades de Strava de [from, to). Devuelve cuántas nuevas
 * guardó (0 si no tiene Strava o ya se hizo hace poco). Nunca lanza: si
 * Strava falla, el resumen se arma con lo que ya hay.
 */
async function backfillStrava(user, from, to, { now = Date.now() } = {}) {
  if (!hasStrava(user)) return 0;
  const key = `${user._id}:${from.toISOString().slice(0, 10)}:${to.toISOString().slice(0, 10)}`;
  if (now - (recent.get(key) || 0) < EVERY_MS) return 0;
  recent.set(key, now);
  // Perezoso: routes/training.js define cómo se convierte una actividad.
  const { toSessionFromStrava, summaryFields } = require('../routes/training');
  try {
    const token = await getStravaAccessToken(user);
    const after = Math.floor(from.getTime() / 1000);
    const before = Math.floor(Math.min(to.getTime(), now) / 1000);
    let added = 0;
    for (let page = 1; page <= MAX_PAGES; page++) {
      const acts = await stravaGet(token, '/athlete/activities', { after, before, per_page: PER_PAGE, page });
      if (!Array.isArray(acts) || acts.length === 0) break;
      for (const act of acts) {
        const doc = toSessionFromStrava(user._id, act);
        const r = await TrainingSession.updateOne(
          { user: user._id, stravaActivityId: act.id },
          { $setOnInsert: { ...summaryFields(doc), ...(doc.rpe ? { rpe: doc.rpe } : {}) } },
          { upsert: true, setDefaultsOnInsert: true },
        );
        if (r.upsertedCount) added++;
      }
      if (acts.length < PER_PAGE) break;
    }
    return added;
  } catch (error) {
    recent.delete(key); // se puede reintentar
    console.error('[StravaBackfill]', error.message);
    return 0;
  }
}

module.exports = { backfillStrava };
