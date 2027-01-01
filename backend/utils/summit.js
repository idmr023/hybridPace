// La Expedición: una montaña por semana que se sube entrenando. Reglas puras (sin
// base de datos); los datos los junta services/summitService.js. Ver
// docs/EXPEDICION.md.
//
// La altura se lleva como fracción 0..1 de la montaña (0 = base, 1 = cumbre) y se
// enseña en metros reales con baseM/summitM.

const WEEK_MS = 7 * 24 * 60 * 60 * 1000;

// Cuánto se sube.
const DAY_CAP = 0.2;           // un día sube como mucho un quinto: la cumbre pide ≥ 5 días activos
const FULL_DAY_POINTS = 150;   // puntos que llenan el día (≈ 8.000 pasos + un entrenamiento)
const NO_GEAR_FACTOR = 0.5;    // sin la pieza del tramo se avanza a la mitad
// Cansancio: los primeros días sin entrenar son descanso; después se baja.
const REST_DAYS = 2;
const SLIDE = 0.04;
// Duelos ganados en la semana: cada uno es un empujón extra.
const DUEL_BONUS = 0.03;
const MAX_DUEL_BONUS = 5;
// Premio en pasos por hacer cumbre, y lo que se suma por llegar entre los
// tres primeros (hace falta competencia: al menos MIN_RACE personas subiendo).
const SUMMIT_REWARD = 3000;
const PLACE_BONUS = [2000, 1000, 500];
const MIN_RACE = 3;

// Puntos por actividad de un día (los del ranking semanal, con los km de
// todos los deportes en la escala de KM_POINTS / 5).
const DAY_POINTS = {
  stepsPerPoint: 100, maxDailySteps: 30000,
  perWorkout: 50, maxWorkoutsPerDay: 2,
  perGame: 10, maxGamesPerDay: 5,
  perTest: 15, maxTestsPerDay: 3,
  perCheck: 20,                     // cumplir lo que tocaba hoy y contárselo al coach
  perDuel: 15, maxDuelsPerDay: 3,   // jugar un duelo, gane quien gane
  perKm: { run: 20, trail: 24, walk: 12, hike: 16, ride: 6, swim: 80 },
  maxKmPerDay: 50,
};

// Equipo: no hace más fuerte, permite pasar el tramo sin sufrir. Los ids son
// artículos de la tienda (walletService.CATALOG, tipo 'gear').
const GEAR = {
  gear_gorro: { id: 'gear_gorro', name: 'Gorro y cantimplora' },
  gear_impermeable: { id: 'gear_impermeable', name: 'Impermeable' },
  gear_abrigo: { id: 'gear_abrigo', name: 'Abrigo' },
  gear_crampones: { id: 'gear_crampones', name: 'Crampones' },
  gear_cuerda: { id: 'gear_cuerda', name: 'Cuerda' },
};

// Tipos de tramo: qué pieza piden y qué le pasa al avatar sin ella.
const ZONE_KINDS = {
  base: { label: 'Base', gear: null, suffer: null },
  calor: { label: 'Calor', gear: 'gear_gorro', suffer: 'suda' },
  lluvia: { label: 'Lluvia', gear: 'gear_impermeable', suffer: 'se empapa' },
  frio: { label: 'Frío', gear: 'gear_abrigo', suffer: 'tirita' },
  nieve: { label: 'Nieve', gear: 'gear_crampones', suffer: 'resbala' },
  pared: { label: 'Pared empinada', gear: 'gear_cuerda', suffer: 'resbala' },
};

