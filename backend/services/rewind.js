const { sameActivity } = require('./weekCalendar');

// Rewind: el resumen del año de cada usuario («Tu Rewind 2026»). Sale cada año
// del 1 de diciembre al 31 de enero (hora de Perú) y lo ve quien tuvo
// actividad ese año. Lógica pura, sin Mongo: routes/rewind.js trae los datos.
// Ver docs/REWIND.md.

const FIRST_YEAR = 2026;
const LIMA_TZ = -300;
// Para verlo hace falta al menos esto en el año.
const MIN_ACTIVITIES = 1;
const MIN_STEP_DAYS = 7;

const FOOT = new Set(['run', 'trail', 'walk', 'hike']);
const MONTHS = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const WEEKDAYS = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado'];
const SPORT_NAMES = { run: 'Correr', trail: 'Trail', ride: 'Bici', swim: 'Natación', walk: 'Caminata', hike: 'Senderismo', gym: 'Gimnasio', other: 'Otros' };

// Distancias por carretera desde Lima, aproximadas (para «es como ir de…»).
const PERU_TRIPS = [
  { km: 60, to: 'Lima a Chilca' },
  { km: 150, to: 'Lima a Cañete' },
  { km: 300, to: 'Lima a Ica' },
  { km: 560, to: 'Lima a Trujillo' },
  { km: 770, to: 'Lima a Chiclayo' },
  { km: 1010, to: 'Lima a Arequipa' },
  { km: 1100, to: 'Lima a Cusco' },
  { km: 1300, to: 'Lima a Tacna' },
  { km: 2600, to: 'Tumbes a Tacna, de punta a punta del Perú' },
];

const WARMUP = /calentamiento|warm[- ]?up|movilidad|estiramiento/i;

const round = (n, d = 0) => Math.round(n * 10 ** d) / 10 ** d;
const local = (date, tz) => new Date(new Date(date).getTime() + tz * 60000);
const dayKey = (date, tz) => local(date, tz).toISOString().slice(0, 10);

/** Año de Rewind visible ahora: en diciembre el que termina, en enero el
 *  anterior; el resto del año, ninguno (null). */
function currentRewindYear(now = new Date()) {
  const l = local(now, LIMA_TZ);
  const month = l.getUTCMonth();
  const year = month === 11 ? l.getUTCFullYear() : month === 0 ? l.getUTCFullYear() - 1 : null;
  return year !== null && year >= FIRST_YEAR ? year : null;
}

/** ¿Se puede abrir el Rewind de [year]? Los pasados siempre; el del año en
 *  curso solo desde el 1 de diciembre. */
function yearAvailable(year, now = new Date()) {
  if (!Number.isInteger(year) || year < FIRST_YEAR) return false;
  const current = currentRewindYear(now);
  const lastClosed = local(now, LIMA_TZ).getUTCFullYear() - 1;
  return year <= lastClosed || year === current;
}

/** Inicio y fin del año [year] en hora local ([tz] = minutos respecto a UTC). */
function yearRange(year, tz = LIMA_TZ) {
  return {
    from: new Date(Date.UTC(year, 0, 1) - tz * 60000),
    to: new Date(Date.UTC(year + 1, 0, 1) - tz * 60000),
  };
}

/** Lo que se cuenta como una actividad (carrera de la app, Strava/.gpx/manual
 *  o gimnasio), sin las repetidas entre la app y Strava. */
