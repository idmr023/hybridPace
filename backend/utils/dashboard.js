// «Mi panel»: plan, mapa muscular, última carrera, nutrición y recuperación
// en una pantalla, cada vista con una frase que la resume. Funciones puras;
// services/dashboardData.js lee los datos. Ver docs/DASHBOARD.md.

const DAY_MS = 86400000;
const r1 = (n) => Math.round(n * 10) / 10;
const r2 = (n) => Math.round(n * 100) / 100;
const addDays = (s, n) => new Date(Date.parse(`${s}T12:00:00Z`) + n * DAY_MS).toISOString().slice(0, 10);
const WEEKDAY = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado'];
const weekdayOf = (s) => WEEKDAY[new Date(`${s}T12:00:00Z`).getUTCDay()];
const localDay = (d, tz = -300) => new Date(new Date(d).getTime() + tz * 60000).toISOString().slice(0, 10);

// ───── Plan ─────

const RUN_TYPES = new Set(['easy', 'long', 'tempo', 'intervals', 'quality', 'technique', 'recovery', 'race']);

/**
 * Sesiones del mes hechas vs. planificadas hasta hoy, la próxima y el
 * calendario del mes. plan = TrainingPlan (para el coach, sin Strava).
 */
function planView(plan, today) {
  if (!plan) return { has: false, headline: 'Aún no tienes un plan', detail: 'Créalo en Plan de carrera o impórtalo con tu IA.' };
  const month = today.slice(0, 7);
  const sessions = (plan.sessions || []).filter((s) => s.type !== 'rest' && (RUN_TYPES.has(s.type) || s.gymRoutine));
  const inMonth = sessions.filter((s) => s.date.startsWith(month));
  const due = inMonth.filter((s) => s.date <= today);
  const done = due.filter((s) => s.done).length;
  const next = sessions.find((s) => s.date > today || (s.date === today && !s.done)) || null;
  const nextTxt = next
    ? `${next.date === today ? 'hoy' : next.date === addDays(today, 1) ? 'mañana' : `el ${weekdayOf(next.date)}`}: ${next.title || 'sesión'}${next.distanceKm ? ` ${next.kmEstimated ? '≈ ' : ''}${r1(next.distanceKm)} km` : ''}`
    : null;
  const pct = due.length ? Math.round((done / due.length) * 100) : null;
  const daysToRace = plan.raceDate ? Math.round((Date.parse(plan.raceDate) - Date.parse(today)) / DAY_MS) : null;
  return {
    has: true,
    headline: due.length ? `${done} de ${due.length} sesiones hechas este mes.` : 'El mes recién empieza.',
    detail: [nextTxt && `Sigue ${nextTxt}.`, daysToRace != null && daysToRace >= 0 && `Faltan ${daysToRace} días para ${plan.raceName || 'tu carrera'}.`].filter(Boolean).join(' '),
    done,
    due: due.length,
    pct,
    plannedKm: r1(inMonth.reduce((a, s) => a + (s.distanceKm || 0), 0)),
    doneKm: r1(inMonth.filter((s) => s.done).reduce((a, s) => a + (s.doneKm || s.distanceKm || 0), 0)),
    next: next && { date: next.date, title: next.title, type: next.type, km: next.distanceKm || 0, kmEstimated: !!next.kmEstimated, gym: next.gymRoutine || null },
    raceName: plan.raceName || null,
    daysToRace,
    calendar: inMonth.map((s) => ({ date: s.date, type: s.type, title: s.title, km: s.distanceKm || 0, kmEstimated: !!s.kmEstimated, done: !!s.done, gym: s.gymRoutine || null, missed: s.date < today && !s.done })),
  };
}

// ───── Mapa muscular ─────