// Montañas (todas del Perú). `zones`: tramos de abajo arriba; `to` = dónde acaba.
// `stops`: paradas, una al final de cada tramo menos el último. Para seguir hay
// que moverse de verdad (`game`) o hacer una tarea de la app (TASKS).
const MOUNTAINS = [
  {
    key: 'huascaran', name: 'Huascarán', place: 'Áncash', kind: 'nevado', baseM: 3050, summitM: 6768,
    zones: [{ kind: 'base', to: 0.25 }, { kind: 'frio', to: 0.5 }, { kind: 'nieve', to: 0.8 }, { kind: 'pared', to: 1 }],
    stops: [
      { at: 0.25, game: 'balance', title: 'La cornisa helada', text: 'El paso es angosto y sopla viento. Quédate en un pie sin moverte.' },
      { at: 0.5, game: 'jump', title: 'Las grietas del glaciar', text: 'El hielo está abierto. Salta cada grieta.' },
      { at: 0.8, game: 'march', title: 'El muro de hielo', text: 'Sube escalón por escalón: marcha en tu sitio levantando las rodillas.' },
    ],
  },
  {
    key: 'cerro_blanco', name: 'Gran Duna', place: 'Nazca', kind: 'duna', baseM: 620, summitM: 2078,
    zones: [{ kind: 'base', to: 0.3 }, { kind: 'calor', to: 0.75 }, { kind: 'pared', to: 1 }],
    stops: [
      { at: 0.3, game: 'march', title: 'El arenal', text: 'La arena se hunde. Marcha en tu sitio para no quedarte.' },
      { at: 0.75, game: 'jump', title: 'Las crestas de arena', text: 'Salta de cresta en cresta.' },
    ],
  },
  {
    key: 'misti', name: 'Misti', place: 'Arequipa', kind: 'volcan', baseM: 3415, summitM: 5822,
    zones: [{ kind: 'base', to: 0.2 }, { kind: 'calor', to: 0.5 }, { kind: 'pared', to: 0.8 }, { kind: 'frio', to: 1 }],
    stops: [
      { at: 0.2, game: 'march', title: 'El camino de ceniza', text: 'El suelo resbala. Marcha en tu sitio con paso firme.' },
      { at: 0.5, game: 'jump', title: 'Las rocas sueltas', text: 'Hay rocas en el camino. Salta cada una.' },
      { at: 0.8, game: 'balance', title: 'El filo del cráter', text: 'Queda poco y el borde es angosto. Quédate en un pie sin moverte.' },
    ],
  },
  {
    key: 'machu_picchu', name: 'Montaña Machu Picchu', place: 'Cusco', kind: 'selva', baseM: 2430, summitM: 3082,
    zones: [{ kind: 'base', to: 0.3 }, { kind: 'lluvia', to: 0.7 }, { kind: 'pared', to: 1 }],
    stops: [
      { at: 0.3, game: 'jump', title: 'Las piedras del río', text: 'El río viene crecido. Salta de piedra en piedra.' },
      { at: 0.7, game: 'march', title: 'Las escaleras incas', text: 'Son muchas y empinadas. Marcha en tu sitio levantando las rodillas.' },
    ],
  },
  {
    key: 'vinicunca', name: 'Vinicunca', place: 'Cusco', kind: 'puna', baseM: 4480, summitM: 5200,
    zones: [{ kind: 'base', to: 0.25 }, { kind: 'lluvia', to: 0.55 }, { kind: 'frio', to: 1 }],
    stops: [
      { at: 0.25, game: 'jump', title: 'El bofedal', text: 'El pasto está lleno de agua. Salta los charcos.' },
      { at: 0.55, game: 'balance', title: 'El filo de colores', text: 'Los dos lados caen. Quédate en un pie sin moverte.' },
    ],
  },
  {
    key: 'alpamayo', name: 'Alpamayo', place: 'Áncash', kind: 'nevado', baseM: 4300, summitM: 5947,
    zones: [{ kind: 'base', to: 0.15 }, { kind: 'frio', to: 0.4 }, { kind: 'nieve', to: 0.7 }, { kind: 'pared', to: 1 }],
    stops: [
      { at: 0.15, game: 'march', title: 'La morrena', text: 'Puras piedras. Marcha en tu sitio con paso firme.' },
      { at: 0.4, game: 'balance', title: 'El puente de nieve', text: 'Es delgado: pasa despacio. Quédate en un pie sin moverte.' },
      { at: 0.7, game: 'jump', title: 'Las grietas', text: 'El hielo está abierto. Salta cada grieta.' },
    ],
  },
];

