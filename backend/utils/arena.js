// Retos entre amigos (fase 2) y pruebas personales con niveles (fase 3).
// Funciones puras: las usan routes/arena.js, leagueService y los tests.
// Ver docs/FRIENDS.md.

// ───── Tipos de reto ─────
// mode: add = cada registro suma | daily = el total del día (pasos del
// podómetro: se guarda el mayor) | check = un "hoy entrené" por día.
// step = cuánto suman los botones rápidos; max = tope por registro; dayMax = tope diario.
const TYPES = [
  { key: 'steps', label: 'Pasos', unit: 'pasos', emoji: '👟', mode: 'daily', max: 100000, dayMax: 100000, quick: [], decimals: 0 },
  { key: 'km', label: 'Kilómetros', unit: 'km', emoji: '🏃', mode: 'add', max: 100, dayMax: 150, quick: [1, 5, 10], decimals: 2 },
  { key: 'pushups', label: 'Flexiones', unit: 'flexiones', emoji: '💪', mode: 'add', max: 500, dayMax: 2000, quick: [10, 20, 50], decimals: 0 },
  { key: 'squats', label: 'Sentadillas', unit: 'sentadillas', emoji: '🦵', mode: 'add', max: 1000, dayMax: 3000, quick: [10, 25, 50], decimals: 0 },
  { key: 'situps', label: 'Abdominales', unit: 'abdominales', emoji: '🔥', mode: 'add', max: 1000, dayMax: 3000, quick: [10, 25, 50], decimals: 0 },
  { key: 'burpees', label: 'Burpees', unit: 'burpees', emoji: '⚡', mode: 'add', max: 500, dayMax: 1500, quick: [5, 10, 20], decimals: 0 },
  { key: 'pullups', label: 'Dominadas', unit: 'dominadas', emoji: '🧗', mode: 'add', max: 200, dayMax: 800, quick: [3, 5, 10], decimals: 0 },
  { key: 'lunges', label: 'Zancadas', unit: 'zancadas', emoji: '🚶', mode: 'add', max: 1000, dayMax: 3000, quick: [10, 20, 40], decimals: 0 },
  { key: 'plank', label: 'Plancha', unit: 'min', emoji: '🧱', mode: 'add', max: 30, dayMax: 120, quick: [0.5, 1, 2], decimals: 1 },
  { key: 'active_days', label: 'Días activos', unit: 'días', emoji: '📅', mode: 'check', max: 1, dayMax: 1, quick: [], decimals: 0 },
];
const TYPE = Object.fromEntries(TYPES.map((t) => [t.key, t]));
const DURATIONS = [1, 3, 7, 14, 30];
const MAX_GROUP = 20;
const MAX_INVITES = 19;
const DAY_MS = 86400000;

/** "AAAA-MM-DD" local con el desfase en minutos (Lima = -300). */
function localDay(date, tzOffsetMin = -300) {
  return new Date(new Date(date).getTime() + tzOffsetMin * 60000).toISOString().slice(0, 10);
}

/** Desfase del cliente acotado (−14 h a +14 h); Lima por defecto. */
function tzOf(v) {
  const n = Number(v);
  return Number.isFinite(n) && Math.abs(n) <= 840 ? Math.round(n) : -300;
}

/** Valida la creación. → {value} | {error} */
function validateCreate(b = {}) {
  const t = TYPE[b.type];
  if (!t) return { error: 'Elige un tipo de reto' };
  const mode = b.mode === 'group' ? 'group' : 'duel';
  const durationDays = Number(b.durationDays);
  if (!DURATIONS.includes(durationDays)) return { error: `La duración debe ser ${DURATIONS.join(', ')} días` };
  const title = String(b.title ?? '').trim().slice(0, 40);
  const invite = Array.isArray(b.invite) ? [...new Set(b.invite.map(String))] : [];
  const maxInv = mode === 'duel' ? 1 : MAX_INVITES;
  if (invite.length > maxInv) return { error: mode === 'duel' ? 'Un 1 vs 1 es con una sola persona' : `Máximo ${MAX_GROUP} personas` };
  return { value: { type: t.key, mode, durationDays, title, invite } };
}

