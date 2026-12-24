// Formas de los recorridos para el póster animado del Rewind: cada salida se
// reduce a unos pocos puntos centrados en (0, 0) y escalados al círculo de
// radio 1 (norte arriba = y positiva). La app las dibuja todas en el mismo
// círculo. Lógica pura, sin Mongo. Ver docs/REWIND.md.

const SHAPE_POINTS = 40;
const MIN_LENGTH_M = 50;
// Desnivel: la altitud del GPS del celular salta ±10 m, así que se promedia
// con los vecinos (±30 puntos) y solo cuentan subidas de 5 m o más. En una
// carrera real de 37 km bajó de 1.358 m (sin filtro) a ~510 m.
const GAIN_WINDOW = 30;
const GAIN_STEP_M = 5;

const EARTH_M = 6371000;
const rad = (d) => (d * Math.PI) / 180;

/** [[lat, lng], …] → [[x, y], …] en metros desde el primer punto. */
function toMeters(latlngs) {
  const [lat0, lng0] = latlngs[0];
  const k = Math.cos(rad(lat0));
  return latlngs.map(([lat, lng]) => [rad(lng - lng0) * k * EARTH_M, rad(lat - lat0) * EARTH_M]);
}

/** [n] puntos repartidos a la misma distancia a lo largo de [pts]. */
function resample(pts, n) {
  const cum = [0];
  for (let i = 1; i < pts.length; i++) {
    cum.push(cum[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]));
  }
  const total = cum[cum.length - 1];
  const out = [];
  let j = 1;
  for (let i = 0; i < n; i++) {
    const target = (total * i) / (n - 1);
    while (j < pts.length - 1 && cum[j] < target) j++;
    const span = cum[j] - cum[j - 1] || 1;
    const t = Math.min(1, Math.max(0, (target - cum[j - 1]) / span));
    out.push([
      pts[j - 1][0] + (pts[j][0] - pts[j - 1][0]) * t,
      pts[j - 1][1] + (pts[j][1] - pts[j - 1][1]) * t,
    ]);
  }
  return { out, total };
}

/**
 * Forma normalizada de un recorrido ([[lat, lng], …]) o null si es demasiado
 * corto o no tiene puntos válidos.
 */
function normalizeShape(latlngs, n = SHAPE_POINTS) {
  const valid = (latlngs || []).filter(
    (p) => Array.isArray(p) && Number.isFinite(p[0]) && Number.isFinite(p[1]) && Math.abs(p[0]) <= 90 && Math.abs(p[1]) <= 180 && !(p[0] === 0 && p[1] === 0),
  );
  if (valid.length < 2) return null;
  const { out, total } = resample(toMeters(valid), n);
  if (total < MIN_LENGTH_M) return null;
  const xs = out.map((p) => p[0]);
  const ys = out.map((p) => p[1]);
  const cx = (Math.min(...xs) + Math.max(...xs)) / 2;
  const cy = (Math.min(...ys) + Math.max(...ys)) / 2;
  const r = Math.max(...out.map(([x, y]) => Math.hypot(x - cx, y - cy))) || 1;
  return out.map(([x, y]) => [Math.round(((x - cx) / r) * 100) / 100, Math.round(((y - cy) / r) * 100) / 100]);
}

/** Desnivel positivo (m) de una lista de altitudes, sin el ruido del GPS. */
function elevationGain(altitudes) {
  const a = (altitudes || []).filter((x) => Number.isFinite(x) && x !== 0);
  // Media móvil con suma acumulada (las carreras largas tienen decenas de miles de puntos).
  const sum = [0];
  for (const x of a) sum.push(sum[sum.length - 1] + x);
  let gain = 0;
  let base = null;
  for (let i = 0; i < a.length; i++) {
    const lo = Math.max(0, i - GAIN_WINDOW);
    const hi = Math.min(a.length, i + GAIN_WINDOW + 1);
    const v = (sum[hi] - sum[lo]) / (hi - lo);
    if (base === null || v < base) base = v;
    else if (v - base >= GAIN_STEP_M) {
      gain += v - base;
      base = v;
    }
  }
  return Math.round(gain);
}

/** Forma y desnivel de una carrera de la app a partir de sus puntos GPS
 *  (TrackingLocation, en orden). Ignora los fixes de más de 30 m de error. */
function trackingShape(locations) {
  const good = (locations || []).filter((l) => !(l.accuracy > 30));
  return {
    points: normalizeShape(good.map((l) => [l.latitude, l.longitude])) || [],
    gain: elevationGain(good.map((l) => l.altitude)),
  };
}

module.exports = { SHAPE_POINTS, normalizeShape, elevationGain, trackingShape };
