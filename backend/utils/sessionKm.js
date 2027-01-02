// Km de una sesión del plan cuando no son exactos. Series, cuestas, técnica,
// entrenos por tiempo o contando pasos no traen una distancia cerrada: se
// calcula una aproximada (`kmEstimated: true`, se muestra "≈ 6 km") o, si no
// hay de dónde sacarla, queda en 0 y se muestra sin km. Funciones puras.
// Ver docs/PANEL.md (Importación unificada).

const EASY_PACE = 6.5; // min/km, el mismo ritmo por defecto de runWorkouts.estimate
const STEP_KM = 0.00075; // ~0,75 m por paso
const STEP_SEC = 0.5; // ~120 pasos por minuto
const MIN_KM = 0.1;
const MAX_KM = 100;

const round1 = (n) => Math.round(n * 10) / 10;
const toNum = (s) => parseFloat(String(s).replace(',', '.'));

const N = '(\\d+(?:[.,]\\d+)?)';
const RANGE = `${N}(?:\\s*(?:-|–|—|a|to)\\s*${N})?`;
const APPROX_RE = /[~≈±]|\b(?:aprox\w*|unos|unas|alrededor|circa|cerca de|m[aá]s o menos)\b/i;

const mid = (a, b) => (b == null ? toNum(a) : (toNum(a) + toNum(b)) / 2);

/**
 * Km de un campo: 8 · "8,5 km" · "800 m" → exactos; "8-10 km" (punto medio) y
 * "aprox 8" → aproximados. → { km, approx } o null si no hay una distancia.
 */
