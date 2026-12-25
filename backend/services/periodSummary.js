const { FIRST_YEAR, activities, timeline } = require('./rewind');

// Resumen en video de un mes o de un año, todo el año (no solo en temporada de
// Rewind): el mismo póster animado del Rewind para el atleta y, si él lo
// activa, para su coach (sin Strava). Lógica pura, sin Mongo: los datos los
// trae services/activityLoad.js. Ver docs/REWIND.md («Resumen en video»).

const LIMA_TZ = -300;
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

const round = (n, d = 0) => Math.round(n * 10 ** d) / 10 ** d;
const local = (date, tz) => new Date(new Date(date).getTime() + tz * 60000);

/**
 * El período pedido, o null si no es válido o todavía no empezó.
 * { kind: 'month' | 'year', year, month (1–12, solo mes) } →
 * { kind, year, month, from, to, start, days, label }. from/to: instantes de
 * inicio y fin en hora local; start: medianoche del primer día en UTC (para
 * contar días); days: días del período (el anillo del póster).
 */
function periodOf({ kind, year, month } = {}, now = new Date(), tz = LIMA_TZ) {
  const y = Number(year);
  const today = local(now, tz);
  if (!Number.isInteger(y) || y < FIRST_YEAR || y > today.getUTCFullYear()) return null;
  if (kind === 'year') {
    const start = Date.UTC(y, 0, 1);
    const end = Date.UTC(y + 1, 0, 1);
    return { kind, year: y, month: null, start, from: new Date(start - tz * 60000), to: new Date(end - tz * 60000), days: Math.round((end - start) / 86400000), label: String(y) };
  }
  if (kind === 'month') {
    const m = Number(month);
    if (!Number.isInteger(m) || m < 1 || m > 12) return null;
    const start = Date.UTC(y, m - 1, 1);
    if (start > Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), 1)) return null; // futuro
    const end = Date.UTC(y, m, 1);
    return { kind, year: y, month: m, start, from: new Date(start - tz * 60000), to: new Date(end - tz * 60000), days: Math.round((end - start) / 86400000), label: `${MONTHS[m - 1]} ${y}` };
  }
  return null;
}

/** Mejores marcas logradas dentro del período (para la cabecera del póster). */
function recordsIn(records, from, to) {
  return records
    .map((r) => {
      const inside = [{ seconds: r.seconds, achievedAt: r.achievedAt }, ...(r.history || [])]
        .filter((h) => h.achievedAt && new Date(h.achievedAt) >= from && new Date(h.achievedAt) < to);
      if (!inside.length) return null;
      const best = inside.sort((a, b) => a.seconds - b.seconds)[0];
      return { distance: r.distance, seconds: best.seconds, achievedAt: best.achievedAt };
    })
    .filter(Boolean)
    .sort((a, b) => a.distance - b.distance);
}

/**
 * Resumen del período para el póster animado (mismos campos que lee
 * RewindTimeline en la app, más `period` y `totals`); null si no hubo salidas
 * con distancia (el póster dibuja recorridos: sin ellos no hay video).
 * input: { period (de periodOf), tz, name, place, runs (TrackingSession),
 *          trainings (TrainingSession), records (RunRecord) }
 */
function buildPeriodSummary({ period, tz = LIMA_TZ, name = '', place = null, runs = [], trainings = [], records = [] }) {
  const list = activities({ runs, trainings });
  const line = timeline(list, period.year, tz, period.start);
  if (!line.length) return null;
  const moving = list.filter((a) => a.kind !== 'gym' && a.km > 0);
  return {
    period: { kind: period.kind, year: period.year, month: period.month, days: period.days, label: period.label },
    year: period.year,
    name,
    place,
    records: recordsIn(records, period.from, period.to),
    totals: {
      activities: moving.length,
      km: round(moving.reduce((s, a) => s + a.km, 0), 1),
      hours: round(moving.reduce((s, a) => s + a.sec, 0) / 3600, 1),
      elevationM: Math.round(moving.reduce((s, a) => s + a.elevation, 0)),
    },
    timeline: line,
  };
}

module.exports = { periodOf, recordsIn, buildPeriodSummary };