// Juegos de las paradas: se juegan con el cuerpo (el celular siente el movimiento).
const GAMES = { jump: { goal: 8 }, march: { goal: 40 }, balance: { goal: 20 } };

// Tareas: la otra forma de pasar una parada, con lo que la app ya tiene. `need`
// veces en la semana. `feature`: solo si la cuenta usa esa función.
const TASKS = {
  poster: { title: 'Crea un afiche', text: 'Arma uno con una carrera o una foto y compártelo o guárdalo.', need: 1, place: 'posters' },
  food: { title: 'Anota lo que comes o bebes', text: 'Una comida o un vaso de agua, en 2 días distintos.', need: 2, place: 'nutrition', feature: 'nutrition' },
  test: { title: 'Haz una prueba personal', text: 'Flexiones, plancha o la que quieras: mide tu marca.', need: 1, place: 'tests', feature: 'steps' },
  checkin: { title: 'Cuéntale al coach cómo te fue', text: 'Responde en 2 días distintos de esta semana.', need: 2, place: 'coach' },
  cheer: { title: 'Anima a 2 personas', text: 'Toca a alguien en la montaña y mándale ánimo.', need: 2, place: 'summit', feature: 'steps' },
  duel: { title: 'Entra a un duelo', text: 'Lanza uno o acepta el de otra persona.', need: 1, place: 'duels', feature: 'steps' },
};

/** Montaña de la semana que empieza en `weekStart`: rotan en orden. */
function mountainForWeek(weekStart) {
  const index = Math.floor(new Date(weekStart).getTime() / WEEK_MS);
  return MOUNTAINS[((index % MOUNTAINS.length) + MOUNTAINS.length) % MOUNTAINS.length];
}

/** Tramos con su inicio, su fin y la pieza que piden. */
function zonesOf(mountain) {
  let from = 0;
  return mountain.zones.map((z) => {
    const kind = ZONE_KINDS[z.kind];
    const zone = { kind: z.kind, label: kind.label, from, to: z.to, gear: kind.gear, suffer: kind.suffer };
    from = z.to;
    return zone;
  });
}

function zoneAt(zones, frac) {
  return zones.find((z) => frac < z.to) || zones[zones.length - 1];
}

/** Piezas que pide una montaña, de abajo arriba y sin repetir. */
function gearFor(mountain) {
  return [...new Set(zonesOf(mountain).map((z) => z.gear).filter(Boolean))];
}

/** Puntos de un día: { steps, workouts, games, tests, checks, duels, km: { run: 5, … } }. */
function dayPoints(day = {}) {
  const P = DAY_POINTS;
  const n = (v) => Math.max(0, Number(v) || 0);
  let kmLeft = P.maxKmPerDay;
  let kmPoints = 0;
  // Los km de más valor primero, para que el tope diario no castigue al que nada.
  const sports = Object.keys(day.km || {}).filter((s) => P.perKm[s]).sort((a, b) => P.perKm[b] - P.perKm[a]);
  for (const sport of sports) {
    const km = Math.min(kmLeft, n(day.km[sport]));
    kmPoints += km * P.perKm[sport];
    kmLeft -= km;
  }
  return Math.floor(Math.min(n(day.steps), P.maxDailySteps) / P.stepsPerPoint)
    + Math.min(Math.floor(n(day.workouts)), P.maxWorkoutsPerDay) * P.perWorkout
    + Math.min(Math.floor(n(day.games)), P.maxGamesPerDay) * P.perGame
    + Math.min(Math.floor(n(day.tests)), P.maxTestsPerDay) * P.perTest
    + (n(day.checks) > 0 ? P.perCheck : 0)
    + Math.min(Math.floor(n(day.duels)), P.maxDuelsPerDay) * P.perDuel
    + Math.floor(kmPoints);
}