/** Cupo del reto. */
const capacity = (c) => (c.mode === 'group' ? MAX_GROUP : 2);

/** ¿`userId` participa? */
const isIn = (c, userId) => (c.participants || []).some((p) => String(p.user?._id || p.user) === String(userId));

/** Estado por fechas: active | finished. */
const statusOf = (c, now = new Date()) => (new Date(c.endDate) <= now ? 'finished' : 'active');

/**
 * Normaliza un registro. `amount` según el tipo (check siempre 1).
 * → {amount} | {error}
 */
function validateAmount(type, raw) {
  const t = TYPE[type];
  if (!t) return { error: 'Tipo inválido' };
  if (t.mode === 'check') return { amount: 1 };
  const n = Number(String(raw ?? '').replace(',', '.'));
  if (!Number.isFinite(n) || n <= 0) return { error: `Escribe cuántos ${t.unit}` };
  const f = 10 ** t.decimals;
  const amount = Math.round(n * f) / f;
  if (amount <= 0) return { error: `Escribe cuántos ${t.unit}` };
  if (amount > t.max) return { error: `Máximo ${t.max} ${t.unit} por registro` };
  return { amount };
}

/**
 * Cuánto se guarda dado lo que ya hay hoy (`dayTotal`). add: recorta al tope
 * diario; daily: es el total del día (solo si sube); check: 1 si aún no.
 * → {amount, replace?} | {error}
 */
function applyDayCap(type, amount, dayTotal = 0) {
  const t = TYPE[type];
  if (t.mode === 'check') return dayTotal >= 1 ? { error: 'Hoy ya lo marcaste' } : { amount: 1 };
  if (t.mode === 'daily') {
    const v = Math.min(amount, t.dayMax);
    return v <= dayTotal ? { error: `Hoy ya tienes ${dayTotal} ${t.unit}` } : { amount: v, replace: true };
  }
  const room = Math.round((t.dayMax - dayTotal) * 100) / 100;
  if (room <= 0) return { error: `Tope de ${t.dayMax} ${t.unit} por día` };
  return { amount: Math.min(amount, room) };
}

/**
 * Ranking: participantes con su total, ordenados (empate: quien llegó
 * antes). logs: [{user, amount}]. → [{user, total, rank}]
 */
function leaderboard(participants, logs) {
  const totals = new Map();
  for (const l of logs) totals.set(String(l.user), (totals.get(String(l.user)) || 0) + l.amount);
  const rows = participants.map((p) => {
    const id = String(p.user?._id || p.user);
    return { user: p.user, joinedAt: p.joinedAt, total: Math.round((totals.get(id) || 0) * 100) / 100 };
  });
  rows.sort((a, b) => b.total - a.total || new Date(a.joinedAt) - new Date(b.joinedAt));
  let rank = 0;
  let prev = null;
  rows.forEach((r, i) => {
    if (r.total !== prev) rank = i + 1;
    prev = r.total;
    r.rank = rank;
  });
  return rows;
}

/** Ganadores al terminar: los primeros si sumaron algo (empate = varios). */
function winnersOf(rows) {
  if (!rows.length || !(rows[0].total > 0)) return [];
  return rows.filter((r) => r.rank === 1).map((r) => r.user?._id || r.user);
}

