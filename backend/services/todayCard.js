// La tarjeta «Hoy te toca» de Inicio: completa lo que ya sabe el coach
// (coachCompanion) con lo que hace falta para actuar con un toque. Funciones
// puras. Ver docs/INICIO.md.

const { addDays } = require('./weeklyCoach');
const { plannedFor, sessionOf } = require('./coachCompanion');
const { routinesFor } = require('./dayRoutines');

const NEXT_DAYS = 7;
const SLOW = new Set(['easy', 'long', 'recovery', 'technique']);

/** '7:30' → 7.5 (minutos por km), o null. */
function toMinutes(pace) {
  const m = /^(\d{1,2}):([0-5]\d)$/.exec(String(pace || '').trim());
  return m ? Number(m[1]) + Number(m[2]) / 60 : null;
}

function rangeMean(range) {
  const v = (Array.isArray(range) ? range : []).map(toMinutes).filter(Boolean);
  return v.length ? v.reduce((a, b) => a + b, 0) / v.length : null;
}

/** Ritmo habitual según las últimas carreras de la bitácora (mediana de 5), o null. */
function usualPace(plan) {
  const paces = (plan?.log || [])
    .filter((e) => e.km >= 1 && e.durationSec > 0)
    .sort((a, b) => (a.date < b.date ? 1 : -1))
    .slice(0, 5)
    .map((e) => e.durationSec / 60 / e.km)
    .filter((p) => p >= 2.5 && p <= 15)
    .sort((a, b) => a - b);
  return paces.length ? paces[Math.floor(paces.length / 2)] : null;
}

/** Cuánto dura más o menos lo de hoy, de 5 en 5 minutos. null si no hay con qué saberlo. */
function plannedMinutes(planned, { plan, profile }) {
  if (planned?.kind !== 'run' || !(planned.km > 0) || planned.kmEstimated) return null;
  const p = profile?.paces || {};
  const own = SLOW.has(planned.type) ? rangeMean(p.easy)
    : planned.type === 'tempo' ? rangeMean(p.tempo)
      : planned.type === 'race' ? rangeMean(p.marathon) : null;
  const pace = own || usualPace(plan);
  return pace ? Math.max(5, Math.round((planned.km * pace) / 5) * 5) : null;
}

/**
 * Mañana, si lo de hoy se puede pasar: plan propio (el de un grupo lo mueve el
 * coach), sin hacer, que no sea la carrera, y mañana libre y antes de ella.
 * Con mañana ocupado no se ofrece: lo perdido no se acumula.
 */
function moveTarget(today, { plan, profile, routines, runRoutines }) {
  const s = sessionOf(plan, today);
  if (!s || plan.group || s.done || s.type === 'race') return null;
  const tomorrow = addDays(today, 1);
  if (sessionOf(plan, tomorrow) || tomorrow >= plan.raceDate) return null;
  return plannedFor(tomorrow, { plan, profile, routines, runRoutines })?.kind === 'rest' ? tomorrow : null;
}

/** El siguiente entreno después de hoy (hasta 7 días), o null. */
function nextTraining(today, ctx) {
  for (let i = 1; i <= NEXT_DAYS; i++) {
    const date = addDays(today, i);
    const p = plannedFor(date, ctx);
    if (p && p.kind !== 'rest') return { date, ...p };
  }
  return null;
}

/** input: el mismo de companionState. */
function todayCard(input) {
  const { today, plan, profile, routines = [], runRoutines = [], todayGym = false, todayCheck } = input;
  const ctx = { plan, profile, routines, runRoutines };
  const planned = plannedFor(today, ctx);
  return {
    sessionId: planned?.source === 'plan' && planned.kind === 'run' ? String(sessionOf(plan, today)?._id || '') || null : null,
    minutes: plannedMinutes(planned, ctx),
    moveTo: moveTarget(today, ctx),
    gymDone: !!todayGym,
    status: todayCheck?.status || null,
    next: nextTraining(today, ctx),
    // Los ejercicios de técnica (o las series) de hoy, para verlos desde la tarjeta.
    runRoutines: routinesFor(planned, sessionOf(plan, today), runRoutines),
  };
}

/**
 * La sesión del plan que hay que marcar como hecha cuando alguien dice «ya lo
 * hice» y no hay ninguna carrera grabada hoy (si la hay, ya se marcó sola, o
 * no llegó a cubrirla). null si no toca marcar nada.
 */
function sessionToMark(input, answer) {
  if (answer.status !== 'done' || (input.todayRuns || []).length) return null;
  const s = sessionOf(input.plan, input.today);
  const planned = plannedFor(input.today, input);
  return s && !s.done && planned?.kind === 'run' && planned.source === 'plan' ? s : null;
}

module.exports = { todayCard, sessionToMark, plannedMinutes, moveTarget, nextTraining, usualPace };