/** Sube `budget` desde `frac`; en los tramos sin su pieza rinde la mitad. */
function advance(frac, budget, zones, owned) {
  let left = budget;
  let at = frac;
  while (left > 1e-9 && at < 1) {
    const zone = zoneAt(zones, at);
    const factor = !zone.gear || owned.has(zone.gear) ? 1 : NO_GEAR_FACTOR;
    const room = zone.to - at;
    if (left * factor < room) return at + left * factor;
    left -= room / factor;
    at = zone.to;
  }
  return Math.min(1, at);
}

/** Campamento: el inicio del tramo más alto al que se llegó. De ahí no se baja. */
function campFloor(zones, peak) {
  return peak >= 1 ? 1 : zoneAt(zones, peak).from;
}

/**
 * Recorre la semana día a día.
 *   days       [{ key: 'YYYY-MM-DD', points, duelWins, done }] de lunes a hoy;
 *              `done` = el día ya terminó (hoy no baja a nadie todavía)
 *   gearSince  { gear_abrigo: 'YYYY-MM-DD' }: desde qué día se tiene cada pieza
 *   idleBefore días seguidos sin entrenar justo antes del lunes
 */
function climb({ mountain, days = [], gearSince = {}, idleBefore = 0 }) {
  const zones = zonesOf(mountain);
  let frac = 0;
  let peak = 0;
  let idle = Math.max(0, idleBefore);
  let summitDay = null;
  let duelBonusLeft = MAX_DUEL_BONUS;
  let points = 0;
  for (const day of days) {
    const owned = new Set(Object.keys(gearSince).filter((g) => gearSince[g] && gearSince[g] <= day.key));
    const wins = Math.min(duelBonusLeft, Math.max(0, day.duelWins || 0));
    points += day.points || 0;
    if (summitDay) continue; // la bandera ya está puesta: no se baja
    if ((day.points || 0) > 0 || wins > 0) {
      idle = 0;
      frac = advance(frac, Math.min(DAY_CAP, ((day.points || 0) / FULL_DAY_POINTS) * DAY_CAP), zones, owned);
      frac = Math.min(1, frac + wins * DUEL_BONUS);
      duelBonusLeft -= wins;
    } else if (day.done) {
      idle += 1;
      if (idle > REST_DAYS) frac = Math.max(campFloor(zones, peak), frac - SLIDE);
    }
    peak = Math.max(peak, frac);
    if (frac >= 1 - 1e-9) {
      frac = 1;
      summitDay = day.key;
    }
  }
  const zone = zoneAt(zones, frac);
  const ownedNow = new Set(Object.keys(gearSince).filter((g) => gearSince[g]));
  return {
    frac,
    peak,
    points,
    altitudeM: Math.round(mountain.baseM + frac * (mountain.summitM - mountain.baseM)),
    zone: zone.kind,
    summited: !!summitDay,
    summitDay,
    idleDays: summitDay ? 0 : idle,
    fatigued: !summitDay && idle > REST_DAYS,
    // Sufre: está en un tramo que pide una pieza que no tiene.
    suffering: !summitDay && !!zone.gear && !ownedNow.has(zone.gear),
    missingGear: !summitDay && zone.gear && !ownedNow.has(zone.gear) ? zone.gear : null,
  };
}

/**
 * Último día en que entrenar evita que el avatar empiece a bajar (para el aviso
 * de la app), o null si no hay nada que avisar: ya hizo cumbre, ya está bajando,
 * no tiene altura que perder o la semana acaba antes.
 *   state     salida de climb(), con los días de hoy incluidos
 *   dayKeys   los 7 días de la semana, de lunes a domingo
 */
function lastRestDay({ mountain, state, todayKey, dayKeys }) {
  if (state.summited || state.fatigued) return null;
  if (state.frac <= campFloor(zonesOf(mountain), state.peak) + 1e-9) return null;
  const today = dayKeys.indexOf(todayKey);
  // Hoy activo (idle 0): descansa REST_DAYS días enteros desde mañana. Si no,
  // ya gastó `idleDays` y hoy es uno más.
  const left = REST_DAYS - state.idleDays + (state.todayActive ? 1 : 0);
  const key = dayKeys[today + left];
  // Lo que se baja al acabar el domingo ya no cuenta: el lunes cambia la montaña.
  return today < 0 || !key || key === dayKeys[dayKeys.length - 1] ? null : key;
}

