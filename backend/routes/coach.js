const express = require('express');
const auth = require('../middleware/auth');
const RunnerProfile = require('../models/RunnerProfile');
const WeeklyCheckin = require('../models/WeeklyCheckin');
const { sanitizeProfile, sanitizeCheckin } = require('../utils/runnerProfile');
const { buildSnapshot, defaultWeekStart } = require('../services/coachSnapshot');
const { coachWeek, formatReply, mondayOf, addDays } = require('../services/weeklyCoach');
const DailyCheck = require('../models/DailyCheck');
const TrainingPlan = require('../models/TrainingPlan');
const TrackingSession = require('../models/TrackingSession');
const TrainingSession = require('../models/TrainingSession');
const Workout = require('../models/Workout');
const Routine = require('../models/Routine');
const RunWorkout = require('../models/RunWorkout');
const { estimate } = require('../services/runWorkouts');
const ChatConversation = require('../models/ChatConversation');
const { localDateStr } = require('../services/planGenerator');
const { editRange } = require('../services/planEdit');
const { buildWeek } = require('../services/weekCalendar');
const { companionState, replyToDaily, plannedFor, answerSummary, sanitizeAnswer, upcomingDays } = require('../services/coachCompanion');
const { todayCard, sessionToMark } = require('../services/todayCard');

// Coach de maratón: perfil del corredor + check-in del domingo + veredicto
// semanal (seguir / mantener / bajar / parar / no entrenar) + bitácora del
// running (historial de check-ins). Ver docs/RUNNING_COACH.md.

const router = express.Router();
const DATE = /^\d{4}-\d{2}-\d{2}$/;

function tzOf(v) {
  const tz = parseInt(v, 10);
  return Number.isFinite(tz) && Math.abs(tz) <= 14 * 60 ? tz : -300;
}
const firstName = (u) => String(u?.displayName || u?.username || '').trim().split(/\s+/)[0] || null;

// ───── Perfil ─────

