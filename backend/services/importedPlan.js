// Guardar un plan importado sin perder lo anterior. Quien reimporta su plan (o
// pasa a otra versión de la misma carrera) conserva lo que ya marcó, su
// bitácora y las semanas previas que el pegado no trae. `carryProgress` es
// pura; `withProgress` y `saveImportedPlan` hablan con Mongo.
// Ver docs/PANEL.md (Importación unificada).

const mongoose = require('mongoose');
const TrainingPlan = require('../models/TrainingPlan');
const { mergeGymDays } = require('./planImport');
const { rebuildWeeks } = require('./planEdit');
const { freshenPlan } = require('./planSync');

const LAST = '9999-12-31';

/**
 * `gen` (plan recién importado) + lo hecho en `plans` (los planes anteriores
 * del atleta, el activo primero y luego del más nuevo al más viejo).
 * - Un día que ya marcó sigue hecho en el plan nuevo.
 * - Misma carrera (misma fecha): las sesiones de antes del primer día del
 *   pegado se quedan, y también las hechas que el pegado no trae. De los planes
 *   que ya no están activos, solo lo hecho.
 * - Cada plan responde por su periodo: uno viejo solo completa lo anterior.
 * → { gen, carried: sesiones hechas que se conservan, kept: sesiones añadidas }
 */
function carryProgress(gen, plans = [], { today, newId = () => undefined } = {}) {
  // Nadie ha hecho lo de mañana, aunque la IA lo marque.
  const byDate = new Map(gen.sessions.map((s) => {
    const { done, doneKm, ...rest } = s;
    const real = done && s.date <= today;
    return [s.date, { ...rest, _id: newId(), done: !!real, ...(real && doneKm ? { doneKm } : {}) }];
  }));
  const firstNew = gen.startDate;
  const gymDays = [...(gen.gymDays || [])];
  const logs = [];
  let carried = 0;
  let kept = 0;
  let covered = LAST;
  for (const old of plans) {
    const sameRace = old.raceDate === gen.raceDate;
    const inPeriod = (x) => x.date < covered && x.date <= today;
    for (const s of (old.sessions || []).filter(inPeriod)) {
      const now = byDate.get(s.date);
      if (now) {
        if (!s.done || now.done) continue;
        Object.assign(now, { done: true, ...(s.doneKm ? { doneKm: s.doneKm } : {}), ...(s.sessionCode ? { sessionCode: s.sessionCode } : {}) });
        carried++;
      } else if (sameRace && (s.done || (old.active && s.date < firstNew))) {
        byDate.set(s.date, { ...s, _id: newId() });
        if (s.done) carried++;
        kept++;
      }
    }
    if (sameRace && old.active) gymDays.push(...(old.gymDays || []).filter((g) => inPeriod(g) && g.date < firstNew));
    logs.push(...(old.log || []).filter(inPeriod));
    if (old.startDate < covered) covered = old.startDate;
  }
  const out = rebuildWeeks({ ...gen, sessions: [...byDate.values()], weeks: [], gymDays: mergeGymDays(gymDays) });
  out.startDate = out.sessions[0].date;
  const seen = new Set();
  out.log = logs
    .filter((e) => e.date >= out.startDate && e.date <= out.raceDate && !(e.externalId && seen.has(e.externalId)) && seen.add(e.externalId))
    .map(({ _id, planSessionId, ...e }) => {
      const s = byDate.get(e.date);
      return { ...e, ...(planSessionId && s?.done && s._id ? { planSessionId: String(s._id) } : {}) };
    });
  return { gen: out, carried, kept };
}

/**
 * Plan de grupo que el coach vuelve a subir a mitad de temporada: si es para la
 * misma carrera y lo pegado empieza más tarde, se quedan las semanas que ya
 * pasaron. Pura. → { gen, kept }
 */
function keepGroupPast(prev, gen, today) {
  if (!prev?.sessions?.length || prev.raceDate !== gen.raceDate) return { gen, kept: 0 };
  const past = prev.sessions.map((s) => (s.toObject ? s.toObject() : s)).filter((s) => s.date < gen.startDate && s.date < today);
  if (!past.length) return { gen, kept: 0 };
  const out = rebuildWeeks({ ...gen, sessions: [...past, ...gen.sessions], weeks: [] });
  return { gen: { ...out, startDate: out.sessions[0].date }, kept: past.length };
}

/** Lo que se verá en la vista previa sobre los días que ya pasaron. */
function pastSummary(gen, today, { carried = 0, kept = 0 } = {}) {
  const past = gen.sessions.filter((s) => s.date < today);
  return { count: past.length, done: past.filter((s) => s.done).length, carried, kept };
}

/** carryProgress con los planes del usuario: el activo y los de la misma carrera. */
async function withProgress(userId, gen, today) {
  const plans = await TrainingPlan.find({ user: userId, $or: [{ active: true }, { raceDate: gen.raceDate }] })
    .sort({ active: -1, createdAt: -1 }).limit(10).lean();
  return carryProgress(gen, plans, { today, newId: () => new mongoose.Types.ObjectId() });
}

/**
 * Guarda el plan importado como activo. Las carreras que el atleta ya tenga en
 * la app o en Strava marcan solas los días que pasaron, con sus km reales; con
 * `pastDone`, los que queden sin marcar se dan por hechos.
 */
async function saveImportedPlan(user, gen, { tz, today, pastDone = false }) {
  const { gen: full, carried, kept } = await withProgress(user._id, gen, today);
  const plan = await TrainingPlan.create({ ...full, user: user._id, tzOffsetMin: tz, active: true, source: 'imported' });
  await TrainingPlan.updateMany({ user: user._id, active: true, _id: { $ne: plan._id } }, { active: false });
  if (full.startDate <= today) {
    try {
      await freshenPlan(user, plan);
    } catch (e) {
      console.warn('[importedPlan] No se pudo poner al día la bitácora:', e.name);
    }
    if (pastDone) for (const s of plan.sessions) if (s.date < today && !s.done) s.done = true;
    plan.markModified('sessions');
    await plan.save();
  }
  return { plan, carried, kept };
}

module.exports = { carryProgress, keepGroupPast, pastSummary, withProgress, saveImportedPlan };
