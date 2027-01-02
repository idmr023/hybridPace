const { localDateStr } = require('./planGenerator');
const { mondayOf, addDays } = require('./weeklyCoach');
const { plannedFor, sessionOf } = require('./coachCompanion');
const { routinesFor } = require('./dayRoutines');

// Calendario de la semana: junta en siete días todo lo que entrenó el usuario
// (gimnasio, carreras de la app, Strava / .gpx / manual y bitácora del plan) y
// lo que le toca según el plan o su semana tipo. Lógica pura, sin Mongo.

const FOOT = new Set(['run', 'trail']);
const SAME_START_MS = 15 * 60000;
const DEFAULT_TITLE = { run: 'Carrera', trail: 'Trail', ride: 'Bici', swim: 'Natación', walk: 'Caminata', hike: 'Senderismo', other: 'Entrenamiento' };

const round2 = (n) => Math.round(n * 100) / 100;
const family = (sport) => (FOOT.has(sport) ? 'foot' : sport);
const similarKm = (a, b) => Math.min(a, b) >= 0.8 * Math.max(a, b);

/** Misma actividad registrada dos veces (p. ej. en la app y en Strava). */
function sameActivity(a, b) {
  return family(a.kind) === family(b.kind)
    && Math.abs(new Date(a.at) - new Date(b.at)) <= SAME_START_MS
    && similarKm(a.km, b.km);
}

function fromWorkout(w) {
  return {
    kind: 'gym',
    title: w.routineName || 'Gimnasio',
    at: w.date,
    km: 0,
    durationSec: w.duration || 0,
    ref: { type: 'workout', id: String(w._id) },
    exercises: (w.exercises || []).map((e) => ({
      name: e.exerciseName || 'Ejercicio',
      sets: e.setsCompleted || 0,
      reps: e.repsCompleted || '',
      weightKg: e.weightKg || 0,
    })),
  };
}

function fromRun(r) {
  const kind = r.sport || 'run';
  return {
    kind,
    title: r.title || DEFAULT_TITLE[kind],
    at: r.startedAt,
    km: round2(r.totalDistance),
    // avgPace es min/km: evita contar la espera de una sala cerrada sola.
    durationSec: r.avgPace ? Math.round(r.avgPace * r.totalDistance * 60) : 0,
    ref: { type: 'run', id: r.code },
    session: r,
  };
}

function fromTraining(t) {
  const kind = t.sport || 'run';
  return {
    kind,
    title: t.title || DEFAULT_TITLE[kind],
    at: t.startDate,
    km: round2((t.distance || 0) / 1000),
    durationSec: t.movingTime || t.elapsedTime || 0,
    ref: { type: 'training', id: String(t._id) },
  };
}

/**
 * Semana de lunes a domingo.
 * input: { weekStart, today, tz, workouts, runs (TrackingSession), trainings
 *          (TrainingSession), plan, profile }
 * → { weekStart, weekEnd, today, days: [{date, rest, items}], totals }
 * Cada item: { kind, status: 'done' | 'planned' | 'missed', title, km,
 *   durationSec, at, ref, plannedTitle?, session?, routine? }. Lo hecho
 *   reemplaza a lo planeado del mismo tipo ese día. `session` es la sesión del
 *   plan (para abrir su ficha) y `routine`, el nombre de la rutina de gym.
 */
