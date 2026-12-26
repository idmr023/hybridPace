// Lee los datos de «Mi panel» y arma cada vista con utils/dashboard.js.
// `strava: false` (panel del coach) deja fuera todo lo que vino de Strava:
// sus términos solo dejan mostrar esos datos al propio usuario.
// Ver docs/DASHBOARD.md.
const User = require('../models/User');
const TrainingPlan = require('../models/TrainingPlan');
const TrainingSession = require('../models/TrainingSession');
const TrackingSession = require('../models/TrackingSession');
const Workout = require('../models/Workout');
const Exercise = require('../models/Exercise');
const NutritionDay = require('../models/NutritionDay');
const DailyCheck = require('../models/DailyCheck');
const WeeklyCheckin = require('../models/WeeklyCheckin');
const RunnerProfile = require('../models/RunnerProfile');
const TrainingProfile = require('../models/TrainingProfile');
const analysis = require('./trainingAnalysisService');
const D = require('../utils/dashboard');
const { assessInjuryRisk } = require('../utils/runStats');
const { dailyTargets, dayKindFor, sumMeals, KIND_LABEL } = require('../utils/nutritionStats');
const { planWithoutStrava } = require('../utils/coachTools');

const DAY_MS = 86400000;
const RUN_SPORTS = ['run', 'trail'];
const HARD = new Set(['long', 'intervals', 'tempo', 'quality', 'race']);

/** Carreras de los últimos `days` en un formato común (sin duplicar las de la app). */
async function runsSince(userId, since, { strava }) {
  const [app, sessions] = await Promise.all([
    TrackingSession.find({ runner: userId, status: 'completed', deletedAt: null, sport: { $in: RUN_SPORTS }, startedAt: { $gte: since } })
      .select('title startedAt endedAt totalDistance avgPace').lean(),
    TrainingSession.find({ user: userId, sport: { $in: RUN_SPORTS }, startDate: { $gte: since }, ...(strava ? {} : { source: { $ne: 'strava' } }) })
      .select('title source startDate distance movingTime averageHeartRate maxHeartRate elevationGain splits').lean(),
  ]);
  const out = app.filter((r) => r.totalDistance > 0).map((r) => ({
    title: r.title, date: r.startedAt, distanceM: r.totalDistance * 1000,
    movingSec: r.endedAt ? (new Date(r.endedAt) - new Date(r.startedAt)) / 1000 : (r.avgPace || 0) * 60 * r.totalDistance,
    avgHr: null, maxHr: null, elevationM: null, splits: [], source: 'app',
  }));
  for (const s of sessions) {
    if (!(s.distance > 0)) continue;
    // La misma carrera grabada en la app e importada: se queda la que trae más detalle.
    const dup = out.findIndex((r) => r.source === 'app' && Math.abs(new Date(r.date) - new Date(s.startDate)) < 10 * 60000);
    const item = {
      title: s.title, date: s.startDate, distanceM: s.distance, movingSec: s.movingTime || 0, avgHr: s.averageHeartRate || null,
      maxHr: s.maxHeartRate || null, elevationM: s.elevationGain || null, splits: s.splits || [], source: s.source,
    };
    if (dup >= 0) out[dup] = item; else out.push(item);
  }
  return out.sort((a, b) => new Date(b.date) - new Date(a.date));
}

/**
 * Todas las vistas. opts: { tz, now, strava = true, parts = {plan, muscles,
 * run, nutrition, recovery} } (una parte en false sale como null).
 */