/** Forma del avatar (0 a 4) según los días con actividad de los últimos 28. */
function bodyStage(activeDays) {
  const d = Math.max(0, activeDays || 0);
  if (d >= 22) return 4;
  if (d >= 16) return 3;
  if (d >= 10) return 2;
  if (d >= 4) return 1;
  return 0;
}

/** Tarea de una parada: cambia cada semana y nunca se repite en la misma montaña. */
function taskFor({ weekStart, stop, features = [], company = 0 }) {
  const usable = Object.keys(TASKS).filter((id) => (!TASKS[id].feature || features.includes(TASKS[id].feature))
    && (id !== 'cheer' || company >= TASKS.cheer.need));
  const week = Math.floor(new Date(weekStart).getTime() / WEEK_MS);
  return usable[(week * 3 + stop) % usable.length];
}

const BEFORE_STOP = 0.004; // de pie junto a la parada, aún en el tramo de abajo

/**
 * Aplica las paradas a la salida de climb(): si llegó a una que no pasó, espera
 * ahí. Nada se pierde: lo que siga entrenando se guarda y lo sube de golpe al
 * pasarla (`waitingM`, metros guardados).
 *   passed  { [parada]: 'YYYY-MM-DD' } día en que pasó cada una
 */
function applyStops({ mountain, state, passed = {}, gearSince = {} }) {
  const stops = mountain.stops || [];
  const index = stops.findIndex((s, i) => state.frac >= s.at - 1e-9 && !passed[i]);
  if (index < 0) {
    if (!state.summited) return { ...state, stop: null, waitingM: 0 };
    // Llegó arriba el día que abrió el último paso, no el que juntó los puntos.
    const last = stops.map((_, i) => passed[i]).sort().pop();
    return { ...state, summitDay: last && last > state.summitDay ? last : state.summitDay, stop: null, waitingM: 0 };
  }
  const frac = stops[index].at - BEFORE_STOP;
  const zone = zoneAt(zonesOf(mountain), frac);
  const altitudeM = Math.round(mountain.baseM + frac * (mountain.summitM - mountain.baseM));
  const missing = zone.gear && !gearSince[zone.gear] ? zone.gear : null;
  return {
    ...state, frac, altitudeM, zone: zone.kind, summited: false, summitDay: null,
    suffering: !!missing, missingGear: missing,
    stop: index, waitingM: Math.max(0, state.altitudeM - altitudeM),
  };
}

/**
 * Orden en la montaña: más alto primero. En la cumbre gana quien llegó antes; si
 * fue el mismo día, quien plantó antes su bandera (`plantedAt`).
 */
function rankClimbers(climbers) {
  const planted = (c) => (c.plantedAt ? new Date(c.plantedAt).getTime() : Infinity);
  const before = (x, y) => (x === y ? 0 : x - y); // Infinity - Infinity no es un número
  return [...climbers].sort((a, b) =>
    b.frac - a.frac
    || String(a.summitDay || '9').localeCompare(String(b.summitDay || '9'))
    || before(planted(a), planted(b))
    || (b.points || 0) - (a.points || 0)
    || String(a.id).localeCompare(String(b.id)));
}

/** Premio extra por el puesto, si hay con quién competir. */
function placeBonus(position, racers) {
  return racers >= MIN_RACE ? PLACE_BONUS[position - 1] || 0 : 0;
}

module.exports = {
  PLACE_BONUS, MIN_RACE, GAMES, TASKS, taskFor, applyStops, placeBonus,
  DAY_CAP, FULL_DAY_POINTS, NO_GEAR_FACTOR, REST_DAYS, SLIDE, DUEL_BONUS, MAX_DUEL_BONUS, SUMMIT_REWARD,
  DAY_POINTS, GEAR, ZONE_KINDS, MOUNTAINS,
  mountainForWeek, zonesOf, zoneAt, gearFor, dayPoints, advance, campFloor, climb, lastRestDay, bodyStage, rankClimbers,
};
