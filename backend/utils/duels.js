// Reglas de los duelos de repeticiones (funciones puras; las usan
// routes/duels.js y los tests). Ver docs/DUELS.md.

const SET_MS = 60000; // la serie dura 60 s
const ASYNC_OPEN_MS = 24 * 3600000; // el reto queda abierto 24 h
const ASYNC_PLAY_MS = 15 * 60000; // quien acepta tiene 15 min para hacer su serie
const LIVE_WAIT_MS = 45000; // buscando rival en vivo
const LIVE_COUNTDOWN_MS = 10000; // cuenta atrás común
const LIVE_GRACE_MS = 90000; // margen para enviar la serie al terminar
const MAX_OPEN = 3;

// max: tope creíble en 60 s; minGapMs: lo mínimo entre dos repeticiones.
const EXERCISES = [
  { key: 'pushups', label: 'Flexiones', emoji: '💪', max: 80, minGapMs: 450 },
  { key: 'squats', label: 'Sentadillas', emoji: '🦵', max: 90, minGapMs: 450 },
  { key: 'situps', label: 'Abdominales', emoji: '🔥', max: 80, minGapMs: 500 },
  { key: 'jumping_jacks', label: 'Saltos de tijera', emoji: '⭐', max: 150, minGapMs: 250 },
];
const EXERCISE = Object.fromEntries(EXERCISES.map((e) => [e.key, e]));

/**
 * Valida una serie: solo cuentan las repeticiones que contó la cámara, con el
 * instante de cada una (ms desde el inicio). → {reps} | {error}
 */
function validateSet(exercise, set) {
  const ex = EXERCISE[exercise];
  if (!ex) return { error: 'Ejercicio no válido' };
  if (!set || set.verified !== true) return { error: 'Solo cuentan las repeticiones contadas con la cámara' };
  const reps = Number(set.reps);
  if (!Number.isInteger(reps) || reps < 0) return { error: 'Repeticiones no válidas' };
  if (reps > ex.max) return { error: `Más de ${ex.max} ${ex.label.toLowerCase()} en un minuto no es creíble` };
  const times = Array.isArray(set.repTimes) ? set.repTimes.map(Number) : [];
  if (times.length !== reps) return { error: 'La serie no coincide con lo que contó la cámara' };
  let prev = -Infinity;
  for (const t of times) {
    if (!Number.isFinite(t) || t < 0 || t > SET_MS + 1000) return { error: 'Una repetición quedó fuera del minuto' };
    if (t - prev < ex.minGapMs) return { error: 'Repeticiones demasiado seguidas: la cámara no las ve completas' };
    prev = t;
  }
  return { reps };
}

/** Puntos en juego según el nivel: una parte del tramo del nivel. */
function stake(level) {
  const span = 1000 * ((level || 0) + 1);
  return Math.max(20, Math.round(span * 0.05));
}

/** Gana quien hizo más; igual = empate. Si alguien no jugó, cuenta 0. */
function outcome(cReps, rReps) {
  const c = cReps ?? 0, r = rReps ?? 0;
  if (c === r) return 'draw';
  return c > r ? 'challenger' : 'rival';
}

/** Puntos para cada lado: el ganador suma lo de su nivel y el perdedor resta lo del suyo. */
function pointsFor(winner, cLevel, rLevel) {
  if (winner === 'challenger') return { challenger: stake(cLevel), rival: -stake(rLevel) };
  if (winner === 'rival') return { challenger: -stake(cLevel), rival: stake(rLevel) };
  return { challenger: 0, rival: 0 };
}

/**
 * Cómo queda un duelo con el paso del tiempo (vencimientos). Devuelve el
 * cambio que hay que aplicar o null. Puro: no toca la base.
 */
function lapse(d, now = new Date()) {
  const t = now.getTime();
  if (d.status === 'open' && d.expiresAt && t > new Date(d.expiresAt).getTime()) return { status: 'expired' };
  if (d.status === 'accepted' && d.playBy && t > new Date(d.playBy).getTime()) {
    return { status: 'done', winner: outcome(d.challenger.reps, null), settle: true }; // el rival no jugó
  }
  if (d.status === 'waiting' && t - new Date(d.createdAt).getTime() > LIVE_WAIT_MS) return { status: 'expired' };
  if (d.status === 'ready' && d.startAt && t > new Date(d.startAt).getTime() + SET_MS + LIVE_GRACE_MS) {
    const c = d.challenger.reps, r = d.rival?.reps;
    if (c == null && r == null) return { status: 'expired' };
    return { status: 'done', winner: outcome(c, r), settle: true };
  }
  return null;
}

module.exports = {
  SET_MS, ASYNC_OPEN_MS, ASYNC_PLAY_MS, LIVE_WAIT_MS, LIVE_COUNTDOWN_MS, LIVE_GRACE_MS, MAX_OPEN,
  EXERCISES, EXERCISE, validateSet, stake, outcome, pointsFor, lapse,
};
