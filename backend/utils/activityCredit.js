// Cuánto paga al monedero un día de actividad. Reglas en docs/WALLET.md.
//
// - Los pasos pagan 1 a 1, como siempre.
// - Correr, trail, montaña y caminar pagan por km. Para no pagar dos veces la
//   misma distancia, de los pasos del día se descuentan los de esa actividad
//   (STEPS_PER_KM por km): ninguna tarifa a pie baja de STEPS_PER_KM, así que
//   subir una actividad nunca reduce lo que paga el día.
// - Bici, natación y gimnasio no generan pasos: siempre suman.
// - Lo escrito a mano paga hasta MANUAL_CAP por día; lo medido, completo.
// - El día no pasa de DAILY_CAP, salvo que los pasos solos ya lo superen.

const CREDIT_PER_KM = { run: 1500, trail: 1800, hike: 1500, walk: 1300, ride: 300, swim: 4000 };
const FOOT_SPORTS = ['run', 'trail', 'hike', 'walk'];
const STEPS_PER_KM = 1300;
const GYM_CREDIT = 500;
const GYM_MAX_PER_DAY = 2;
const DAILY_CAP = 30000;
const MANUAL_CAP = 5000;
// Solo pagan las actividades recientes: importar el historial de Strava de
// hace meses no debe inflar el saldo.
const WINDOW_DAYS = 30;

function kmBySport(items) {
  const out = {};
  for (const it of items || []) {
    const km = Number(it.km) || 0;
    if (km <= 0 || !CREDIT_PER_KM[it.sport]) continue;
    out[it.sport] = (out[it.sport] || 0) + km;
  }
  return out;
}

function payOf(km) {
  let pay = 0;
  for (const [sport, n] of Object.entries(km)) pay += n * CREDIT_PER_KM[sport];
  return pay;
}

/**
 * Crédito de un día.
 *   steps    pasos registrados ese día
 *   live     carreras en vivo            [{ sport, km }]
 *   sessions sesiones medidas (Strava, .gpx, .fit) [{ sport, km }]
 *   manual   sesiones escritas a mano    [{ sport, km }]
 *   workouts entrenamientos de gimnasio
 * La misma salida grabada en vivo y también importada cuenta una vez: por
 * deporte se toma el mayor de los dos totales.
 */
function dayCredit({ steps = 0, live = [], sessions = [], manual = [], workouts = 0 } = {}) {
  const stepCount = Math.max(0, Math.floor(Number(steps) || 0));

  const manualKm = kmBySport(manual);
  const manualPay = payOf(manualKm);
  const scale = manualPay > MANUAL_CAP ? MANUAL_CAP / manualPay : 1;

  const liveKm = kmBySport(live);
  const sessionKm = kmBySport(sessions);
  for (const [sport, n] of Object.entries(manualKm)) {
    sessionKm[sport] = (sessionKm[sport] || 0) + n * scale;
  }

  const km = {};
  for (const sport of Object.keys(CREDIT_PER_KM)) {
    const n = Math.max(liveKm[sport] || 0, sessionKm[sport] || 0);
    if (n > 0) km[sport] = n;
  }

  const footKm = FOOT_SPORTS.reduce((sum, s) => sum + (km[s] || 0), 0);
  const gym = Math.min(GYM_MAX_PER_DAY, Math.max(0, Math.floor(Number(workouts) || 0))) * GYM_CREDIT;
  const activity = Math.floor(payOf(km) + gym);
  const paidSteps = Math.max(0, stepCount - Math.round(footKm * STEPS_PER_KM));
  const credit = Math.max(stepCount, Math.min(DAILY_CAP, paidSteps + activity));

  return { credit, paidSteps, activity };
}

const dots = (n) => String(n).replace(/\B(?=(\d{3})+(?!\d))/g, '.');

/** Letra pequeña de «¿Cómo se gana?» (con las cifras de arriba). */
function earnNotes() {
  return [
    'Al correr, hacer trail o montaña se paga por kilómetro y no por los pasos de esa salida: la misma distancia no se cobra dos veces.',
    `Una actividad escrita a mano paga hasta ${dots(MANUAL_CAP)} al día; las medidas (en vivo, Strava, .gpx o .fit), completo.`,
    `Tope: ${dots(DAILY_CAP)} al día sumando actividades.`,
  ];
}

/** Lo que el monedero enseña en «¿Cómo se gana?». */
function earnRules() {
  const perKm = (n) => `${dots(n)} por km`;
  return [
    { key: 'steps', label: 'Pasos', value: '1 por paso' },
    { key: 'walk', label: 'Caminar', value: `${perKm(CREDIT_PER_KM.walk)} o tus pasos` },
    { key: 'run', label: 'Correr', value: perKm(CREDIT_PER_KM.run) },
    { key: 'trail', label: 'Trail', value: perKm(CREDIT_PER_KM.trail) },
    { key: 'hike', label: 'Montaña', value: perKm(CREDIT_PER_KM.hike) },
    { key: 'ride', label: 'Bici', value: perKm(CREDIT_PER_KM.ride) },
    { key: 'swim', label: 'Natación', value: perKm(CREDIT_PER_KM.swim) },
    { key: 'gym', label: 'Gimnasio', value: `${GYM_CREDIT} por entrenamiento (máx. ${GYM_MAX_PER_DAY} al día)` },
  ];
}

module.exports = {
  CREDIT_PER_KM, FOOT_SPORTS, STEPS_PER_KM, GYM_CREDIT, GYM_MAX_PER_DAY, DAILY_CAP, MANUAL_CAP, WINDOW_DAYS,
  dayCredit, earnRules, earnNotes,
};