function readKm(v) {
  if (v == null || v === '') return null;
  if (typeof v === 'number') return Number.isFinite(v) && v > 0 ? { km: v, approx: false } : null;
  const t = String(v).trim();
  // "2 km + 6x800 + 2 km": es el desglose, no la distancia.
  if (/\d\s*[x×+]|\+\s*\d/i.test(t)) {
    const sum = kmFromText(t);
    return sum > 0 ? { km: sum, approx: true } : null;
  }
  const m = new RegExp(`${RANGE}\\s*(km|k|m|mts|metros)?(?![\\wáéíóúñ])`, 'i').exec(t);
  if (!m) return null;
  // "45 min" o "200 pasos" en el campo de km: no es una distancia.
  if (!m[3] && /^\s*(?:min|h\b|hora|s\b|seg|pasos|['’′"”])/i.test(t.slice(m.index + m[0].length))) return null;
  let km = mid(m[1], m[2]);
  if (/^(m|mts|metros)$/i.test(m[3] || '')) km /= 1000;
  return km > 0 ? { km, approx: m[2] != null || APPROX_RE.test(t) } : null;
}

/** Minutos de un campo: 45 · "45 min" · "40-50" · "1h30" · "1:15" (h:mm) · "90 s" → número o null. */
function readMinutes(v) {
  if (v == null || v === '') return null;
  if (typeof v === 'number') return Number.isFinite(v) && v > 0 ? v : null;
  const t = String(v).trim().toLowerCase();
  let m = /^(\d{1,2}):(\d{2})(?::\d{2})?$/.exec(t);
  if (m) return +m[1] * 60 + +m[2] || null;
  m = /(\d+(?:[.,]\d+)?)\s*h(?:oras?|rs?)?\s*(?:y\s*)?(\d{1,2})?/.exec(t);
  if (m) return toNum(m[1]) * 60 + (m[2] ? +m[2] : 0) || null;
  m = new RegExp(`${RANGE}\\s*(s|seg|segs|segundos|''|"|”)?(?![\\wáéíóúñ])`).exec(t.replace(/\s*(?:min|mins|minutos|')(?![\wáéíóúñ'])/g, ''));
  if (!m) return null;
  const n = mid(m[1], m[2]);
  return (m[3] ? n / 60 : n) || null;
}

const UNIT = "(km|k|metros|mts|m|minutos|mins|min|segundos|segs|seg|s|pasos|''|\"|”|'|’|′)(?![\\wáéíóúñ])";
const REPS_WORD = '(?:series|repeticiones|reps|cuestas|subidas|veces|intervalos|bloques|aceleraciones|progresivos|pasadas|cambios)';
const INTERVAL_RE = new RegExp(`(\\d+)\\s*(?:[x×*]|${REPS_WORD}\\s*(?:de|x|×))\\s*\\(?\\s*${RANGE}\\s*${UNIT.replace(/^\(/, '(?:(').replace(/\(\?!/, ')?(?!')}`, 'i');
const HOURS_RE = /(\d+(?:[.,]\d+)?)\s*h(?:oras?|rs?)?(?![a-záéíóúñ])\s*(?:y\s*)?(\d{1,2})?/i;
const MEASURE_RE = new RegExp(`${RANGE}\\s*${UNIT}`, 'gi');
// El descanso y el ritmo no son distancia del entreno.
const REST_RE = /\(?\b(?:rec|recup\w*|desc|descans\w*|pausas?|rest)\b\.?\s*:?\s*(?:de\s+|entre\s+\w+\s+(?:de\s+)?)?\d+(?:[.,:]\d+)?\s*(?:km|metros|mts|m|minutos|mins|min|segundos|segs|seg|s|''|"|”|'|’|′)?(?![\wáéíóúñ])\)?/gi;
const RACE_PACE_RE = /\b(?:ritmo|pace|paso)\s*(?:de\s+|a\s+)?\d+(?:[.,]\d+)?\s*k(?:m)?\b/gi; // "a ritmo 5K"
const PART_RE = /(?:[uú]ltim|primer|final)\w*\s+\d+(?:[.,]\d+)?\s*(?:km|k|m|min|minutos|'|’)(?![\wáéíóúñ])/gi; // "últimos 2 km fuertes"
const WARM_RE = /calent|enfri|trot|suave|warm|cool|calma/i;
const PACE_RE = /\d{1,2}(?::\d{2}|['’′]\d{2}(?:''|"|”)?)(?:\s*[-–a]\s*\d{1,2}:\d{2})?\s*(?:min)?\s*(?:\/\s*km|por km)?/gi;

/** Cantidad con unidad → km (el tiempo, a ritmo suave). */
function amountKm(n, unit, pace) {
  const u = unit.toLowerCase();
  if (u === 'km' || u === 'k') return n;
  if (/^(m|mts|metros)$/.test(u)) return n / 1000;
  if (/^(min|mins|minutos|'|’|′)$/.test(u)) return n / pace;
  if (u === 'pasos') return n * STEP_KM;
  return n / 60 / pace; // segundos
}

function segmentKm(seg, pace) {
  const iv = INTERVAL_RE.exec(seg);
  if (iv) {
    const n = mid(iv[2], iv[3]);
    // "6x800" sin unidad son metros; "4x8" pueden ser repeticiones de fuerza.
    const unit = iv[4] || (n >= 50 ? 'm' : null);
    if (unit) return +iv[1] * amountKm(n, unit, pace);
    return 0;
  }
  const h = HOURS_RE.exec(seg);
  const all = [...seg.matchAll(MEASURE_RE)].map((m) => ({ n: mid(m[1], m[2]), unit: m[3] }));
  // "Fondo 90 min (15 km)": en un mismo tramo, la distancia manda sobre el tiempo.
  const best = all.find((x) => /^k/i.test(x.unit)) || all.find((x) => /^m(ts|etros)?$/i.test(x.unit));
  if (best) return amountKm(best.n, best.unit, pace);
  if (h) return (toNum(h[1]) * 60 + (h[2] ? +h[2] : 0)) / pace;
  return all.length ? amountKm(all[0].n, all[0].unit, pace) : 0;
}

/**
 * Km aproximados de un entreno escrito: "15 min suave + 6x800 a 4:30 rec 2' +
 * 10 min", "8 cuestas de 100 m", "fartlek 45 min", "3 x 20 pasos". 0 si el
 * texto no dice cuánto.
 */
function kmFromText(text, pace = EASY_PACE) {
  const t = cleanText(text);
  const km = totalKm(t) ?? segments(t).reduce((a, seg) => a + segmentKm(seg, pace), 0);
  return km > 0 && km <= MAX_KM ? km : 0;
}

const THOUSANDS_RE = /(\d)\.(\d{3})(?=\s*(?:pasos|metros|mts|m)(?![\wáéíóúñ]))/gi; // "10.000 pasos", "1.500 m"
const cleanText = (text) => String(text || '').replace(THOUSANDS_RE, '$1$2').replace(REST_RE, ' ').replace(RACE_PACE_RE, ' ').replace(PACE_RE, ' ').replace(PART_RE, ' ');
const segments = (t) => t.split(/\s*[+;·|\n]\s*|,(?!\d)\s*|\s+(?:luego|despu[eé]s|m[aá]s|y)\s+/i);

/** Total que el texto dice claro: "total 9 km", "9 km en total" o "6x800, 8 km". null si no. */
function totalKm(t) {
  const total = new RegExp(`\\btotal(?:es)?\\s*(?:de|:|=)?\\s*${N}\\s*(?:km|k)\\b`, 'i').exec(t)
    || new RegExp(`${N}\\s*(?:km|k)\\s+(?:en\\s+)?total`, 'i').exec(t);
  if (total) return toNum(total[1]);
  if (t.includes('+')) return null;
  const segs = segments(t);
  const series = segs.filter((s) => INTERVAL_RE.test(s));
  const kms = segs.filter((s) => !INTERVAL_RE.test(s) && /\d\s*(?:km|k)(?![\wáéíóúñ])/i.test(s));
  if (!series.length || kms.length !== 1 || WARM_RE.test(kms[0])) return null;
  const km = segmentKm(kms[0], EASY_PACE);
  return km >= series.reduce((a, s) => a + segmentKm(s, EASY_PACE), 0) ? km : null;
}

/** Km exactos dichos en un texto corto ("Fondo 18 km", "6x800, 8 km") o null. */
function exactKmInText(text) {
  const t = cleanText(text);
  if (APPROX_RE.test(t)) return null;
  const total = totalKm(t);
  if (total) return total <= MAX_KM ? total : null;
  const all = [...t.matchAll(MEASURE_RE)];
  if (INTERVAL_RE.test(t) || all.filter((m) => /^k/i.test(m[3])).length !== 1 || t.includes('+')) return null;
  const m = all.find((x) => /^k/i.test(x[3]));
  return m[2] == null && toNum(m[1]) >= MIN_KM && toNum(m[1]) <= MAX_KM ? toNum(m[1]) : null;
}

const STEADY = new Set(['easy', 'long', 'recovery', 'race']);

/**
 * Distancia de una sesión a partir de sus textos (título, celdas, notas), que
 * suelen repetirse: se queda con el que más dice. `titles` puede dar km
 * exactos ("Fondo 18 km"); en series y técnica solo si dice el total.
 * → { km, approx }; km 0 = el texto no lo dice.
 */
function distanceFromTexts(type, titles = [], notes = []) {
  const all = [...titles, ...notes].filter(Boolean);
  const said = all.map((t) => totalKm(cleanText(t))).filter((n) => n > 0 && n <= MAX_KM);
  if (said.length && !all.some((t) => APPROX_RE.test(t))) return { km: Math.max(...said), approx: false };
  if (STEADY.has(type)) {
    const exact = titles.map(exactKmInText).filter((n) => n != null);
    if (exact.length) return { km: Math.max(...exact), approx: false };
  }
  const km = Math.max(0, ...all.map((t) => kmFromText(t)));
  // "Suave con 4 progresivos de 100 m": eso es un detalle, no la distancia del rodaje.
  return { km: STEADY.has(type) && km < 1.5 ? 0 : roundKm(km), approx: true };
}

const RUN_WORDS_RE = /carrera|suave|rodaje|easy|trot|corr(?:er|o|e)\b|running|\bz[1-5]\b|\bpasos\b|skipping|multisalto|escaleras|gradas|subidas|pista/i;
/** ¿El texto habla de correr? (para filas sin km ni tipo claro) */
const soundsLikeRun = (type, text) => (type !== 'easy' && type !== 'gym' && type !== 'rest') || RUN_WORDS_RE.test(String(text || ''));

/** Redondea a 0,1 km (lo muy corto no baja de 0,1). */
const roundKm = (km) => (km > 0 ? Math.max(MIN_KM, round1(km)) : 0);

/**
 * ¿Esta carrera cumple la sesión? Con km exactos, desde el 60 %. Con km
 * aproximados (series, técnica, por pasos…) el GPS no se puede comparar con
 * el plan: vale cualquier carrera registrada ese día.
 */
function coversSession(session, km) {
  if (!session || !(km > 0)) return false;
  return session.kmEstimated ? true : km >= (session.distanceKm || 0) * 0.6;
}

const SAYS_RUN_RE = /\b(?:carrera|rodaje|trot\w*|corr(?:er|o|e|emos)|running|suave|easy|regenerativ\w*|recuperaci[oó]n activa|fondo|z[1-5])(?![\wáéíóúñ])/i;
/**
 * ¿Una sesión sin km es de correr aunque ese día también haya gimnasio? Series,
 * tempo, técnica… siempre; un «suave» solo si el texto lo dice (a veces la IA
 * pone "easy" a un día que es solo de gimnasio).
 */
const runsWithoutKm = (type, text) => (['easy', 'recovery'].includes(type) ? SAYS_RUN_RE.test(String(text || '')) : type !== 'gym' && type !== 'rest');

/** ¿La sesión es de correr? Con km, o sin km cerrados (kmEstimated). */
const hasRunning = (session) => (session?.distanceKm || 0) > 0 || !!session?.kmEstimated;

/** "8 km" · "≈ 5,4 km" · "" (sin distancia que mostrar). */
function kmLabel(session) {
  const km = session?.distanceKm || 0;
  if (!(km > 0)) return '';
  return `${session.kmEstimated ? '≈ ' : ''}${String(round1(km)).replace('.', ',')} km`;
}

module.exports = {
  readKm, readMinutes, kmFromText, distanceFromTexts, soundsLikeRun, roundKm,
  coversSession, hasRunning, runsWithoutKm, kmLabel,
  EASY_PACE, STEP_SEC, MIN_KM, MAX_KM,
};