function activities({ runs = [], trainings = [], workouts = [] }) {
  const list = [];
  for (const r of runs) {
    const km = Number(r.totalDistance) || 0;
    list.push({
      kind: r.sport || 'run',
      at: r.startedAt,
      km,
      sec: r.avgPace ? Math.round(r.avgPace * km * 60) : 0,
      elevation: Number(r.rewindShape?.gain) || 0,
      code: r.code,
      shape: r.rewindShape?.points?.length ? r.rewindShape.points : null,
    });
  }
  for (const t of trainings) {
    const item = {
      kind: t.sport || 'run',
      at: t.startDate,
      km: (Number(t.distance) || 0) / 1000,
      sec: t.movingTime || t.elapsedTime || 0,
      elevation: Number(t.elevationGain) || 0,
      shape: t.shape?.length ? t.shape : null,
    };
    // La carrera de la app manda: tiene ruta y detalle.
    if (!list.some((a) => a.kind !== 'gym' && sameActivity(a, item))) list.push(item);
  }
  for (const w of workouts) {
    list.push({ kind: 'gym', at: w.date, km: 0, sec: w.duration || 0, elevation: 0, workout: w });
  }
  return list.filter((a) => a.at && (a.kind === 'gym' || a.km > 0 || a.sec > 0));
}

// Máximo de salidas en el póster animado (cada una con su forma).
const TIMELINE_MAX = 400;

/** Salidas del año en orden, para el póster animado: día del año (0 = 1 de
 *  enero), deporte, km, segundos, desnivel y forma normalizada (o null).
 *  Con [start] (ms UTC de la medianoche local del primer día) el día se
 *  cuenta desde ahí: lo usa el resumen del mes (services/periodSummary.js). */
function timeline(list, year, tz, start = Date.UTC(year, 0, 1)) {
  return list
    .filter((a) => a.kind !== 'gym' && a.km > 0)
    .sort((a, b) => new Date(a.at) - new Date(b.at))
    .slice(-TIMELINE_MAX)
    .map((a) => ({
      day: Math.floor((Date.parse(`${dayKey(a.at, tz)}T00:00:00Z`) - start) / 86400000),
      kind: a.kind,
      km: round(a.km, 2),
      sec: Math.round(a.sec),
      elevation: Math.round(a.elevation),
      shape: a.shape || null,
    }));
}

/** Racha más larga de días seguidos con actividad. */
function longestStreak(days) {
  const sorted = [...new Set(days)].sort();
  let best = 0;
  let run = 0;
  let prev = null;
  for (const d of sorted) {
    const t = Date.parse(`${d}T00:00:00Z`);
    run = prev !== null && t - prev === 86400000 ? run + 1 : 1;
    best = Math.max(best, run);
    prev = t;
  }
  return best;
}

/** «Es como ir de…»: el viaje más largo que entra en [km], o null. */
function tripFor(km) {
  let best = null;
  for (const trip of PERU_TRIPS) if (km >= trip.km) best = trip;
  return best ? { km: best.km, label: best.to, times: round(km / best.km, 1) } : null;
}

/** Volumen de gimnasio en kg (peso × reps de las series reales, sin
 *  calentamiento) y el ejercicio más repetido y el más pesado. */
function gymStats(workouts) {
  let volume = 0;
  const count = new Map();
  let heaviest = null;
  for (const w of workouts) {
    for (const e of w.exercises || []) {
      const name = e.exerciseName || 'Ejercicio';
      count.set(name, (count.get(name) || 0) + 1);
      const sets = e.setLogs?.length
        ? e.setLogs.filter((s) => s.type !== 'warmup')
        : [{ weightKg: e.weightKg || 0, reps: (parseInt(e.repsCompleted, 10) || 0) * (e.setsCompleted || 0) }];
      for (const s of sets) {
        const kg = Number(s.weightKg) || 0;
        volume += kg * (Number(s.reps) || 0);
        if (kg > 0 && (!heaviest || kg > heaviest.kg)) heaviest = { name, kg };
      }
    }
  }
  // El calentamiento no cuenta como «tu ejercicio del año».
  const top = [...count.entries()].filter(([n]) => !WARMUP.test(n)).sort((a, b) => b[1] - a[1])[0];
  return {
    workouts: workouts.length,
    volumeKg: Math.round(volume),
    // Un auto mediano pesa ~1,2 toneladas.
    cars: round(volume / 1200, 1),
    topExercise: top ? { name: top[0], sessions: top[1] } : null,
    heaviest,
  };
}