// Zonas de la silueta. group = para la frase ("las piernas llevan la carga").
const MUSCLES = {
  chest: { label: 'Pecho', group: 'torso', side: 'front' },
  shoulders: { label: 'Hombros', group: 'torso', side: 'both' },
  biceps: { label: 'Bíceps', group: 'brazos', side: 'front' },
  triceps: { label: 'Tríceps', group: 'brazos', side: 'back' },
  forearms: { label: 'Antebrazos', group: 'brazos', side: 'both' },
  abs: { label: 'Abdomen', group: 'core', side: 'front' },
  obliques: { label: 'Oblicuos', group: 'core', side: 'front' },
  quads: { label: 'Cuádriceps', group: 'piernas', side: 'front' },
  adductors: { label: 'Aductores', group: 'piernas', side: 'front' },
  hamstrings: { label: 'Isquiotibiales', group: 'piernas', side: 'back' },
  glutes: { label: 'Glúteos', group: 'piernas', side: 'back' },
  calves: { label: 'Gemelos', group: 'piernas', side: 'back' },
  lats: { label: 'Dorsales', group: 'torso', side: 'back' },
  upperBack: { label: 'Espalda alta', group: 'torso', side: 'back' },
  lowerBack: { label: 'Lumbares', group: 'core', side: 'back' },
};
const GROUP_ES = { piernas: 'Las piernas', torso: 'El torso', brazos: 'Los brazos', core: 'El core' };

// Músculo objetivo del catálogo (ExerciseDB) → zona.
const TARGET_MAP = {
  pectorals: 'chest', delts: 'shoulders', biceps: 'biceps', triceps: 'triceps', forearms: 'forearms',
  abs: 'abs', 'serratus anterior': 'obliques', quads: 'quads', adductors: 'adductors', abductors: 'glutes',
  hamstrings: 'hamstrings', glutes: 'glutes', calves: 'calves', lats: 'lats', traps: 'upperBack',
  'upper back': 'upperBack', 'levator scapulae': 'upperBack', spine: 'lowerBack',
  chest: 'chest', shoulders: 'shoulders', 'upper arms': 'biceps', 'lower arms': 'forearms', waist: 'abs',
  'upper legs': 'quads', 'lower legs': 'calves', back: 'upperBack', neck: 'upperBack',
};