// ───── Pruebas personales (fase 3) ─────
// Umbrales para Plata, Oro, Platino, Diamante y Leyenda; por debajo del
// primero es Bronce. Valores para adultos sin distinguir sexo ni edad: una
// guía para ir subiendo, no una evaluación médica.
const TIERS = [
  { index: 0, key: 'bronce', name: 'Bronce', color: '#CD7F32' },
  { index: 1, key: 'plata', name: 'Plata', color: '#C0C8D4' },
  { index: 2, key: 'oro', name: 'Oro', color: '#F59E0B' },
  { index: 3, key: 'platino', name: 'Platino', color: '#5EEAD4' },
  { index: 4, key: 'diamante', name: 'Diamante', color: '#60A5FA' },
  { index: 5, key: 'leyenda', name: 'Leyenda', color: '#A855F7' },
];
// kind: reps60 = repeticiones en 1 minuto (cuenta atrás + contador) |
// hold = aguantar el máximo (cronómetro, en segundos) | max = máximo seguidas.
const TESTS = [
  { key: 'pushups_1min', label: 'Flexiones en 1 minuto', unit: 'flexiones', emoji: '💪', kind: 'reps60', thresholds: [15, 25, 35, 45, 60], max: 150 },
  { key: 'squats_1min', label: 'Sentadillas en 1 minuto', unit: 'sentadillas', emoji: '🦵', kind: 'reps60', thresholds: [20, 30, 40, 50, 65], max: 150 },
  { key: 'situps_1min', label: 'Abdominales en 1 minuto', unit: 'abdominales', emoji: '🔥', kind: 'reps60', thresholds: [15, 25, 35, 45, 55], max: 150 },
  { key: 'burpees_1min', label: 'Burpees en 1 minuto', unit: 'burpees', emoji: '⚡', kind: 'reps60', thresholds: [8, 12, 17, 22, 28], max: 80 },
  { key: 'jumping_jacks_1min', label: 'Jumping jacks en 1 minuto', unit: 'saltos', emoji: '⭐', kind: 'reps60', thresholds: [30, 45, 60, 75, 90], max: 200 },
  { key: 'plank_hold', label: 'Plancha máxima', unit: 's', emoji: '🧱', kind: 'hold', thresholds: [45, 90, 150, 240, 360], max: 3600 },
  { key: 'wall_sit_hold', label: 'Sentadilla en pared', unit: 's', emoji: '🧊', kind: 'hold', thresholds: [30, 60, 100, 150, 240], max: 3600 },
  { key: 'pullups_max', label: 'Dominadas seguidas', unit: 'dominadas', emoji: '🧗', kind: 'max', thresholds: [3, 7, 12, 17, 25], max: 100 },
];
const TEST = Object.fromEntries(TESTS.map((t) => [t.key, t]));

/** Nivel (0–5) de un valor en una prueba. */
function tierIndex(testKey, value) {
  const t = TEST[testKey];
  if (!t || !(value > 0)) return 0;
  return t.thresholds.filter((x) => value >= x).length;
}

/**
 * Progreso hacia el siguiente nivel. → {tier, next, toNext, pct}
 * (`next` null en Leyenda). pct 0–100 dentro del tramo actual.
 */
function tierProgress(testKey, value) {
  const t = TEST[testKey];
  const i = tierIndex(testKey, value);
  if (!t || i >= TIERS.length - 1) return { tier: TIERS[i], next: null, toNext: 0, pct: 100 };
  const lo = i === 0 ? 0 : t.thresholds[i - 1];
  const hi = t.thresholds[i];
  const v = Math.max(0, value || 0);
  return { tier: TIERS[i], next: TIERS[i + 1], toNext: Math.max(0, hi - v), pct: Math.max(0, Math.min(100, Math.round(((v - lo) / (hi - lo)) * 100))) };
}

/** Valida un intento. → {value} | {error} */
function validateAttempt(testKey, raw) {
  const t = TEST[testKey];
  if (!t) return { error: 'Prueba no encontrada' };
  const n = Math.round(Number(raw));
  if (!Number.isFinite(n) || n <= 0) return { error: `Escribe cuántos ${t.unit}` };
  if (n > t.max) return { error: `Máximo ${t.max} ${t.unit}` };
  return { value: n };
}

/** Nivel general: promedio de los niveles de las pruebas hechas (redondeado abajo). */
function overallTier(bests) {
  const done = Object.entries(bests).filter(([, v]) => v > 0);
  if (!done.length) return null;
  const avg = done.reduce((a, [k, v]) => a + tierIndex(k, v), 0) / done.length;
  return TIERS[Math.floor(avg)];
}

module.exports = {
  TYPES, TYPE, DURATIONS, MAX_GROUP, MAX_INVITES, DAY_MS, TIERS, TESTS, TEST,
  localDay, tzOf, validateCreate, capacity, isIn, statusOf, validateAmount, applyDayCap, leaderboard, winnersOf,
  tierIndex, tierProgress, validateAttempt, overallTier,
};