/** Tipo de atleta según la mezcla del año (para la última historia). */
function persona({ footKm, gymCount, rideKm, swimCount, morningShare, activeDays }) {
  if (footKm >= 50 && gymCount >= 10) return { id: 'hybrid', title: 'Atleta híbrido', text: 'Corres y levantas: lo mejor de los dos mundos.' };
  if (morningShare >= 0.6 && activeDays >= 20) return { id: 'early', title: 'Madrugador', text: 'Mientras otros duermen, tú ya terminaste.' };
  if (footKm >= 500) return { id: 'distance', title: 'Fondista', text: 'Los kilómetros largos son tu casa.' };
  if (gymCount >= 30) return { id: 'iron', title: 'De hierro', text: 'El gimnasio te conoce por tu nombre.' };
  if (rideKm >= 300) return { id: 'wheels', title: 'Rodador', text: 'Dos ruedas y la ruta por delante.' };
  if (swimCount >= 10) return { id: 'water', title: 'Pez', text: 'El agua es tu terreno.' };
  if (activeDays >= 100) return { id: 'constant', title: 'Constante', text: 'Aparecer cada semana es tu superpoder.' };
  return { id: 'starter', title: 'En marcha', text: 'Este año arrancaste. El próximo va a ser más grande.' };
}

/** ¿Tuvo actividad suficiente ese año para tener Rewind? */
function eligible(list, stepDays) {
  return list.length >= MIN_ACTIVITIES || stepDays.filter((d) => d.steps > 0).length >= MIN_STEP_DAYS;
}

/**
 * Rewind de un usuario.
 * input: { year, tz, name, runs (TrackingSession), trainings (TrainingSession),
 *          workouts (Workout), stepDays ([{ day, steps }]), records (RunRecord),
 *          cheers ({ total, fans }), clubs ([nombre]), level }
 * → null si no tuvo actividad suficiente; si no, los datos de cada historia.
 */