// Ejercicios propios o importados (sin catálogo): por el nombre. La primera
// zona es la principal; las demás cuentan media serie.
const NAME_RULES = [
  [/peso muerto rumano|rumano|romanian|curl femoral|femoral|leg curl|isquio|nordic/, ['hamstrings', 'glutes']],
  [/peso muerto|deadlift/, ['hamstrings', 'glutes', 'lowerBack']],
  [/hip thrust|puente de gluteo|puente|glute bridge|patada de gluteo|abduccion|abductor/, ['glutes', 'hamstrings']],
  [/sentadilla|squat|prensa|leg press|zancada|lunge|estocada|bulgara|step up|subida al cajon|extension de cuadriceps|leg extension|sissy/, ['quads', 'glutes']],
  [/aductor|adduct/, ['adductors']],
  [/gemelo|pantorrilla|calf|soleo/, ['calves']],
  [/press banca|bench|press de pecho|aperturas|fly|flexion|push ?up|pec deck|cruce de poleas/, ['chest', 'triceps', 'shoulders']],
  [/fondos|dips/, ['triceps', 'chest']],
  [/press militar|press de hombro|overhead|elevaciones laterales|lateral raise|pajaros|face pull|hombro|arnold/, ['shoulders', 'triceps']],
  [/dominada|pull ?up|chin ?up|jalon|lat pulldown|pulldown|pullover/, ['lats', 'biceps']],
  [/remo|row|encogimiento|shrug|trapecio/, ['upperBack', 'lats']],
  [/curl|biceps/, ['biceps', 'forearms']],
  [/triceps|press frances|extension de triceps|pushdown|patada de triceps/, ['triceps']],
  [/antebrazo|muneca|wrist|farmer/, ['forearms']],
  [/hiperextension|lumbar|buenos dias|good morning|superman/, ['lowerBack', 'glutes']],
  [/oblicuo|russian twist|giro ruso|plancha lateral|side plank|lenador/, ['obliques', 'abs']],
  [/abdominal|crunch|plancha|plank|sit ?up|elevacion de piernas|leg raise|rueda|ab wheel|hollow|mountain climber|escalador/, ['abs']],
];
const plain = (t) => String(t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();

/** Zonas de un ejercicio: [{muscle, weight}] (principal 1, secundarias 0,5). */
function musclesFor(name, catalogTarget) {
  const z = TARGET_MAP[plain(catalogTarget)];
  if (z) return [{ muscle: z, weight: 1 }];
  const n = plain(name);
  for (const [re, zones] of NAME_RULES) {
    if (re.test(n)) return zones.map((m, i) => ({ muscle: m, weight: i === 0 ? 1 : 0.5 }));
  }
  return [];
}

/** Series que cuentan (sin calentamiento) de un ejercicio de un Workout. */
function hardSets(ex) {
  if (Array.isArray(ex.setLogs) && ex.setLogs.length) return ex.setLogs.filter((s) => s.type !== 'warmup' && (s.reps > 0 || s.seconds > 0)).length;
  return Math.max(0, ex.setsCompleted || 0);
}

/** 1RM estimado (Epley) de una serie. */
const e1rm = (kg, reps) => (kg > 0 && reps > 0 && reps <= 15 ? kg * (1 + reps / 30) : 0);

/**
 * Series duras por zona en los últimos `days`, volumen semanal y el 1RM
 * estimado del ejercicio con más series. workouts: Workout[]; catalog:
 * Map(externalId → target).
 */
function muscleView(workouts, catalog, { today, tz = -300, days = 28 } = {}) {
  const from = addDays(today, -(days - 1));
  const list = workouts.filter((w) => localDay(w.date, tz) >= from);
  const sets = Object.fromEntries(Object.keys(MUSCLES).map((k) => [k, 0]));
  const byExercise = new Map();
  const weekly = [0, 0, 0, 0];
  let totalSets = 0;
  for (const w of list) {
    const ageDays = Math.floor((Date.parse(`${today}T12:00:00Z`) - Date.parse(`${localDay(w.date, tz)}T12:00:00Z`)) / DAY_MS);
    const wk = Math.min(3, Math.floor(ageDays / 7));
    for (const ex of w.exercises || []) {
      const n = hardSets(ex);
      if (!n) continue;
      totalSets += n;
      const name = ex.exerciseName || ex.exercise;
      for (const { muscle, weight } of musclesFor(name, catalog.get(ex.exercise))) sets[muscle] += n * weight;
      const logs = (ex.setLogs || []).filter((s) => s.type !== 'warmup');
      const vol = logs.length ? logs.reduce((a, s) => a + (s.weightKg || 0) * (s.reps || 0), 0) : (ex.weightKg || 0) * n * (parseInt(ex.repsCompleted, 10) || 0);
      weekly[3 - wk] += vol;
      const best = Math.max(0, ...logs.map((s) => e1rm(s.weightKg, s.reps)), e1rm(ex.weightKg, parseInt(ex.repsCompleted, 10)));
      const cur = byExercise.get(name) || { name, sets: 0, points: [] };
      cur.sets += n;
      if (best > 0) cur.points.push({ date: localDay(w.date, tz), kg: r1(best) });
      byExercise.set(name, cur);
    }
  }
  const zones = Object.entries(sets).map(([k, v]) => ({ key: k, ...MUSCLES[k], sets: r1(v) }));
  const groups = {};
  for (const z of zones) groups[z.group] = (groups[z.group] || 0) + z.sets;
  const topGroup = Object.entries(groups).sort((a, b) => b[1] - a[1])[0];
  const topZone = [...zones].sort((a, b) => b.sets - a.sets)[0];
  const main = [...byExercise.values()].filter((e) => e.points.length).sort((a, b) => b.sets - a.sets)[0] || null;
  const neglected = zones.filter((z) => z.sets === 0 && ['chest', 'upperBack', 'quads', 'hamstrings', 'glutes', 'abs', 'shoulders'].includes(z.key)).map((z) => z.label);
  if (!totalSets) {
    return { has: false, headline: `Sin gimnasio en ${days} días.`, detail: 'Cuando entrenes, aquí verás qué músculos trabajas más.', zones, totalSets: 0, sessions: 0, weeklyVolumeKg: weekly.map(Math.round), mainLift: null };
  }
  return {
    has: true,
    headline: `${GROUP_ES[topGroup[0]]} llevan la carga.`.replace('El torso llevan', 'El torso lleva').replace('El core llevan', 'El core lleva'),
    detail: `${Math.round(topZone.sets)} series duras de ${topZone.label.toLowerCase()} en ${days} días.${neglected.length ? ` Poco o nada de ${neglected.slice(0, 2).join(' y ').toLowerCase()}.` : ''}`,
    zones,
    totalSets,
    sessions: list.length,
    weeklyVolumeKg: weekly.map(Math.round),
    mainLift: main && { name: main.name, sets: main.sets, best: Math.max(...main.points.map((p) => p.kg)), points: main.points.sort((a, b) => a.date.localeCompare(b.date)) },
  };
}

// ───── Carrera ─────

const paceOf = (sec, m) => (m > 0 ? sec / 60 / (m / 1000) : null);
const fmtPace = (minKm) => {
  if (!(minKm > 0)) return '—';
  const s = Math.round(minKm * 60);
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
};
const fmtTime = (sec) => {
  const h = Math.floor(sec / 3600);
  const m = Math.floor((sec % 3600) / 60);
  const s = Math.round(sec % 60);
  return h ? `${h}:${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}` : `${m}:${String(s).padStart(2, '0')}`;
};

/**
 * Deriva cardiaca (desacople ritmo:FC) entre la 1.ª y la 2.ª mitad, en %.
 * Necesita ≥ 4 parciales con FC. Menos de 5 % = base aeróbica sólida.
 */
function hrDrift(splits) {
  const ok = (splits || []).filter((s) => s.averageHeartRate > 0 && s.distance > 0 && s.movingTime > 0);
  if (ok.length < 4) return null;
  const half = Math.floor(ok.length / 2);
  const ef = (arr) => {
    const m = arr.reduce((a, s) => a + s.distance, 0);
    const t = arr.reduce((a, s) => a + s.movingTime, 0);
    const hr = arr.reduce((a, s) => a + s.averageHeartRate * s.movingTime, 0) / t;
    return (m / t) / hr; // velocidad por latido
  };
  const a = ef(ok.slice(0, half));
  const b = ef(ok.slice(half));
  return r1(((a - b) / a) * 100);
}

/**
 * La última carrera: tiempo, ritmo, FC, parciales y deriva. `run` viene
 * normalizado de dashboardData: {title, date, distanceM, movingSec, avgHr,
 * maxHr, splits, source}.
 */
function runView(run) {
  if (!run) return { has: false, headline: 'Aún no hay carreras.', detail: 'Graba una en En vivo o sube un .gpx.' };
  const km = run.distanceM / 1000;
  const pace = paceOf(run.movingSec, run.distanceM);
  const drift = hrDrift(run.splits);
  const splits = (run.splits || []).filter((s) => s.distance > 200).map((s, i) => ({
    km: i + 1, pace: r2(paceOf(s.movingTime, s.distance)), paceText: fmtPace(paceOf(s.movingTime, s.distance)), hr: s.averageHeartRate || null,
  }));
  const paces = splits.map((s) => s.pace).filter(Boolean);
  const fastest = paces.length ? splits.find((s) => s.pace === Math.min(...paces)) : null;
  const evenness = paces.length >= 3 ? r1(((Math.max(...paces) - Math.min(...paces)) / (paces.reduce((a, b) => a + b, 0) / paces.length)) * 100) : null;
  let detail;
  if (drift != null) detail = `La deriva cardiaca fue ${String(drift).replace('.', ',')} %${drift < 5 ? ': tu base aeróbica aguantó.' : drift < 8 ? ': algo de fatiga al final.' : ': el pulso subió mucho al final; revisa ritmo, calor o hidratación.'}`;
  else if (evenness != null) detail = `Ritmo ${evenness <= 6 ? 'muy parejo' : evenness <= 12 ? 'bastante parejo' : 'irregular'}: ${fastest ? `tu km más rápido fue el ${fastest.km} (${fastest.paceText}).` : ''}`;
  else detail = run.avgHr ? `FC media ${Math.round(run.avgHr)} ppm.` : 'Sin datos de pulso en esta carrera.';
  const title = run.title || 'Tu última carrera';
  return {
    has: true,
    headline: `${title}: ${r2(km).toString().replace('.', ',')} km en ${fmtTime(run.movingSec)}.`,
    detail,
    title,
    date: run.date,
    km: r2(km),
    time: fmtTime(run.movingSec),
    pace: fmtPace(pace),
    avgHr: run.avgHr ? Math.round(run.avgHr) : null,
    maxHr: run.maxHr ? Math.round(run.maxHr) : null,
    elevationM: run.elevationM ? Math.round(run.elevationM) : null,
    drift,
    splits,
    source: run.source,
  };
}

// ───── Nutrición ─────

/**
 * Hoy contra el objetivo y la proteína de los últimos 7 días.
 * targets = dailyTargets(); totals = sumMeals() de hoy ({kcal, proteinG, carbsG, fatG}); week = [{date, protein}].
 */
function nutritionView({ targets, totals, week = [], kindLabel = '', mealsToday = 0 }) {
  const p = totals?.proteinG || 0;
  const goal = targets?.proteinG?.target || null;
  const left = goal ? Math.max(0, Math.round(goal - p)) : null;
  const avg = week.length ? Math.round(week.reduce((a, d) => a + (d.protein || 0), 0) / week.length) : 0;
  let headline;
  if (!mealsToday && !week.some((d) => d.protein > 0)) headline = 'Aún no anotas comidas.';
  else if (goal) headline = left > 0 ? `${Math.round(p)} g de proteína hoy. Faltan ${left} g.` : `${Math.round(p)} g de proteína: ¡meta cumplida!`;
  else headline = `${Math.round(p)} g de proteína hoy.`;
  return {
    has: mealsToday > 0 || week.some((d) => d.protein > 0),
    headline,
    detail: goal
      ? `${kindLabel || 'Hoy'}: meta ${Math.round(targets.kcal.target)} kcal y ${goal} g de proteína. Promedio de la semana: ${avg} g.`
      : 'Anota tu peso en Perfil para calcular tus metas del día.',
    today: {
      kcal: Math.round(totals?.kcal || 0), protein: Math.round(p), carbs: Math.round(totals?.carbsG || 0), fat: Math.round(totals?.fatG || 0),
    },
    targets: targets ? {
      kcal: targets.kcal?.target || null, protein: goal, carbs: targets.carbsG?.target || null, fat: targets.fatG?.target || null,
    } : null,
    week: week.map((d) => ({ date: d.date, protein: Math.round(d.protein || 0) })),
    weekAvgProtein: avg,
    mealsToday,
  };
}

// ───── Recuperación ─────

/**
 * Preparación 0–100 estimada con lo que hay (sin reloj): carga de carrera
 * (ACWR), sensación y dolor de los últimos días, horas de sueño anotadas y
 * si ayer fue duro. Devuelve los factores para explicarla.
 * input: { risk (assessInjuryRisk), checks: DailyCheck[] recientes (desc),
 *          sleepHours, yesterdayHard, load14: [{date, min}] }
 */
function recoveryView({ risk, checks = [], sleepHours = null, yesterdayHard = false, load14 = [] }) {
  let score = 80;
  const factors = [];
  const add = (delta, text, kind) => {
    score += delta;
    factors.push({ delta, text, kind });
  };
  // Con menos de 4 semanas de carreras la carga no se puede comparar.
  const acwr = risk && risk.level !== 'unknown' ? risk.acwr : null;
  if (risk?.level === 'unknown') factors.push({ delta: 0, text: 'Aún no hay 4 semanas de carreras para medir tu carga', kind: 'info' });
  if (acwr != null) {
    if (acwr > 1.5) add(-25, `Corriste mucho más que tu media (carga ${String(acwr).replace('.', ',')}×)`, 'load');
    else if (acwr > 1.3) add(-12, `Carga alta esta semana (${String(acwr).replace('.', ',')}×)`, 'load');
    else if (acwr >= 0.8) add(5, 'Carga equilibrada con tus últimas semanas', 'load');
    else add(0, 'Semana más suave que tu media', 'load');
  }
  const recent = checks.slice(0, 3).filter((c) => c.feeling);
  if (recent.length) {
    const f = recent.reduce((a, c) => a + c.feeling, 0) / recent.length;
    const d = Math.round((f - 3) * 6);
    if (d) add(d, d > 0 ? 'Te has sentido bien estos días' : 'Has terminado cansado estos días', 'feeling');
  }
  const pain = Math.max(0, ...checks.slice(0, 3).map((c) => c.pain?.level || 0));
  if (pain >= 4) add(-25, `Dolor en ${pain}/10: mejor descanso o fisio`, 'pain');
  else if (pain >= 2) add(-10, `Molestia en ${pain}/10: vigílala`, 'pain');
  if (checks.slice(0, 2).some((c) => c.reason === 'sick')) add(-30, 'Estuviste enfermo: 48 h sin síntomas antes de exigirte', 'sick');
  if (sleepHours != null) {
    if (sleepHours < 6) add(-10, `Duermes ${String(sleepHours).replace('.', ',')} h: poco para recuperar`, 'sleep');
    else if (sleepHours >= 7.5) add(5, `Duermes ${String(sleepHours).replace('.', ',')} h`, 'sleep');
  }
  if (yesterdayHard) add(-5, 'Ayer fue un día exigente', 'load');
  score = Math.max(0, Math.min(100, Math.round(score)));
  const level = score >= 75 ? 'good' : score >= 50 ? 'ok' : 'low';
  const known = factors.some((f) => f.kind !== 'info');
  return {
    has: known,
    score,
    level,
    headline: !known
      ? 'Aún no hay datos para estimar tu recuperación.'
      : level === 'good' ? `La recuperación va bien. Preparación ${score}.` : level === 'ok' ? `Recuperación a medias. Preparación ${score}.` : `Toca recuperar. Preparación ${score}.`,
    detail: !known
      ? 'Responde «¿cómo te fue?» al coach (el botón de la derecha) y corre unos días: con eso se calcula.'
      : level === 'good' ? 'Puedes hacer la sesión que toca.' : level === 'ok' ? 'Haz la sesión, pero sin forzar el ritmo.' : 'Hoy, suave o descanso.',
    factors,
    acwr,
    acuteKm: risk?.acuteKm ?? 0,
    load14,
    estimated: true,
  };
}

/** Frase del estado de forma (frescura TSB y carga aguda/crónica). */
function formText({ tsb, form, acwr, status }) {
  const headline = {
    fresh: 'Estás fresco: buen momento para apretar.',
    neutral: 'Forma estable: carga y descanso en equilibrio.',
    productive: 'Estás asimilando carga: cansancio normal.',
    overreached: 'Mucha fatiga acumulada: baja un poco.',
  }[form] || 'Forma estable.';
  const load = status === 'building'
    ? 'Aún junta historial para medir el riesgo de lesión (21 días).'
    : status === 'danger'
      ? `Subiste la carga muy rápido (${acwr}× tu media): riesgo de lesión alto.`
      : status === 'caution'
        ? `Carga en aumento (${acwr}× tu media): vigila molestias.`
        : status === 'detraining'
          ? `Entrenas menos que tu media (${acwr}×): estás perdiendo forma.`
          : `Carga en zona segura (${acwr}× tu media).`;
  return { headline, detail: `Frescura ${tsb > 0 ? '+' : ''}${tsb}. ${load}` };
}

module.exports = {
  MUSCLES, planView, muscleView, musclesFor, hardSets, runView, hrDrift, nutritionView, recoveryView, formText, addDays, localDay, fmtPace, fmtTime,
};