router.get('/profile', auth, async (req, res) => {
  try {
    const profile = await RunnerProfile.findOne({ user: req.user._id }).lean();
    res.json({ success: true, profile });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// PUT /api/coach/profile → reemplaza el perfil completo (la app manda todo).
router.put('/profile', auth, async (req, res) => {
  try {
    const data = sanitizeProfile(req.body || {});
    if (data.easyHrMin && data.easyHrMax && data.easyHrMin > data.easyHrMax) {
      return res.status(400).json({ error: 'La FC suave mínima no puede ser mayor que la máxima' });
    }
    const profile = await RunnerProfile.findOneAndReplace(
      { user: req.user._id },
      { user: req.user._id, ...data },
      { upsert: true, new: true, runValidators: true }
    ).lean();
    res.json({ success: true, profile });
  } catch (error) {
    if (error.name === 'ValidationError') return res.status(400).json({ error: error.message });
    res.status(500).json({ error: error.message });
  }
});

// ───── Check-in semanal ─────

async function evaluate(req, weekStart, checkin) {
  const tz = tzOf(req.query.tz ?? req.body?.tzOffsetMin);
  const runner = await RunnerProfile.findOne({ user: req.user._id }).lean();
  const snapshot = await buildSnapshot(req.user._id, { weekStart, tz, runner });
  const decision = coachWeek({ ...snapshot, checkin: checkin || {}, profile: runner || {} });
  const reply = formatReply(decision, { name: firstName(req.user) });
  return { snapshot, decision, reply, runner };
}

// GET /api/coach/weekly?week=YYYY-MM-DD&tz=-300 → datos automáticos + check-in guardado + veredicto
router.get('/weekly', auth, async (req, res) => {
  try {
    const tz = tzOf(req.query.tz);
    const weekStart = DATE.test(String(req.query.week || '')) ? mondayOf(req.query.week) : defaultWeekStart(new Date(), tz);
    const saved = await WeeklyCheckin.findOne({ user: req.user._id, weekStart }).lean();
    const { snapshot, decision, reply, runner } = await evaluate(req, weekStart, saved);
    res.json({ success: true, weekStart, snapshot, checkin: saved, decision, reply, hasProfile: !!runner });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/coach/weekly { weekStart, pains, sleepAvg, sick, nextEvents, notes, tzOffsetMin }
router.post('/weekly', auth, async (req, res) => {
  try {
    const tz = tzOf(req.body?.tzOffsetMin);
    const weekStart = DATE.test(String(req.body?.weekStart || '')) ? mondayOf(req.body.weekStart) : defaultWeekStart(new Date(), tz);
    const data = sanitizeCheckin(req.body || {});
    const { snapshot, decision, reply } = await evaluate(req, weekStart, data);
    const checkin = await WeeklyCheckin.findOneAndUpdate(
      { user: req.user._id, weekStart },
      { $set: { ...data, snapshot, decision, reply } },
      { upsert: true, new: true, setDefaultsOnInsert: true }
    ).lean();
    res.json({ success: true, weekStart, snapshot, checkin, decision, reply });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// GET /api/coach/checkins?limit=26 → bitácora del running (más reciente primero)
router.get('/checkins', auth, async (req, res) => {
  try {
    const limit = Math.min(Math.max(parseInt(req.query.limit, 10) || 26, 1), 104);
    const list = await WeeklyCheckin.find({ user: req.user._id }).sort({ weekStart: -1 }).limit(limit).lean();
    res.json({
      success: true,
      checkins: list.map((c) => ({
        _id: c._id,
        weekStart: c.weekStart,
        verdict: c.decision?.verdict || null,
        why: c.decision?.why || '',
        reply: c.reply || '',
        pains: c.pains || [],
        sleepAvg: c.sleepAvg ?? null,
        sick: c.sick || {},
        notes: c.notes || '',
        kmDone: c.snapshot?.kmDone ?? null,
        kmPlanned: c.snapshot?.kmPlanned ?? null,
        acwr: c.snapshot?.training?.acwr ?? null,
        tsb: c.snapshot?.training?.tsb ?? null,
        vdot: c.snapshot?.training?.vdot ?? null,
        risk: c.snapshot?.injuryRisk?.level || null,
      })),
    });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

router.delete('/checkins/:id', auth, async (req, res) => {
  try {
    const r = await WeeklyCheckin.deleteOne({ _id: req.params.id, user: req.user._id });
    if (!r.deletedCount) return res.status(404).json({ error: 'Check-in no encontrado' });
    res.json({ success: true });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// ───── Coach compañero (avatar de Inicio) ─────

/** Todo lo que el avatar necesita saber de hoy. */
/** Nombres de las rutinas de gimnasio (para saber cuál toca por día de la semana). */
async function routineNames(userId) {
  const list = await Routine.find({ user: userId }).select('name').limit(50).lean();
  return list.map((r) => r.name).filter(Boolean);
}

/**
 * Rutinas de correr con sus km aproximados: las que llevan el día en el nombre
 * («Series (martes)») también cuentan para saber qué toca.
 */
const WORKOUT_TYPE = { fartlek: 'quality', hills: 'quality', other: 'easy' };
async function runRoutineList(userId) {
  const list = await RunWorkout.find({ user: userId, sport: { $in: ['run', 'trail'] } }).select('name type steps sport').limit(100).lean();
  return list.filter((w) => w.name).map((w) => ({ _id: w._id, steps: w.steps, sport: w.sport, name: w.name, type: WORKOUT_TYPE[w.type] || w.type, km: estimate(w.steps, undefined, w.sport).km }));
}

async function todayInput(user, tz, now = new Date()) {
  const today = localDateStr(now, tz);
  const from = new Date(Date.parse(`${today}T00:00:00Z`) - tz * 60000);
  const to = new Date(from.getTime() + 86400000);
  const yesterday = addDays(today, -1);
  const weekStart = mondayOf(today);
  const [profile, plan, appRuns, tSessions, gym, checks, weekly, routines, runRoutines] = await Promise.all([
    RunnerProfile.findOne({ user: user._id }).lean(),
    TrainingPlan.findOne({ user: user._id, active: true }).lean(),
    TrackingSession.find({ runner: user._id, status: 'completed', deletedAt: null, sport: { $ne: 'ride' }, startedAt: { $gte: from, $lt: to } })
      .select('totalDistance avgPace').lean(),
    TrainingSession.find({ user: user._id, startDate: { $gte: from, $lt: to }, sport: { $in: ['run', 'trail'] } })
      .select('distance movingTime averageHeartRate source').lean(),
    Workout.exists({ user: user._id, date: { $gte: from, $lt: to } }),
    DailyCheck.find({ user: user._id, date: { $in: [today, yesterday] } }).lean(),
    WeeklyCheckin.findOne({ user: user._id, weekStart }).select('decision').lean(),
    routineNames(user._id),
    runRoutineList(user._id),
  ]);
  // Si la carrera está en Entrenamiento (Strava/manual) manda ese dato (trae FC).
  const runs = tSessions.length
    ? tSessions.map((s) => {
      const km = (s.distance || 0) / 1000;
      return { km: Math.round(km * 100) / 100, paceMinKm: km > 0 && s.movingTime ? s.movingTime / 60 / km : null, avgHr: s.averageHeartRate || null, source: s.source };
    })
    : appRuns.filter((r) => r.totalDistance > 0).map((r) => ({ km: r.totalDistance, paceMinKm: r.avgPace || null, avgHr: null, source: 'app' }));
  const local = new Date(now.getTime() + tz * 60000);
  return {
    today,
    hour: local.getUTCHours(),
    name: firstName(user),
    // Cuenta solo de gimnasio (eligió funciones y ninguna es correr o trail).
    gymOnly: Array.isArray(user.features) && user.features.length > 0 && !user.features.some((f) => f === 'run' || f === 'trail'),
    plan,
    profile,
    routines,
    runRoutines,
    todayRuns: runs,
    todayGym: !!gym,
    todayCheck: checks.find((c) => c.date === today) || null,
    yesterdayCheck: checks.find((c) => c.date === yesterday) || null,
    weekly: weekly ? { weekStart, verdict: weekly.decision?.verdict || null } : null,
    weeklyDone: !!weekly,
  };
}

/** Marca (o desmarca) una sesión del plan de hoy, si no lo hizo ya una carrera. */
async function setPlanSession(userId, sid, done) {
  const r = await TrainingPlan.updateOne(
    { user: userId, active: true, sessions: { $elemMatch: { _id: sid, done: { $ne: done }, sessionCode: null } } },
    done ? { $set: { 'sessions.$.done': true } } : { $set: { 'sessions.$.done': false }, $unset: { 'sessions.$.doneKm': 1 } },
  );
  return r.modifiedCount > 0;
}

function painOptions(profile) {
  return (profile?.injuries || []).filter((i) => i.status !== 'resolved')
    .map((i) => ({ injuryId: String(i._id), label: `${i.zone || 'molestia'}${i.side && i.side !== 'na' ? ` ${i.side}` : ''}`.trim() }));
}

// GET /api/coach/today?tz=-300 → qué dice y pregunta el avatar ahora.
router.get('/today', auth, async (req, res) => {
  try {
    const input = await todayInput(req.user, tzOf(req.query.tz));
    const state = companionState(input);
    res.json({ success: true, ...state, card: todayCard(input), injuries: painOptions(input.profile), hasProfile: !!input.profile, hasPlan: !!input.plan });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// POST /api/coach/today { status, feeling?, rpe?, pain?{injuryId,label,level}, reason?, notes?, tzOffsetMin? }
// Guarda la respuesta del día, responde el coach y lo deja en la conversación del chat.
// «Ya entrené» sin ninguna carrera grabada marca también la sesión del plan.
router.post('/today', auth, async (req, res) => {
  try {
    const { answer, error } = sanitizeAnswer(req.body || {});
    if (error) return res.status(400).json({ error });
    const input = await todayInput(req.user, tzOf(req.body?.tzOffsetMin));
    const before = companionState({ ...input, todayCheck: null });
    const { mood, text } = replyToDaily(input, answer);
    const planned = plannedFor(input.today, input);
    const run = input.todayRuns[0];
    // Lo que marcó la respuesta anterior de hoy se conserva; si ahora dice que no entrenó, se desmarca.
    let planSession = input.todayCheck?.planSession || null;
    const toMark = sessionToMark(input, answer);
    if (toMark && await setPlanSession(req.user._id, toMark._id, true)) {
      toMark.done = true;
      planSession = String(toMark._id);
    } else if (planSession && answer.status !== 'done') {
      await setPlanSession(req.user._id, planSession, false);
      const s = input.plan?.sessions?.find((x) => String(x._id) === planSession);
      if (s) s.done = false;
      planSession = null;
    }
    const doc = {
      planSession,
      user: req.user._id,
      date: input.today,
      ...answer,
      planned: planned ? { type: planned.type, title: planned.title, km: planned.km || 0 } : null,
      actual: input.todayRuns.length
        ? { km: Math.round(input.todayRuns.reduce((a, r) => a + r.km, 0) * 100) / 100, paceMinKm: run.paceMinKm ? Math.round(run.paceMinKm * 100) / 100 : null, avgHr: run.avgHr, source: run.source }
        : null,
      mood,
      reply: text,
    };
    const check = await DailyCheck.findOneAndReplace({ user: req.user._id, date: input.today }, doc, { upsert: true, new: true, runValidators: true }).lean();
    // Memoria del chat: la pregunta, tu respuesta y la devolución quedan en la conversación.
    try {
      await ChatConversation.updateOne(
        { user: req.user._id },
        { $push: { messages: { $each: [
          { role: 'assistant', content: before.bubble, mode: 'coach' },
          { role: 'user', content: answerSummary(answer) },
          { role: 'assistant', content: text, mode: 'coach' },
        ], $slice: -200 } } },
        { upsert: true },
      );
    } catch (err) {
      console.error('[Coach] daily → chat error:', err.message);
    }
    const after = { ...input, todayCheck: check };
    const state = companionState(after);
    res.json({ success: true, check, reply: text, mood, ...state, card: todayCard(after), injuries: painOptions(input.profile), hasProfile: !!input.profile, hasPlan: !!input.plan });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// DELETE /api/coach/today?tz → borrar la respuesta de hoy (para cambiarla).
router.delete('/today', auth, async (req, res) => {
  try {
    const today = localDateStr(new Date(), tzOf(req.query.tz));
    const old = await DailyCheck.findOneAndDelete({ user: req.user._id, date: today }).lean();
    if (old?.planSession) await setPlanSession(req.user._id, old.planSession, false);
    res.json({ success: true });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// GET /api/coach/upcoming?days=7&tz → qué toca los próximos días (para
// programar los recordatorios en el teléfono).
router.get('/upcoming', auth, async (req, res) => {
  try {
    const tz = tzOf(req.query.tz);
    const n = Math.min(Math.max(parseInt(req.query.days, 10) || 7, 1), 14);
    const today = localDateStr(new Date(), tz);
    const [profile, plan, todayCheck, weekly, routines, runRoutines] = await Promise.all([
      RunnerProfile.findOne({ user: req.user._id }).lean(),
      TrainingPlan.findOne({ user: req.user._id, active: true }).lean(),
      DailyCheck.exists({ user: req.user._id, date: today }),
      WeeklyCheckin.exists({ user: req.user._id, weekStart: mondayOf(today) }),
      routineNames(req.user._id),
      runRoutineList(req.user._id),
    ]);
    res.json({
      success: true,
      today,
      days: upcomingDays({ today, plan, profile, routines, runRoutines, days: n, answeredToday: !!todayCheck, weeklyDone: !!weekly }),
    });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// GET /api/coach/calendar?week=YYYY-MM-DD&tz → la semana completa: gimnasio,
// carreras y otros deportes hechos, más lo que toca. Ver services/weekCalendar.js.
router.get('/calendar', auth, async (req, res) => {
  try {
    const tz = tzOf(req.query.tz);
    const today = localDateStr(new Date(), tz);
    const weekStart = mondayOf(DATE.test(String(req.query.week || '')) ? req.query.week : today);
    const from = new Date(Date.parse(`${weekStart}T00:00:00Z`) - tz * 60000);
    const range = { $gte: from, $lt: new Date(from.getTime() + 7 * 86400000) };
    const user = req.user._id;
    const [workouts, runs, trainings, plan, profile, routines, runRoutines] = await Promise.all([
      Workout.find({ user, date: range }).select('routineName date duration exercises.exerciseName exercises.setsCompleted exercises.repsCompleted exercises.weightKg').lean(),
      TrackingSession.find({ runner: user, status: 'completed', deletedAt: null, startedAt: range })
        .select('code title sport status startedAt endedAt totalDistance avgSpeed maxSpeed avgPace pointCount').lean(),
      TrainingSession.find({ user, startDate: range }).select('title sport startDate distance movingTime elapsedTime').lean(),
      TrainingPlan.findOne({ user, active: true }).select('sessions gymDays log weeks startDate raceDate group').lean(),
      RunnerProfile.findOne({ user }).select('weekTemplate').lean(),
      routineNames(user),
      runRoutineList(user),
    ]);
    // planEdit: días entre los que puede mover sus sesiones (null = las lleva su coach).
    res.json({ success: true, planEdit: editRange(plan), ...buildWeek({ weekStart, today, tz, workouts, runs, trainings, plan, profile, routines, runRoutines }) });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

// GET /api/coach/days?limit=14 → diario (respuestas de cada día).
router.get('/days', auth, async (req, res) => {
  try {
    const limit = Math.min(Math.max(parseInt(req.query.limit, 10) || 14, 1), 120);
    const days = await DailyCheck.find({ user: req.user._id }).sort({ date: -1 }).limit(limit).lean();
    res.json({ success: true, days });
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});

module.exports = router;