async function buildDashboard(userId, { tz = -300, now = new Date(), strava = true, parts = {} } = {}) {
  const want = { plan: true, muscles: true, run: true, nutrition: true, recovery: true, form: true, ...parts };
  const today = D.localDay(now, tz);
  const yesterday = D.addDays(today, -1);
  const since35 = new Date(now.getTime() - 35 * DAY_MS);
  const [user, planDoc, runs, workouts, days, checks, weekly, profile] = await Promise.all([
    User.findById(userId).select('weight').lean(),
    TrainingPlan.findOne({ user: userId, active: true }).lean(),
    want.run || want.recovery ? runsSince(userId, since35, { strava }) : [],
    want.muscles || want.recovery ? Workout.find({ user: userId, date: { $gte: new Date(now.getTime() - 29 * DAY_MS) } }).lean() : [],
    want.nutrition ? NutritionDay.find({ user: userId, date: { $gte: D.addDays(today, -6), $lte: today } }).lean() : [],
    want.recovery ? DailyCheck.find({ user: userId, date: { $gte: D.addDays(today, -4) } }).sort({ date: -1 }).lean() : [],
    want.recovery ? WeeklyCheckin.findOne({ user: userId, weekStart: { $gte: D.addDays(today, -21) } }).sort({ weekStart: -1 }).select('sleepAvg').lean() : null,
    want.recovery ? RunnerProfile.findOne({ user: userId }).select('sleepHours').lean() : null,
  ]);
  const plan = strava ? planDoc : planWithoutStrava(planDoc);
  const out = { today, strava };

  if (want.plan) out.plan = D.planView(plan, today);

  if (want.muscles) {
    const ids = [...new Set(workouts.flatMap((w) => (w.exercises || []).map((e) => e.exercise)).filter((id) => id && !id.startsWith('custom_')))];
    const cat = ids.length ? await Exercise.find({ externalId: { $in: ids } }).select('externalId target bodyPart').lean() : [];
    out.muscles = D.muscleView(workouts, new Map(cat.map((e) => [e.externalId, e.target || e.bodyPart])), { today, tz });
  }

  if (want.run) {
    // Primero la última con parciales de la semana; si no, la última.
    const recent = runs.filter((r) => now - new Date(r.date) < 8 * DAY_MS);
    const last = recent.find((r) => r.splits?.length) || runs[0] || null;
    out.run = D.runView(last);
  }

  if (want.nutrition) {
    const session = plan?.sessions?.find((s) => s.date === today && s.type !== 'rest') || null;
    const kind = dayKindFor(session, { date: today, raceDate: plan?.raceDate, goalKm: plan?.goalKm });
    const weightKg = user?.weight > 0 ? user.weight : null;
    const todayDoc = days.find((d) => d.date === today);
    const week = [];
    for (let i = 6; i >= 0; i--) {
      const date = D.addDays(today, -i);
      const doc = days.find((d) => d.date === date);
      week.push({ date, protein: doc ? sumMeals(doc.meals).proteinG : 0 });
    }
    out.nutrition = D.nutritionView({
      targets: weightKg ? dailyTargets({ weightKg, kind, runMin: (session?.distanceKm || 0) * 6.5 }) : null,
      totals: sumMeals(todayDoc?.meals || []),
      week,
      kindLabel: KIND_LABEL[kind] || '',
      mealsToday: todayDoc?.meals?.length || 0,
    });
  }

  if (want.recovery) {
    const risk = assessInjuryRisk(runs.map((r) => ({ startedAt: r.date, totalDistance: r.distanceM / 1000, avgPace: r.distanceM ? r.movingSec / 60 / (r.distanceM / 1000) : null })), now);
    const ySession = plan?.sessions?.find((s) => s.date === yesterday);
    const yesterdayHard = (ySession?.done && HARD.has(ySession.type)) || runs.some((r) => D.localDay(r.date, tz) === yesterday && r.distanceM >= 15000);
    const load14 = [];
    for (let i = 13; i >= 0; i--) {
      const date = D.addDays(today, -i);
      const runMin = runs.filter((r) => D.localDay(r.date, tz) === date).reduce((a, r) => a + r.movingSec / 60, 0);
      const gymMin = workouts.filter((w) => D.localDay(w.date, tz) === date).reduce((a, w) => a + (w.duration || 0) / 60, 0);
      load14.push({ date, runMin: Math.round(runMin), gymMin: Math.round(gymMin) });
    }
    out.recovery = D.recoveryView({
      risk: runs.length ? risk : null,
      checks,
      sleepHours: weekly?.sleepAvg || profile?.sleepHours || null,
      yesterdayHard,
      load14,
    });
  }
  if (want.form) out.form = await formView(userId, now, { strava });
  return out;
}

/**
 * Estado de forma (lo de Entrenamiento): forma física (CTL), fatiga (ATL),
 * frescura (TSB), relación de carga aguda/crónica y ritmos por VDOT, con las
 * sesiones de los últimos 120 días. Sin Strava para el coach. null sin datos.
 */
async function formView(userId, now, { strava }) {
  const since = new Date(now.getTime() - 120 * DAY_MS);
  const [sessions, profile] = await Promise.all([
    TrainingSession.find({ user: userId, startDate: { $gte: since }, ...(strava ? {} : { source: { $ne: 'strava' } }) })
      .select('-laps -streams').lean(),
    TrainingProfile.findOne({ user: userId }).lean(),
  ]);
  if (!sessions.length) return null;
  const s = analysis.buildTrainingSummary(sessions, profile, now);
  const l = s.load;
  return {
    ...D.formText(l),
    ctl: l.ctl,
    atl: l.atl,
    tsb: l.tsb,
    form: l.form,
    acwr: l.acwr,
    status: l.status,
    history: (l.history || []).slice(-28),
    vdot: s.fitness?.vdot ?? null,
    predictions: (s.fitness?.predictions || []).map((p) => ({ label: p.label, timeSec: p.timeSec })),
    last30DaysKm: s.totals?.last30DaysKm ?? 0,
  };
}

module.exports = { buildDashboard, runsSince, formView };
