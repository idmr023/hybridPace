const express = require('express');
const auth = require('../middleware/auth');
const TrainingPlan = require('../models/TrainingPlan');
const RunWorkout = require('../models/RunWorkout');
const NutritionPlan = require('../models/NutritionPlan');
const { buildPrompt, parseBundle, planFromBundle, summaryOf } = require('../services/bundleImport');
const { withProgress, pastSummary, saveImportedPlan } = require('../services/importedPlan');
const { previewRoutineImport, saveRoutineImport } = require('../services/routineImport');
const { summarize } = require('../services/runWorkouts');
const { routineView } = require('../services/dayRoutines');
const { localDateStr } = require('../services/planGenerator');
const { KIND_LABEL } = require('../utils/nutritionStats');

// Importación unificada (fase 4): un solo pegado con plan de carrera +
// rutinas de gimnasio + rutinas de correr + plan de comidas, que se separa solo.
// Ver services/bundleImport.js y docs/PANEL.md.

const router = express.Router();

const KIND_ORDER = ['rest', 'easy', 'hard', 'long', 'carbLoad', 'race'];

/** Resumen del plan de comidas para la vista previa. */
function nutritionPreview(n, replaces) {
  const kinds = KIND_ORDER.filter((k) => n.days[k]?.length);
  return {
    kinds: kinds.map((k) => ({ kind: k, label: KIND_LABEL[k], meals: n.days[k].length, sample: n.days[k].slice(0, 3).map((m) => m.text) })),
    meals: kinds.reduce((s, k) => s + n.days[k].length, 0),
    gel: n.gel,
    notes: n.notes,
    replaces: !!replaces,
  };
}

function tzOf(v) {
  const tz = parseInt(v, 10);
  return Number.isFinite(tz) && Math.abs(tz) <= 14 * 60 ? tz : -300;
}

// GET /api/import/prompt?only=plan|gym|runs|nutrition|group&tz → { prompt }
router.get('/prompt', auth, (req, res) => {
  const only = ['plan', 'gym', 'runs', 'nutrition', 'group'].includes(req.query.only) ? req.query.only : null;
  res.json({ prompt: buildPrompt({ only, today: localDateStr(new Date(), tzOf(req.query.tz)) }) });
});

/**
 * POST /api/import
 * { text, preview?, include?: {plan, gym, runs, nutrition}, onExisting?: 'replace'|'copy',
 *   raceName?, raceDate?, goalKm?, tzOffsetMin?, pastDone? }
 * preview → lo que se encontró de cada parte (+ `currentPlan` si ya hay uno
 * activo y `plan.past` = los días que ya pasaron); si no, guarda las partes
 * incluidas: el plan pasa a ser el activo y conserva lo que ya hizo (ver
 * services/importedPlan.js; `pastDone` da por hechos los días pasados sin
 * marcar), las rutinas se crean y el plan de comidas reemplaza al anterior.
 * Nombre repetido: con `onExisting: 'replace'` se reemplaza la rutina existente
 * (mismo _id, conserva su historial); si no, "(2)" en gimnasio y se omite en
 * correr.
 */