function buildRewind({ year, tz = LIMA_TZ, name = '', runs = [], trainings = [], workouts = [], stepDays = [], records = [], cheers = null, clubs = [], level = 0 }) {
  const list = activities({ runs, trainings, workouts });
  if (!eligible(list, stepDays)) return null;

  const days = list.map((a) => dayKey(a.at, tz));
  const foot = list.filter((a) => FOOT.has(a.kind));
  const footKm = foot.reduce((s, a) => s + a.km, 0);
  const totalKm = list.reduce((s, a) => s + a.km, 0);
  const seconds = list.reduce((s, a) => s + a.sec, 0);

  // Por deporte (km o, en gimnasio, sesiones).
  const bySport = new Map();
  for (const a of list) {
    const s = bySport.get(a.kind) || { sport: a.kind, name: SPORT_NAMES[a.kind] || SPORT_NAMES.other, count: 0, km: 0 };
    s.count += 1;
    s.km += a.km;
    bySport.set(a.kind, s);
  }
  const sports = [...bySport.values()]
    .map((s) => ({ ...s, km: round(s.km, 1) }))
    .sort((a, b) => b.count - a.count);

  // Por mes: actividades y km.
  const months = MONTHS.map((m, i) => ({ month: i + 1, name: m, count: 0, km: 0 }));
  for (const a of list) {
    const m = months[local(a.at, tz).getUTCMonth()];
    m.count += 1;
    m.km += a.km;
  }
  for (const m of months) m.km = round(m.km, 1);
  const bestMonth = [...months].sort((a, b) => b.count - a.count || b.km - a.km)[0];

  // Cuándo entrena.
  const weekday = Array(7).fill(0);
  const moments = { mañana: 0, tarde: 0, noche: 0 };
  for (const a of list) {
    const l = local(a.at, tz);
    weekday[l.getUTCDay()] += 1;
    const h = l.getUTCHours();
    moments[h >= 4 && h < 12 ? 'mañana' : h >= 12 && h < 19 ? 'tarde' : 'noche'] += 1;
  }
  const favDay = weekday.indexOf(Math.max(...weekday));
  const favMoment = Object.entries(moments).sort((a, b) => b[1] - a[1])[0][0];
  const earliest = list
    .filter((a) => a.kind !== 'gym')
    .map((a) => local(a.at, tz))
    .filter((l) => l.getUTCHours() >= 3)
    .sort((a, b) => a.getUTCHours() * 60 + a.getUTCMinutes() - (b.getUTCHours() * 60 + b.getUTCMinutes()))[0];

  // Carreras: la más larga y el mejor ritmo (≥ 3 km).
  const runsOnly = foot.filter((a) => a.kind === 'run' || a.kind === 'trail');
  const longest = [...runsOnly].sort((a, b) => b.km - a.km)[0];
  const fastest = runsOnly
    .filter((a) => a.km >= 3 && a.sec > 0)
    .map((a) => ({ ...a, pace: a.sec / 60 / a.km }))
    .filter((a) => a.pace >= 2.5 && a.pace <= 15)
    .sort((a, b) => a.pace - b.pace)[0];

  const steps = stepDays.reduce((s, d) => s + (Number(d.steps) || 0), 0);
  const bestStepDay = [...stepDays].sort((a, b) => b.steps - a.steps)[0];
  const gym = gymStats(workouts);
  const { from, to } = yearRange(year, tz);
  const yearRecords = records
    .map((r) => {
      const inYear = [{ seconds: r.seconds, achievedAt: r.achievedAt }, ...(r.history || [])]
        .filter((h) => h.achievedAt && new Date(h.achievedAt) >= from && new Date(h.achievedAt) < to);
      if (!inYear.length) return null;
      const best = inYear.sort((a, b) => a.seconds - b.seconds)[0];
      return { distance: r.distance, seconds: best.seconds, achievedAt: best.achievedAt };
    })
    .filter(Boolean)
    .sort((a, b) => a.distance - b.distance);

  return {
    year,
    name,
    level,
    totals: {
      activities: list.length,
      activeDays: new Set(days).size,
      km: round(totalKm, 1),
      footKm: round(footKm, 1),
      hours: round(seconds / 3600, 1),
      elevationM: Math.round(list.reduce((s, a) => s + a.elevation, 0)),
      longestStreak: longestStreak(days),
    },
    trip: tripFor(totalKm),
    sports,
    months,
    bestMonth: bestMonth.count ? bestMonth : null,
    when: {
      weekday: list.length ? WEEKDAYS[favDay] : null,
      moment: list.length ? favMoment : null,
      earliest: earliest ? `${String(earliest.getUTCHours()).padStart(2, '0')}:${String(earliest.getUTCMinutes()).padStart(2, '0')}` : null,
    },
    runs: runsOnly.length
      ? {
          count: runsOnly.length,
          longest: longest ? { km: round(longest.km, 2), date: dayKey(longest.at, tz), code: longest.code || null } : null,
          fastestPace: fastest ? round(fastest.pace, 2) : null,
        }
      : null,
    gym: gym.workouts ? gym : null,
    steps: steps > 0 ? { total: steps, bestDay: bestStepDay ? { date: dayKey(bestStepDay.day, tz), steps: bestStepDay.steps } : null } : null,
    records: yearRecords,
    cheers: cheers && cheers.total > 0 ? cheers : null,
    clubs,
    timeline: timeline(list, year, tz),
    persona: persona({
      footKm,
      gymCount: gym.workouts,
      rideKm: bySport.get('ride')?.km || 0,
      swimCount: bySport.get('swim')?.count || 0,
      morningShare: list.length ? moments.mañana / list.length : 0,
      activeDays: new Set(days).size,
    }),
  };
}

module.exports = {
  FIRST_YEAR, MIN_ACTIVITIES, MIN_STEP_DAYS, PERU_TRIPS, TIMELINE_MAX,
  currentRewindYear, yearAvailable, yearRange, activities, timeline, longestStreak, tripFor, gymStats, persona, buildRewind,
};
