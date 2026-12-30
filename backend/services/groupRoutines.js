const RunWorkout = require('../models/RunWorkout');
const { previewRoutineImport, saveRoutineImport } = require('./routineImport');

// Rutinas del plan de un grupo (gimnasio y correr) que el coach sube junto con
// el plan pegando la respuesta de la IA. Se guardan en el grupo y se copian a
// cada atleta que sigue el plan: así «Hoy toca: Pierna» abre una rutina que
// existe en su Gimnasio. Ver docs/PANEL.md.

const MAX_GYM_CSV = 100000;
const MAX_RUNS = 30;

const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** Lo que el coach pegó (parseBundle) → rutinas para guardar en el grupo, o null. */
function routinesFromBundle(parsed) {
  const gymCsv = String(parsed?.gymCsv || '').slice(0, MAX_GYM_CSV);
  const runs = (parsed?.runs || []).filter((r) => r.value).slice(0, MAX_RUNS).map((r) => ({ ...r.value, name: r.name }));
  return gymCsv || runs.length ? { gymCsv, runs, updatedAt: new Date() } : null;
}

/**
 * Copia las rutinas del grupo a un atleta. Reemplaza las suyas con el mismo
 * nombre (conservan su historial). Los pesos del coach no se copian: cada
 * atleta sigue con sus propias cargas. → { gym, runs } (cuántas de cada una).
 */
async function syncGroupRoutines(userId, routines) {
  const out = { gym: 0, runs: 0 };
  if (!routines) return out;
  if (routines.gymCsv) {
    const g = await previewRoutineImport(userId, routines.gymCsv);
    if (!g.error) {
      const rows = g.routines.map((r) => ({ ...r, rows: r.rows.map((x) => ({ ...x, weightKg: null })) }));
      const saved = await saveRoutineImport(userId, rows, { replace: true });
      if (!saved.error) out.gym = saved.created.length;
    }
  }
  for (const r of routines.runs || []) {
    if (!r?.name) continue;
    const { _id: _i, user: _u, createdAt: _c, updatedAt: _up, ...fields } = r;
    const existing = await RunWorkout.findOne({ user: userId, name: new RegExp(`^${escapeRe(r.name)}$`, 'i') }).select('_id').lean();
    if (existing) await RunWorkout.updateOne({ _id: existing._id, user: userId }, { $set: fields });
    else await RunWorkout.create({ ...fields, user: userId });
    out.runs += 1;
  }
  return out;
}

/** Resumen para la vista previa y el panel: nombres de las rutinas. */
function routinesSummary(routines, gymPreview = null) {
  if (!routines) return null;
  return {
    gym: gymPreview ? gymPreview.routines.map((r) => ({ name: r.name, count: r.rows.length })) : [],
    runs: (routines.runs || []).map((r) => r.name),
  };
}

module.exports = { routinesFromBundle, syncGroupRoutines, routinesSummary };