router.post('/', auth, async (req, res) => {
  try {
    const text = String(req.body?.text || '');
    if (!text.trim()) return res.status(400).json({ error: 'Pega primero la respuesta de tu IA' });
    if (text.length > 200000) return res.status(413).json({ error: 'El texto es demasiado grande (máx. 200 KB)' });
    const tz = tzOf(req.body?.tzOffsetMin);
    const today = localDateStr(new Date(), tz);
    const parsed = parseBundle(text, { today });
    if (parsed.empty) {
      return res.status(400).json({ error: parsed.error || 'No reconocí el formato. Copia el prompt, pégalo en tu IA junto con tu entrenamiento y pega aquí lo que te responda.' });
    }
    const inc = req.body?.include || {};
    const want = (k) => inc[k] !== false;

    const plan = parsed.plan ? planFromBundle(parsed.plan, req.body || {}) : null;
    const gym = parsed.gymCsv ? await previewRoutineImport(req.user._id, parsed.gymCsv, { defaultUnit: req.body?.defaultUnit === 'lb' ? 'lb' : 'kg' }) : null;
    const replace = req.body?.onExisting === 'replace';
    const myRuns = await RunWorkout.find({ user: req.user._id }).select('name').lean();
    const existingRuns = new Set(myRuns.map((w) => w.name.toLowerCase()));
    const runIdByName = new Map(myRuns.map((w) => [w.name.toLowerCase(), w._id]));
    const runs = parsed.runs.map((r) => (r.value
      ? { name: r.name, type: r.value.type, summary: summarize(r.value.steps), drills: routineView(r.value).drills, exists: existingRuns.has(r.name.toLowerCase()), ...(r.estimated ? { estimated: true } : {}) }
      : { name: r.name, error: r.error }));

    if (req.body?.preview) {
      if (plan?.gen) {
        const full = await withProgress(req.user._id, plan.gen, today);
        plan.summary = { ...plan.summary, ...summaryOf(full.gen), past: pastSummary(full.gen, today, full) };
      }
      const active = plan && !plan.error ? await TrainingPlan.findOne({ user: req.user._id, active: true }).select('raceName goalKm').lean() : null;
      return res.json({
        format: parsed.format,
        ...(parsed.warning ? { warning: parsed.warning } : {}),
        currentPlan: active ? { name: active.raceName || 'Plan actual', goalKm: active.goalKm || null } : null,
        plan: plan ? (plan.error ? { error: plan.error, skipped: parsed.plan.skipped } : plan.summary) : null,
        gym: gym ? (gym.error ? { error: gym.error } : {
          routines: gym.routines.map((r) => ({ name: r.name, exists: r.exists, count: r.rows.length, matched: r.rows.filter((x) => x.exercise).length, exercises: r.rows.map((x) => x.exercise?.name || x.input).slice(0, 12) })),
          matched: gym.matched,
          total: gym.total,
          csv: parsed.gymCsv,
        }) : null,
        runs,
        nutrition: parsed.nutrition ? nutritionPreview(parsed.nutrition, await NutritionPlan.exists({ user: req.user._id })) : null,
      });
    }

    const out = { plan: null, routines: [], runWorkouts: [], skippedRuns: [], replacedRuns: [], nutrition: null };
    if (want('plan') && plan?.gen) {
      const saved = await saveImportedPlan(req.user, plan.gen, { tz, today, pastDone: req.body?.pastDone === true });
      out.plan = { _id: saved.plan._id, count: saved.plan.sessions.length };
    }
    if (want('gym') && gym && !gym.error) {
      const saved = await saveRoutineImport(req.user._id, gym.routines, { replace });
      if (saved.error) return res.status(400).json({ error: saved.error, ...out });
      out.routines = saved.created;
    }
    if (want('runs')) {
      for (const r of parsed.runs) {
        if (!r.value) continue;
        const key = r.name.toLowerCase();
        if (existingRuns.has(key)) {
          const id = replace ? runIdByName.get(key) : null;
          if (!id) { out.skippedRuns.push(r.name); continue; }
          // Reemplazar: mismo documento, así conserva su historial de ritmos.
          const { user: _u, name: _n, ...fields } = r.value;
          await RunWorkout.updateOne({ _id: id, user: req.user._id }, { $set: fields });
          runIdByName.delete(key);
          out.replacedRuns.push(r.name);
          out.runWorkouts.push({ _id: id, name: r.name, replaced: true });
          continue;
        }
        const w = await RunWorkout.create({ ...r.value, user: req.user._id });
        existingRuns.add(r.name.toLowerCase());
        out.runWorkouts.push({ _id: w._id, name: w.name });
      }
    }
    if (want('nutrition') && parsed.nutrition) {
      const n = parsed.nutrition;
      await NutritionPlan.findOneAndUpdate(
        { user: req.user._id },
        { $set: { days: n.days, gel: n.gel || { name: '', carbsG: null }, notes: n.notes, source: 'imported', coach: null, group: null } },
        { upsert: true },
      );
      out.nutrition = nutritionPreview(n, false);
    }
    if (!out.plan && !out.routines.length && !out.runWorkouts.length && !out.nutrition) {
      return res.status(400).json({ error: 'No había nada nuevo que guardar', ...out });
    }
    res.status(201).json({ success: true, ...out });
  } catch (error) {
    res.status(500).json({ error: 'Error al importar' });
  }
});

module.exports = router;