function buildWeek({ weekStart, today, tz = -300, workouts = [], runs = [], trainings = [], plan = null, profile = null, routines = [], runRoutines = [] }) {
  const start = mondayOf(weekStart);
  const days = Array.from({ length: 7 }, (_, i) => ({ date: addDays(start, i), rest: false, items: [] }));
  const byDate = new Map(days.map((d) => [d.date, d]));

  // Orden = prioridad ante duplicados: la carrera de la app abre más detalle.
  const recorded = [];
  for (const item of [
    ...runs.filter((r) => r.totalDistance > 0).map(fromRun),
    ...trainings.map(fromTraining),
  ]) {
    if (!recorded.some((x) => sameActivity(x, item))) recorded.push(item);
  }
  for (const item of [...workouts.map(fromWorkout), ...recorded]) {
    byDate.get(localDateStr(new Date(item.at), tz))?.items.push({ ...item, status: 'done' });
  }

  // Bitácora del plan: solo lo que no está ya como carrera ese día.
  for (const e of plan?.log || []) {
    const day = byDate.get(e.date);
    if (!day || e.source === 'app') continue;
    if (day.items.some((x) => FOOT.has(x.kind) && similarKm(x.km, e.km))) continue;
    day.items.push({
      kind: 'run', status: 'done', title: e.name || 'Carrera', at: null, km: round2(e.km), durationSec: e.durationSec || 0,
      ref: { type: 'plan', id: null },
    });
  }

  const currentWeek = mondayOf(today);
  for (const day of days) {
    day.items.sort((a, b) => (a.at ? new Date(a.at).getTime() : Infinity) - (b.at ? new Date(b.at).getTime() : Infinity));
    const p = plannedFor(day.date, { plan, profile, routines, runRoutines });
    const found = sessionOf(plan, day.date);
    const session = found?.type === 'rest' ? null : found;
    const sessionView = session && {
      _id: session._id ? String(session._id) : undefined, date: session.date, week: session.week, type: session.type, title: session.title,
      description: session.description || '', distanceKm: session.distanceKm || 0, kmEstimated: !!session.kmEstimated, gymRoutine: session.gymRoutine || null,
      done: !!session.done, doneKm: session.doneKm, custom: !!session.custom,
      runRoutines: routinesFor(p, session, runRoutines),
    };
    // La semana tipo describe el presente: no sirve para juzgar semanas pasadas.
    if (!p || (p.source === 'template' && day.date < currentWeek)) continue;
    const pending = day.date < today ? 'missed' : 'planned';
    const add = (kind, title, km, matches, done, extra = {}) => {
      const hit = day.items.find((x) => x.status === 'done' && matches(x));
      if (hit) {
        hit.plannedTitle = title;
        Object.assign(hit, extra);
        return;
      }
      day.items.push({
        kind, status: done ? 'done' : pending, title, km: km || 0, durationSec: 0, at: null,
        ref: { type: kind === 'gym' ? 'gym' : 'plan', id: null }, ...extra,
        // Solo lo planificado: los km de una carrera hecha sí son reales.
        ...(kind === 'run' && p.kmEstimated ? { kmEstimated: true } : {}),
      });
    };
    if (p.kind === 'run') add('run', p.title, p.km, (x) => FOOT.has(x.kind), p.done, sessionView ? { session: sessionView } : {});
    if (p.kind === 'cross') add('cross', p.title, 0, (x) => x.kind !== 'gym' && !FOOT.has(x.kind), false);
    if (p.kind === 'gym') add('gym', p.title, 0, (x) => x.kind === 'gym', false, p.gym ? { routine: p.gym } : {});
    else if (p.gym) add('gym', p.gym === 'Gimnasio' ? p.gym : `Gym: ${p.gym}`, 0, (x) => x.kind === 'gym', false, { routine: p.gym });
    day.rest = p.kind === 'rest' && day.items.length === 0;
  }

  const all = days.flatMap((d) => d.items);
  const done = all.filter((x) => x.status === 'done');
  return {
    weekStart: start,
    weekEnd: addDays(start, 6),
    today,
    days,
    totals: {
      done: done.length,
      pending: all.filter((x) => x.status === 'planned').length,
      gym: done.filter((x) => x.kind === 'gym').length,
      runKm: round2(done.filter((x) => FOOT.has(x.kind)).reduce((a, x) => a + x.km, 0)),
      minutes: Math.round(done.reduce((a, x) => a + x.durationSec, 0) / 60),
    },
  };
}

module.exports = { buildWeek, sameActivity };
