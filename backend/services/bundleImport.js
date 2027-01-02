// Importación unificada: el usuario copia un prompt, se lo da a su IA
// (ChatGPT, Claude, Gemini…) junto con su plan / rutina tal como la tenga
// (foto, PDF, hoja, texto) y pega aquí la respuesta: un JSON con tres partes
// opcionales que se separan solas:
//   plan → plan de carrera día a día (un día puede llevar también "gym")
//   gym  → rutinas de gimnasio (pasan por el emparejado con el catálogo)
//   runs → rutinas de resistencia reutilizables: correr, trail, bici, natación
//   nutrition → plan de comidas por tipo de día + gel (Sprint 9, docs/NUTRITION.md)
// Si lo pegado no es JSON se intenta como antes: filas de hoja (plan) o CSV
// de rutinas. Funciones puras; la ruta (routes/importBundle.js) guarda.
// Ver docs/PANEL.md.

const { parsePlanTable, findDate, typeOf, buildImportedPlan, yearFor } = require('./planImport');
const routineCsv = require('./routineCsv');
const { readJson, looksLikeJson } = require('../utils/looseJson');
const { sanitizeWorkout, estimate } = require('./runWorkouts');
const { listOf, parseDrill, kindOfText, isGeneric } = require('./drillList');
const { readKm, readMinutes, distanceFromTexts, soundsLikeRun, runsWithoutKm, roundKm, EASY_PACE, STEP_SEC, MIN_KM, MAX_KM } = require('../utils/sessionKm');
const { normalizeNutritionPlan } = require('../utils/nutritionStats');

const PLAN_TYPES = ['easy', 'long', 'tempo', 'intervals', 'quality', 'technique', 'recovery', 'race'];
const TYPE_ALIASES = {
  suave: 'easy', rodaje: 'easy', fondo: 'long', largo: 'long', series: 'quality', intervalos: 'intervals',
  calidad: 'quality', cuestas: 'quality', fartlek: 'quality', hills: 'quality', tecnica: 'technique',
  regenerativo: 'recovery', recuperacion: 'recovery', carrera: 'race', competencia: 'race',
};
const TITLE = { race: 'Carrera', long: 'Fondo', tempo: 'Tempo', quality: 'Calidad', intervals: 'Series', technique: 'Técnica + suave', recovery: 'Regenerativo', easy: 'Rodaje suave' };
const MAX_SESSIONS = 400;
const MAX_RUNS = 30;
const MAX_NOTES = 400; // detalle de un día del plan
const MAX_STEPS = 60; // pasos por rutina (el mismo de sanitizeWorkout)

const str = (v, max) => (v == null ? '' : String(v).trim().slice(0, max));
function num(v, lo, hi) {
  if (v == null || v === '') return null;
  const n = typeof v === 'number' ? v : parseFloat(String(v).replace(',', '.'));
  return Number.isFinite(n) && n >= lo && n <= hi ? n : null;
}
const norm = (s) => routineCsv.norm(s);

// ───── Prompt ─────

// Cada cosa va a UNA sola parte: correr con km → plan; fuerza/core → gym;
// técnica de carrera (skipping, talones, rodillas arriba…) → runs con pasos
// drill. Lo que se aguanta por tiempo lleva "seconds" (cuenta atrás en la app).
const PROMPT_CLASSIFY = `- Clasifica cada ejercicio en UNA sola parte, sin repetirlo:
  · Correr, trotar o competir, tenga o no una distancia exacta → "plan" (y si es una sesión de series que repito, también en "runs").
  · Fuerza, core, movilidad o pliometría en gimnasio o en casa (sentadilla, plancha, abdominales, puente, saltos al cajón) → "gym".
  · Técnica de carrera (skipping, talones al glúteo, rodillas arriba, pasos al muslo, zancada con rodilla al frente, carioca, multisaltos, progresivos o aceleraciones, braceo) → "runs" con pasos kind "drill", NUNCA en "gym". Si ese día es de técnica, TODOS sus ejercicios van juntos en esa rutina (también saltos, zancadas o plancha), sin repartirlos entre "runs" y "gym".
- Lo que se aguanta por tiempo (plancha, isométricos, sentadilla en pared, skipping 20 s) lleva "seconds" (número de segundos) en vez de repeticiones: la app le pone cuenta atrás.`;

// El plan entra entero aunque ya haya empezado: quien llega de otra app a mitad
// del entrenamiento trae también las semanas que ya pasaron.
const PROMPT_PLAN_DATES = `- Pasa el plan COMPLETO, desde su primer día hasta el último, aunque ya haya empezado y haya días que ya pasaron (puedo venir de otra app a mitad del plan). NO empieces desde hoy ni recortes o resumas semanas.
- Fechas en formato AAAA-MM-DD. Si mi plan no trae fechas ("semana 1, lunes"), calcúlalas en este orden: 1) si digo en qué semana voy, esa es la semana de hoy y las anteriores van antes; 2) si trae la fecha de la carrera, la última semana es la de la carrera y cuentas hacia atrás; 3) si no hay nada de eso, la semana 1 empieza el próximo lunes.
`;

const PROMPT_PARTS = {
  plan: `- "plan": mi plan de carrera día a día. Solo los días en que corro, más los días solo de gimnasio (con "gym" y sin km). En cada día pon en "gym" el nombre EXACTO de la rutina de gimnasio que toca ese día (el mismo "name" que en "gym"), y en "run" el nombre exacto de la rutina de correr si ese día hay técnica o series. Omite los días de descanso.
  type: easy (rodaje suave), long (fondo), tempo, intervals (series), quality (cuestas, fartlek, calidad), technique (técnica + trote), recovery (regenerativo), race (la carrera objetivo).
  km: la distancia total como número, solo si mi plan la dice. Si es un rango o aproximada, ponla como texto ("8-10", "aprox 8").
  Muchos entrenos NO tienen km exactos (series, cuestas, fartlek, escaleras, técnica, por tiempo o contando pasos): no omitas ese día ni inventes los km. Pon "km": null, "min" con la duración total en minutos si la dice, y el detalle completo en "notes" ("15 min suave + 6x800 a 4:30 rec 2' + 10 min suave") o en su rutina "run". La app calcula los km aproximados.
  Un entreno de correr NO es una carrera: race solo para competencias; un entreno fuerte o con estructura (series, tempo, cuestas, fartlek) va como intervals, tempo o quality, con su rutina en "run".
  Si un día tiene una parte en el gimnasio y otra al aire libre, van en el MISMO día: la parte de correr en km y "run", la de gimnasio en "gym". Lo que se hace afuera sin ser correr (escaleras, circuito en el parque, técnica, multisaltos) va como rutina de técnica (pasos drill) nombrada en "run"; la fuerza con peso o máquinas, en "gym".
  Si mi plan marca qué días ya hice, pon en esos días "done": true y en "doneKm" los km que corrí de verdad (o null). Si no lo dice, no pongas ninguno de los dos.`,
  gym: `- "gym": cada rutina de gimnasio (una por día distinto) con sus ejercicios en el orden en que se hacen. Cada ejercicio:
  · name: nombre común en español, un solo ejercicio, con el material si cambia el ejercicio ("Press de banca con barra", "Remo con mancuerna", "Sentadilla búlgara", "Jalón al pecho en polea"). Sin marcas, sin números de serie ni explicaciones en el nombre.
  · sets: número de series de trabajo (entero).
  · reps: "10", rango "8-10" (la app sube el peso al llegar arriba del rango) o "al fallo". Si cada serie lleva reps o pesos distintos (pirámide 12-10-8), pon "sets" como lista: [{ "reps": 12, "weightKg": 40 }, { "reps": 10, "weightKg": 45 }, { "reps": 8, "weightKg": 50 }].
  · seconds: para lo que va por tiempo (plancha, isométricos, cardio en máquina: 10 min = 600), en vez de reps.
  · weightKg: peso de cada serie en kg (número). Si está en libras, conviértelo a kg. Con mancuernas, el peso de una. null si es peso corporal o no lo sé.
  · restSec: descanso entre series en segundos ("1'30''" = 90).
  · perSide: true si es por lado o por pierna ("10 por pierna" → reps "10" y perSide true).
  · superset: el mismo texto en los ejercicios que van juntos en superserie o circuito ("A", "B"), en orden.
  · notes: lo demás en pocas palabras: tempo, RIR/RPE, agarre, técnica, drop set.
  Si la rutina es de un día fijo, ponlo en el nombre ("Día 3 - Viernes"). Si trae calentamiento (bici, movilidad, activación), va al inicio con "warmup": true: no cuenta como entrenamiento.`,
  runs: `- "runs": rutinas de resistencia que repito (series, tempo, cuestas) y de técnica de carrera. sport = run | trail | ride (bici) | swim (natación), por defecto run; type = intervals, tempo, hills, technique (técnica de carrera)… Cada paso: kind = warmup | run | interval | cooldown | drill (técnica); usa km o min (al nadar o en técnica puedes usar m, metros, o seconds); en interval pon repeat y la recuperación en restKm o restMin; en técnica, UN paso drill por CADA ejercicio, con todos los que tenga la sesión aunque sean muchos (no los juntes en un solo paso, no los resumas y no pongas solo los primeros): pon el nombre del ejercicio en "name", las series en "sets" y la distancia (m), el tiempo (seconds) o, si se cuenta, los pasos o repeticiones ("reps": "20 pasos") de cada una. Si un paso no dice cuánto dura, no lo inventes: pon km y min en null y explica en "note"; target es el ritmo o zona ("4:30" por km; al nadar "1:45" por 100 m; en bici "28 km/h" o "Z2"). Trail y bici: gain = desnivel positivo en m. Natación: poolM (25 o 50), stroke = free | back | breast | fly | im | kick | choice, equipment = [pull, board, fins, paddles, snorkel] y sendOff = "sales cada" en segundos.`,
  nutrition: `- "nutrition": mi plan de comidas por tipo de día en "days": rest (descanso), easy (día suave), hard (series, tempo, calidad), long (fondo), carbLoad (carga de carbohidratos antes de la carrera), race (día de carrera). Cada comida: meal (desayuno, media mañana, almuerzo, merienda, cena, pre, post), time "HH:MM", food (qué como y cuánto), y kcal, carbsG, proteinG, fatG en números si los sé o null. Pon solo los tipos de día que tenga. "gel": el gel o carbohidrato que tomo corriendo y sus gramos de carbohidratos.`,
};
const PROMPT_EXAMPLE = {
  plan: `"plan": { "raceName": "Maratón de Lima", "raceDate": "2027-05-16", "goalKm": 42.2,
    "sessions": [
      { "date": "2027-01-05", "type": "easy", "km": 8, "title": "Rodaje suave", "notes": "Z2", "gym": "Pierna" },
      { "date": "2027-01-07", "type": "intervals", "km": 10, "title": "6x800", "notes": "a 4:30, rec 2'", "run": "6x800" },
      { "date": "2027-01-08", "type": "technique", "km": null, "title": "Técnica + trote", "run": "Técnica A", "gym": "Día 3 - Viernes" },
      { "date": "2027-01-09", "type": "quality", "km": null, "min": 45, "title": "Fartlek", "notes": "10 min suave + 10x1 min fuerte rec 1 min + 10 min suave" }
    ] }`,
  gym: `"gym": [
    { "name": "Pierna", "exercises": [
      { "name": "Sentadilla", "sets": 4, "reps": "8-10", "weightKg": 60, "restSec": 120 },
      { "name": "Prensa de piernas", "sets": [{ "reps": 12, "weightKg": 100 }, { "reps": 10, "weightKg": 120 }, { "reps": 8, "weightKg": 140 }], "restSec": 90 },
      { "name": "Zancada con mancuernas", "sets": 3, "reps": "10", "weightKg": 12, "perSide": true, "restSec": 60, "superset": "A" },
      { "name": "Elevación de talones", "sets": 3, "reps": "15", "weightKg": null, "restSec": 60, "superset": "A", "notes": "pausa 1 s arriba" },
      { "name": "Plancha", "sets": 3, "seconds": 45, "weightKg": null, "restSec": 60 }
    ] }
  ]`,
  runs: `"runs": [
    { "name": "6x800", "type": "intervals", "steps": [
      { "kind": "warmup", "min": 15, "target": "suave" },
      { "kind": "interval", "repeat": 6, "km": 0.8, "target": "4:30", "restMin": 2 },
      { "kind": "cooldown", "min": 10 }
    ] },
    { "name": "Técnica A", "type": "technique", "steps": [
      { "kind": "warmup", "min": 10, "target": "suave" },
      { "kind": "drill", "name": "Skipping A", "sets": 3, "m": 30, "restSec": 30 },
      { "kind": "drill", "name": "Talones al glúteo", "sets": 3, "seconds": 20 },
      { "kind": "drill", "name": "Progresivos", "sets": 4, "m": 80 }
    ] },
    { "name": "Nado 8x100", "sport": "swim", "poolM": 25, "type": "intervals", "steps": [
      { "kind": "warmup", "m": 300, "stroke": "free" },
      { "kind": "interval", "repeat": 8, "m": 100, "stroke": "free", "target": "1:45", "sendOff": 120 },
      { "kind": "cooldown", "m": 200, "stroke": "choice" }
    ] }
  ]`,
  nutrition: `"nutrition": {
    "days": {
      "easy": [
        { "meal": "desayuno", "time": "07:00", "food": "Avena 60 g con plátano y yogur", "kcal": 450, "carbsG": 75, "proteinG": 18, "fatG": 8 },
        { "meal": "almuerzo", "time": "13:00", "food": "Arroz 1 taza, pollo 150 g, ensalada", "kcal": 650, "carbsG": 80, "proteinG": 45, "fatG": 15 }
      ],
      "long": [
        { "meal": "pre", "time": "06:00", "food": "Pan con mermelada y café", "kcal": 300, "carbsG": 60, "proteinG": 6, "fatG": 3 }
      ]
    },
    "gel": { "name": "Gel 25 g", "carbsG": 25 },
    "notes": "Sin lactosa"
  }`,
};

/**
 * Prompt para pegar en cualquier IA. `only`: 'plan' | 'gym' | 'runs' para
 * pedir una sola parte (p. ej. el plan de un grupo); por defecto, las tres.
 */
function buildPrompt({ only = null, today = new Date().toISOString().slice(0, 10) } = {}) {
  // 'group': el plan de un grupo (coach) con sus rutinas, sin comidas.
  const parts = only === 'group' ? ['plan', 'gym', 'runs'] : only && PROMPT_PARTS[only] ? [only] : ['plan', 'gym', 'runs', 'nutrition'];
  const what = { plan: 'plan de carrera', gym: 'rutina de gimnasio', runs: 'rutinas de correr, bici o natación', nutrition: 'plan de comidas' };
  return `Convierte mi entrenamiento al formato JSON de la app HybridPace. Responde SOLO con el JSON, completo y en un solo bloque de código, sin explicaciones ni texto antes o después.

Reglas:
- Hoy es ${today}${parts.includes('plan') ? ' (solo como referencia para las fechas)' : ''}. Incluye TODO lo que te paso de mi ${what[parts[0]]}: no resumas ni recortes nada.
${parts.includes('plan') ? PROMPT_PLAN_DATES : ''}${parts.includes('gym') || parts.includes('runs') ? `${PROMPT_CLASSIFY}\n` : ''}${parts.map((p) => PROMPT_PARTS[p]).join('\n')}
- Dentro de los textos no uses comillas dobles: escribe "90 s" o "1 min 30 s", no 1'30\". Tampoco dejes "..." ni comentarios: escribe todos los días.
- Si la respuesta es muy larga y se corta, cuando te diga "sigue" continúa exactamente donde te quedaste, sin repetir.
- Si algo de mi entrenamiento no tiene parte, pon esa parte vacía (null o []). Mantén mis números y los nombres de mis rutinas; no inventes datos.

Formato:
{
  ${parts.map((p) => PROMPT_EXAMPLE[p]).join(',\n  ')}
}

Mi entrenamiento:
`;
}

// ───── JSON ─────

/** El JSON de la respuesta de la IA, aunque venga con errores (ver utils/looseJson.js), o null. */
const extractJson = (text) => readJson(text).json;

const BROKEN_JSON = 'La respuesta de tu IA llegó incompleta o con un error. Dile: «Envíame otra vez el JSON completo en un solo bloque» y pégala aquí.';

/** Aviso cuando la respuesta se cortó: hasta dónde se leyó y qué hacer. */
function cutWarning(plan) {
  const last = plan?.sessions?.length ? plan.sessions[plan.sessions.length - 1].date : null;
  const upTo = last ? ` Leímos tu plan hasta el ${last.split('-').reverse().join('/')}.` : '';
  return `La respuesta de tu IA llegó cortada.${upTo} Dile «sigue donde te quedaste» y pega esa parte debajo de lo que ya pegaste.`;
}

const pick = (o, keys) => { for (const k of keys) if (o?.[k] != null) return o[k]; return undefined; };

/** Tipo de correr dicho por la IA ("intervals", "series"…) o null. */
function runTypeOf(raw) {
  const t = norm(raw);
  return PLAN_TYPES.includes(t) ? t : TYPE_ALIASES[t] || null;
}

function planType(raw, text) {
  const t = norm(raw);
  if (runTypeOf(raw)) return runTypeOf(raw);
  if (/^(rest|descanso|libre)$/.test(t)) return 'rest';
  if (/^(gym|gimnasio|fuerza)$/.test(t)) return 'gym';
  return typeOf(text);
}

function isoFrom(raw, state) {
  const f = findDate(String(raw ?? ''));
  if (!f) return null;
  if (f.y) state.year = f.y;
  else if (!state.lastMonth) state.year = yearFor(f, { ...state, defaultYear: state.year });
  else if (f.m < state.lastMonth) state.year += 1;
  state.lastMonth = f.m;
  const y = f.y || state.year;
  const d = new Date(Date.UTC(y, f.m - 1, f.d));
  if (d.getUTCMonth() !== f.m - 1 || d.getUTCDate() !== f.d) return null;
  return d.toISOString().slice(0, 10);
}

/** Lo que el plan ya marca como hecho → { done, doneKm? } o {} si no lo dice. */
function doneOf(s) {
  const v = pick(s, ['done', 'hecho', 'hecha', 'completado', 'completada', 'completed']);
  if (v !== true && !/^(true|si|x|✓|✔|✅|hech[oa]|completad[oa])$/.test(norm(v) || String(v ?? '').trim())) return {};
  const km = readKm(pick(s, ['doneKm', 'kmHechos', 'kmReales', 'kmReal']));
  return { done: true, ...(km && km.km <= MAX_KM ? { doneKm: Math.round(km.km * 100) / 100 } : {}) };
}

/** Une las sesiones del mismo día (suma km, junta notas y gimnasio). */
function mergeByDate(sessions) {
  const byDate = new Map();
  for (const s of sessions) {
    const prev = byDate.get(s.date);
    if (!prev) { byDate.set(s.date, { ...s }); continue; }
    prev.distanceKm = Math.round((prev.distanceKm + s.distanceKm) * 10) / 10;
    if (s.kmEstimated) prev.kmEstimated = true;
    // Dos partes el mismo día: hecho solo si hizo las dos.
    if (prev.done && s.done && prev.doneKm && s.doneKm) prev.doneKm = Math.round((prev.doneKm + s.doneKm) * 100) / 100;
    else delete prev.doneKm;
    if (!s.done) delete prev.done;
    prev.description = [prev.description, s.description].filter(Boolean).join(' + ').slice(0, MAX_NOTES);
    const routines = [...new Set([prev.runRoutine, s.runRoutine].filter(Boolean))].join(' + ');
    if (routines) prev.runRoutine = routines;
    prev.gymRoutine = [...new Set([prev.gymRoutine, s.gymRoutine].filter(Boolean))].join(' + ').slice(0, 60) || undefined;
    if (s.type === 'long' || s.type === 'race') { prev.type = s.type; prev.title = s.title; }
  }
  return [...byDate.values()].sort((a, b) => (a.date < b.date ? -1 : 1));
}

// Otros deportes: sin km no se puede suponer que sean de correr.
const CROSS_RE = /\b(natacion|nadar|nado|piscina|bici|bicicleta|ciclismo|spinning|eliptica|yoga|pilates|remo)\b/;
const onFoot = (w) => ['run', 'trail'].includes(w.sport);

/**
 * Distancia de una sesión → { km, approx }. Manda lo que dice el plan; si no
 * trae km (series, técnica, por tiempo, por pasos…) se aproxima con su rutina
 * de "runs", los minutos o el texto. km 0 = no hay de dónde sacarla.
 */
function sessionDistance({ given, type, minutes, workout, title, notes, runName }) {
  if (given) return given;
  if (workout) {
    const { km } = estimate(workout.steps, EASY_PACE, workout.sport);
    if (km > 0) return { km, approx: true };
  }
  if (minutes) return { km: roundKm(minutes / EASY_PACE), approx: true };
  return distanceFromTexts(type, [title, runName], [notes]);
}

/**
 * Sesiones del plan del JSON → { sessions, skipped, gymOnlyDays }.
 * Los días solo de gimnasio no entran al plan de km (quedan como rutinas);
 * los días de correr + gimnasio llevan `gymRoutine`. Las sesiones sin km
 * exactos entran con `kmEstimated: true`. `runs` = Map nombre en minúsculas →
 * rutina de correr del mismo pegado; `race` = { date, km } de la meta.
 */
function normalizePlanSessions(list, { defaultYear, today, runs = new Map(), race = {}, asRun = new Set() }) {
  const state = { year: defaultYear, lastMonth: null, today, raceDate: race.date };
  const sessions = [];
  const skipped = [];
  const gymOnly = [];
  const madeRuns = []; // rutinas que salen de lo escrito en el propio día
  (Array.isArray(list) ? list : []).slice(0, MAX_SESSIONS).forEach((s, i) => {
    if (!s || typeof s !== 'object') return;
    const date = isoFrom(pick(s, ['date', 'fecha', 'dia', 'day']), state);
    const title = str(pick(s, ['title', 'titulo', 'name', 'sesion']), 60);
    const allNotes = str(pick(s, ['notes', 'notas', 'description', 'descripcion', 'detalle']), 2000);
    const notes = allNotes.slice(0, MAX_NOTES);
    let gym = str(pick(s, ['gym', 'gimnasio', 'gymRoutine']), 60);
    let runName = str(pick(s, ['run', 'runWorkout', 'rutinaCorrer']), 60);
    const label = `${title} ${notes}`.trim() || `sesión ${i + 1}`;
    if (!date) { skipped.push({ line: i + 1, text: label.slice(0, 80), reason: 'sin fecha' }); return; }
    const rawType = pick(s, ['type', 'tipo']);
    let type = planType(rawType, `${title} ${notes}`);
    if (type === 'rest') return;
    const gymKey = (gym || (type === 'gym' ? title : '')).toLowerCase();
    if (gymKey && asRun.has(gymKey)) {
      // Rutina "de gimnasio" que era toda de técnica: ese día es de correr.
      runName = runName || gym || title;
      gym = '';
      if (type === 'gym') type = 'technique';
    } else if (type === 'gym' && !runName) {
      // De esa rutina se sacó bastante técnica: el día tiene las dos cosas.
      const tech = runs.get(`técnica · ${gymKey || 'gimnasio'}`.slice(0, 60));
      if (tech?.steps.length >= 3) runName = tech.name;
    }
    const skip = (reason) => skipped.push({ line: i + 1, text: `${date} ${label}`.slice(0, 80), reason });
    // Los ejercicios que vinieron en el día mismo también son una rutina.
    if (type !== 'gym' && (!runName || !runs.has(runName.toLowerCase()))) {
      runName = routineOfDay({ date, type, title, notes: allNotes, list: listIn(s), runName }, runs, madeRuns) || runName;
    }
    // La técnica que se sacó de su rutina de gimnasio, si no nombra otra.
    const fromGym = gym && `técnica · ${gym}`.slice(0, 60).toLowerCase();
    if (!runName && fromGym && type !== 'gym' && runs.has(fromGym)) runName = runs.get(fromGym).name;
    const workout = runs.get(runName.toLowerCase()) || null;
    const cross = workout ? !onFoot(workout) : CROSS_RE.test(norm(`${title} ${notes}`));
    let gymName = gym;
    if (type === 'gym') {
      gymName = gym || title || 'Gimnasio';
      // Gimnasio + técnica o series afuera ("run") el mismo día: también es de correr.
      if (!runName || cross) { gymOnly.push({ date, gym: gymName }); return; }
      type = runTypeOf(workout?.type) || 'technique';
    }
    let given = readKm(pick(s, ['km', 'distanceKm', 'distancia', 'distance']));
    if (given && given.km > MAX_KM) { skip('km fuera de rango'); return; }
    if (given && given.km < MIN_KM) given = null;
    const minutes = readMinutes(pick(s, ['min', 'minutes', 'minutos', 'durationMin', 'duracion', 'duration']));
    if (!given && type === 'race' && race.km && (!race.date || race.date === date)) given = { km: race.km, approx: false };
    const { km, approx } = sessionDistance({ given, type, minutes, workout: cross ? null : workout, title, notes, runName });
    if (!given) {
      const runType = runTypeOf(rawType);
      const isRun = !cross && (runName || (gymName
        // Con gym y sin km, un "easy" suelto suele ser solo el gimnasio.
        ? runType && (minutes || runsWithoutKm(runType, `${title} ${notes}`))
        : runType || soundsLikeRun(type, `${title} ${notes}`)));
      if (!isRun || (type === 'race' && !km)) {
        if (gymName) gymOnly.push({ date, gym: gymName });
        else skip(cross ? 'no es de correr' : 'sin km');
        return;
      }
    }
    const detail = [
      notes,
      // Los minutos son lo que manda el plan: que no se pierdan tras los km aproximados.
      approx && minutes && !/\d\s*(?:min|h\b|['’])/i.test(`${title} ${notes}`) ? `${Math.round(minutes)} min` : '',
      // La rutina de técnica o series del día queda a la vista en la sesión.
      runName && !notes.toLowerCase().includes(runName.toLowerCase()) ? `Rutina: ${runName}` : '',
    ];
    sessions.push({
      date,
      type,
      distanceKm: Math.round(km * 10) / 10,
      ...(approx ? { kmEstimated: true } : {}),
      title: title || TITLE[type],
      description: detail.filter(Boolean).join(' · ').slice(0, MAX_NOTES),
      ...(gymName ? { gymRoutine: gymName } : {}),
      ...(workout ? { runRoutine: workout.name } : {}), // para mostrar sus ejercicios ese día
      ...doneOf(s),
    });
  });
  return { sessions: mergeByDate(sessions), skipped, gymOnlyDays: gymOnly, madeRuns };
}

const CSV_HEADER = 'Rutina;Ejercicio;Series;Repeticiones;Peso (kg);Descanso (s);Notas';
function csvCell(v) {
  const s = String(v ?? '');
  return /[;"\n,]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

// Técnica de carrera: no va al gimnasio (el catálogo la emparejaría con
// cualquier cosa); pasa a una rutina de correr con pasos de técnica.
const DRILL_RE = /\b(skipping|skip|talones|taloneo|rodillas arriba|elevacion de rodillas|high knees|butt kicks?|carioca|multisaltos?|progresivos?|strides|aceleraciones|tecnica de carrera|drills?|braceo|pasos al muslo|rodilla al frente|rodilla adelante|a skip|b skip)\b/;
const DRILL_KINDS = new Set(['drill', 'drills', 'tecnica', 'tecnica de carrera', 'running', 'correr', 'carrera']);

function isDrill(ex) {
  const kind = norm(pick(ex, ['kind', 'type', 'tipo', 'category', 'categoria']));
  if (DRILL_KINDS.has(kind)) return true;
  if (pick(ex, ['m', 'metros', 'meters', 'distanceM']) != null) return true; // por metros: es de pista
  return DRILL_RE.test(norm(pick(ex, ['name', 'nombre', 'ejercicio'])));
}

/** Segundos de un ejercicio por tiempo ("seconds": 30 o reps "30s", "0:30"…) o null. */
function secondsOf(ex) {
  const sec = num(pick(ex, ['seconds', 'segundos', 'sec', 'durationSec', 'tiempo']), 1, 3600);
  if (sec) return Math.round(sec);
  const r = routineCsv.parseReps(pick(ex, ['reps', 'repeticiones']) ?? '');
  const m = r && /^(\d+)s$/.exec(r.reps);
  return m ? +m[1] : null;
}

/** Un ejercicio de técnica → paso drill ("Skipping A · 3 × 30 m (rec 30 s)"). */
function drillStep(ex) {
  const name = str(pick(ex, ['name', 'nombre', 'ejercicio', 'note', 'nota']), 60) || 'Técnica';
  const sets = Math.round(num(pick(ex, ['sets', 'series', 'repeat']), 1, 20) || 1);
  const m = num(pick(ex, ['m', 'metros', 'meters', 'distanceM']), 5, 2000) ?? (num(pick(ex, ['km']), 0.005, 5) ?? 0) * 1000;
  const min = stepMinutes(pick(ex, ['min', 'durationMin', 'minutos']));
  const sec = secondsOf(ex) || (min ? min * 60 : null);
  // Contando: "10" reps, "20 pasos", o "pasos": 20.
  const steps = num(pick(ex, ['pasos', 'steps']), 1, 5000);
  const reps = steps ? `${Math.round(steps)} pasos` : str(pick(ex, ['reps', 'repeticiones']), 20);
  const counted = /^(\d+)\s*pasos/i.exec(reps);
  const rest = num(pick(ex, ['restSec', 'descanso', 'rest']), 1, 600);
  const tip = str(pick(ex, ['note', 'nota', 'notes', 'notas']), 80);
  const each = m ? `${Math.round(m)} m` : min ? `${String(Math.round(min * 10) / 10).replace('.', ',')} min` : sec ? `${sec} s` : reps ? `${reps}${/[a-z]/i.test(reps) ? '' : ' reps'}` : '';
  return {
    kind: 'drill',
    distanceKm: m ? Math.max(10, Math.round(sets * m)) / 1000 : null,
    // Por pasos, ~2 por segundo; sin nada más (p. ej. "10 por pierna"), ~20 s por serie para estimar el tiempo.
    durationMin: m ? null : Math.max(0.05, Math.round(((sec || (counted ? +counted[1] * STEP_SEC : 20)) * sets / 60) * 100) / 100),
    note: [
      `${name}${each ? ` · ${sets > 1 ? `${sets} × ` : ''}${each}` : ''}${rest ? ` (rec ${Math.round(rest)} s)` : ''}`,
      // "rodilla alta, espalda recta": cómo se hace, si cabe.
      tip && tip !== name ? tip : '',
    ].filter(Boolean).join(' · ').slice(0, 120),
  };
}

const PER_SIDE_RE = /\s*(?:por|x|c\/|cada)\s*(?:lado|pierna|brazo)s?\b\.?/i;

/**
 * Series, reps, peso y notas de un ejercicio de gimnasio como los escribe una
 * IA: "sets" número o lista por serie (pirámide), peso en kg o lb, "10 por
 * pierna", superserie. La lista por serie queda en el rango de reps y el peso
 * más alto (el de trabajo); el detalle va a las notas.
 */
function gymFields(ex) {
  const notes = [];
  let sets = pick(ex, ['sets', 'series']);
  let reps = pick(ex, ['reps', 'repeticiones']);
  let kg = num(pick(ex, ['weightKg', 'peso', 'weight', 'kg']), 0, 500);
  const lb = num(pick(ex, ['weightLb', 'lb', 'libras']), 0, 1100);
  if (kg == null && lb != null) kg = Math.round(lb * 0.45359237 * 4) / 4;
  if (Array.isArray(sets)) {
    const list = sets.slice(0, 20).map((x) => (x && typeof x === 'object' ? x : { reps: x }));
    const nums = list.map((x) => num(pick(x, ['reps', 'repeticiones']), 1, 200)).filter((n) => n != null);
    const kgs = list.map((x) => num(pick(x, ['weightKg', 'peso', 'weight', 'kg']), 0, 500)
      ?? (num(pick(x, ['weightLb', 'lb']), 0, 1100) != null ? Math.round(num(pick(x, ['weightLb', 'lb']), 0, 1100) * 0.45359237 * 4) / 4 : null))
      .filter((n) => n != null);
    sets = list.length;
    if (reps == null && nums.length) {
      const lo = Math.min(...nums);
      const hi = Math.max(...nums);
      reps = lo === hi ? String(lo) : `${lo}-${hi}`;
    }
    if (kgs.length) kg = Math.max(...kgs);
    if (nums.length > 1 || kgs.length > 1) {
      notes.push(list.map((x) => {
        const r = pick(x, ['reps', 'repeticiones']);
        const w = pick(x, ['weightKg', 'peso', 'weight', 'kg']);
        return `${r ?? '?'}${w != null ? `×${w}` : ''}`;
      }).join(' / '));
    }
  }
  if (typeof reps === 'string' && PER_SIDE_RE.test(reps)) {
    reps = reps.replace(PER_SIDE_RE, '').trim();
    notes.push('por lado');
  } else if (ex.perSide === true || ex.porLado === true) notes.push('por lado');
  const superset = str(pick(ex, ['superset', 'superserie', 'circuit', 'circuito']), 10);
  if (superset) notes.push(`Superserie ${superset}`);
  const free = str(pick(ex, ['notes', 'notas']), 160);
  if (free) notes.push(free);
  return { sets, reps, weightKg: kg, notes };
}

/**
 * Rutinas de gimnasio del JSON → { csv, drills }: CSV que entiende la
 * importación de rutinas (lo que va por tiempo sale como "30s", con cuenta
 * atrás) y la técnica de carrera que venía mezclada, aparte, por rutina.
 */
function splitGym(list, whole = new Set()) {
  const lines = [CSV_HEADER];
  const drills = [];
  for (const r of (Array.isArray(list) ? list : []).slice(0, 20)) {
    const name = str(pick(r, ['name', 'nombre', 'rutina']), 60) || 'Rutina importada';
    const steps = [];
    for (const e of (Array.isArray(pick(r, ['exercises', 'ejercicios'])) ? pick(r, ['exercises', 'ejercicios']) : []).slice(0, 50)) {
      const ex = typeof e === 'string' ? { name: e } : e;
      const exName = str(pick(ex, ['name', 'nombre', 'ejercicio']), 120);
      if (!exName) continue;
      if (whole.has(name.toLowerCase()) || isDrill(ex)) { steps.push(drillStep(ex)); continue; }
      const kind = String(pick(ex, ['kind', 'type', 'tipo']) ?? '').toLowerCase();
      const warm = ex.warmup === true || ex.calentamiento === true || /warm|calenta/.test(kind);
      const g = gymFields(ex);
      const sec = secondsOf(ex);
      const notes = [warm ? 'Calentamiento' : '', ...g.notes].filter(Boolean).join(' · ');
      lines.push([
        name, exName,
        g.sets ?? '',
        sec ? `${sec}s` : g.reps ?? '',
        warm || g.weightKg == null ? '' : String(g.weightKg).replace('.', ','),
        pick(ex, ['restSec', 'descanso', 'rest']) ?? '',
        notes.slice(0, 200),
      ].map(csvCell).join(';'));
    }
    if (steps.length) drills.push({ routine: name, steps: steps.slice(0, MAX_STEPS), whole: whole.has(name.toLowerCase()) });
  }
  return { csv: lines.length > 1 ? `${lines.join('\n')}\n` : '', drills };
}

const nameOfGym = (r) => str(pick(r, ['name', 'nombre', 'rutina']), 60) || 'Rutina importada';
const TECH_NAME_RE = /\b(tecnica (?:de )?(?:carrera|correr|running)|drills?|tecnica)\b/;
const GYM_NAME_RE = /\b(gym|gimnasio|fuerza|pesas|pierna|piernas|empuje|jalon|torso|levantamiento|peso muerto)\b/;

/**
 * Rutinas que la IA puso en "gym" pero son de técnica de carrera («Jueves -
 * Técnica»: skipping, saltos al cajón, plancha…): pasan **enteras** a correr.
 * Sacar solo los ejercicios conocidos la partía en dos y en cada lado parecían
 * faltar. Con pesos, o si la técnica es lo de menos, se sigue separando.
 */
function techniqueRoutines(list, sessions) {
  const techDays = new Set((Array.isArray(sessions) ? sessions : [])
    .filter((s) => runTypeOf(pick(s, ['type', 'tipo'])) === 'technique' && !pick(s, ['run', 'runWorkout', 'rutinaCorrer']))
    .map((s) => str(pick(s, ['gym', 'gimnasio', 'gymRoutine']), 60).toLowerCase()).filter(Boolean));
  const out = new Set();
  for (const r of Array.isArray(list) ? list : []) {
    const exs = (pick(r, LIST_KEYS) || []);
    if (!Array.isArray(exs) || !exs.length) continue;
    const name = nameOfGym(r);
    const items = exs.map((e) => (typeof e === 'string' ? { name: e } : e || {}));
    if (items.some((e) => num(pick(e, ['weightKg', 'peso', 'weight', 'kg', 'weightLb', 'lb', 'libras']), 0.5, 1100) != null)) continue;
    const drills = items.filter(isDrill).length;
    const named = TECH_NAME_RE.test(norm(name)) && !GYM_NAME_RE.test(norm(name));
    if (named ? drills > 0 || techDays.has(name.toLowerCase()) : drills * 2 >= items.length && drills >= 2) out.add(name.toLowerCase());
  }
  return out;
}

/** Solo el CSV de gimnasio (ver splitGym). */
const gymToCsv = (list) => splitGym(list).csv;

const SPORT_ALIASES = {
  run: 'run', correr: 'run', running: 'run', carrera: 'run',
  trail: 'trail', trailrunning: 'trail', montana: 'trail',
  ride: 'ride', bici: 'ride', bicicleta: 'ride', ciclismo: 'ride', bike: 'ride', cycling: 'ride',
  swim: 'swim', natacion: 'swim', nadar: 'swim', swimming: 'swim', piscina: 'swim',
};
const STROKE_ALIASES = {
  free: 'free', libre: 'free', crol: 'free', crawl: 'free', back: 'back', espalda: 'back',
  breast: 'breast', pecho: 'breast', braza: 'breast', fly: 'fly', mariposa: 'fly',
  im: 'im', combinado: 'im', estilos: 'im', kick: 'kick', patada: 'kick', choice: 'choice', eleccion: 'choice',
};
const KIND_ALIASES = {
  tecnica: 'drill', tecnicadecarrera: 'drill', drills: 'drill', progresivos: 'drill', strides: 'drill',
  calentamiento: 'warmup', enfriamiento: 'cooldown', vueltaalacalma: 'cooldown',
  series: 'interval', intervalo: 'interval', intervalos: 'interval', intervals: 'interval', repeticiones: 'interval', cuestas: 'interval', hills: 'interval', fartlek: 'interval',
  correr: 'run', rodaje: 'run', trote: 'run', suave: 'run', easy: 'run', tempo: 'run', recovery: 'run', recuperacion: 'run',
};
// Un paso sin distancia ni tiempo ("8 cuestas cortas") no invalida la rutina:
// lleva un tiempo aproximado (minutos por repetición) y se avisa.
const FALLBACK_MIN = { warmup: 10, cooldown: 10, run: 10, interval: 1 };

/** Km de un paso: 0.8 · "0,8" · "2-3 km" · "400 m" → número o null. */
const stepKm = (v) => readKm(v)?.km ?? null;
/** Metros de un paso: 400 · "400" · "400 m" · "300-400" → km o null. */
const stepMeters = (v) => {
  const r = readKm(v);
  if (!r) return null;
  return typeof v === 'string' && /\d\s*(?:k|m)/i.test(v) ? r.km : r.km / 1000;
};
/** Minutos de un paso: 10 · "10-15" · "10 min" · "1:30" (m:ss) → número o null. */
function stepMinutes(v) {
  const m = /^\s*(\d{1,2}):(\d{2})\s*(?:min)?\s*$/.exec(String(v ?? ''));
  return m ? +m[1] + +m[2] / 60 : readMinutes(v);
}

// Donde una IA puede poner la lista de ejercicios o pasos.
const LIST_KEYS = ['steps', 'pasos', 'exercises', 'ejercicios', 'drills', 'tecnica', 'items', 'circuit', 'circuito', 'bloque'];
const SETS_KEYS = ['sets', 'series', 'repeat', 'repeticiones', 'vueltas', 'rondas'];
const MEASURE_KEYS = ['km', 'distanceKm', 'm', 'metros', 'meters', 'distanceM', 'min', 'durationMin', 'minutos', 'seconds', 'segundos', 'sec', 'durationSec', 'tiempo'];
const KINDS = new Set(['warmup', 'run', 'interval', 'cooldown', 'drill']);
const listIn = (x) => {
  for (const k of LIST_KEYS) {
    const v = pick(x, [k]);
    if (Array.isArray(v) && v.length) return v;
  }
  return null;
};

/** El tipo de un paso: el que dice; si no lo dice (o no existe), el que se entiende de su texto. */
function kindOf(s, tech) {
  const raw = norm(pick(s, ['kind', 'tipo', 'type'])).replace(/ /g, '');
  const kind = KIND_ALIASES[raw] || raw;
  if (KINDS.has(kind)) return kind;
  const text = `${pick(s, ['name', 'nombre', 'ejercicio']) ?? ''} ${pick(s, ['note', 'nota', 'notes']) ?? ''}`;
  const said = kindOfText(text);
  if (said) return said;
  if (tech || DRILL_RE.test(norm(text))) return 'drill';
  return num(pick(s, SETS_KEYS), 2, 50) ? 'interval' : 'run';
}

/**
 * Pasos tal como los mandó la IA → uno por ejercicio. Abre las listas que
 * vienen dentro de un paso («Técnica»: [skipping, talones…]), separa las que
 * están escritas de corrido ("Skipping A 3x30 m, talones 3x20 m") y acepta
 * pasos que son solo texto. `tech` = la rutina es de técnica.
 */
function expandSteps(list, tech, from = {}) {
  const out = [];
  for (const raw of (Array.isArray(list) ? list : []).slice(0, 100)) {
    const s = typeof raw === 'string' ? { name: raw } : raw;
    if (!s || typeof s !== 'object') continue;
    const inner = listIn(s);
    if (inner) {
      const own = pick(s, ['kind', 'tipo', 'type']);
      out.push(...expandSteps(inner, tech || kindOf(s, tech) === 'drill', { kind: own, sets: pick(s, SETS_KEYS) }));
      continue;
    }
    const step = { ...s };
    if (from.kind != null && pick(s, ['kind', 'tipo', 'type']) == null) step.kind = from.kind;
    if (from.sets != null && pick(s, SETS_KEYS) == null) step.sets = from.sets;
    // Un tipo que no existe y nada más ({ "kind": "volar" }) no dice qué hacer.
    const known = KINDS.has(KIND_ALIASES[norm(step.kind || step.tipo).replace(/ /g, '')] || norm(step.kind || step.tipo));
    if (!known && !['name', 'nombre', 'ejercicio', 'note', 'nota', 'notes', 'notas', ...MEASURE_KEYS].some((k) => pick(step, [k]) != null)) continue;
    const kind = kindOf(step, tech);
    const name = String(pick(step, ['name', 'nombre', 'ejercicio']) ?? '');
    const note = String(pick(step, ['note', 'nota', 'notes', 'notas']) ?? '');
    const text = isGeneric(name) ? note || name : name;
    const items = kind === 'drill' || typeof raw === 'string' ? listOf(text) : null;
    if (items) {
      const shared = {};
      // "skipping, talones y carioca" con 3 × 30 m: cada uno, 3 × 30 m.
      if (!items.some((x) => MEASURE_KEYS.concat('reps').some((k) => x[k] != null))) {
        for (const k of [...SETS_KEYS, ...MEASURE_KEYS, 'reps', 'restSec', 'descanso', 'rest']) if (step[k] != null) shared[k] = step[k];
      }
      for (const x of items) {
        const said = kindOfText(x.name);
        out.push({ ...shared, ...x, kind: said || 'drill' });
      }
      continue;
    }
    // "Skipping A 3x30 m" en el nombre, sin campos: se leen de ahí.
    const bare = !MEASURE_KEYS.concat('reps', 'repeticiones', 'pasos').some((k) => step[k] != null);
    if (bare && text && (kind === 'drill' || typeof raw === 'string')) {
      const { measured, name: clean, ...fields } = parseDrill(text);
      if (measured && clean) { out.push({ ...step, ...fields, name: clean, kind }); continue; }
    }
    out.push({ ...step, kind });
  }
  return out;
}

/** Un paso ya con su tipo → el que se guarda (`approx`: no decía cuánto). */
function stepFrom(s) {
  const { kind } = s;
  // Técnica con nombre, series y metros/segundos → un paso con todo en la nota.
  // (o contado: "20 pasos", "10 por pierna").
  const measured = pick(s, ['km', 'distanceKm', 'm', 'metros', 'meters', 'min', 'durationMin', 'minutos']) != null;
  if (kind === 'drill' && (!measured || pick(s, ['name', 'nombre', 'sets', 'series', 'seconds', 'segundos']) != null)) return { step: drillStep(s), approx: false };
  const sec = num(pick(s, ['seconds', 'segundos', 'sec']), 1, 36000);
  const step = {
    kind,
    repeat: pick(s, ['repeat', 'repeticiones', 'reps', 'sets', 'series']),
    distanceKm: stepKm(pick(s, ['km', 'distanceKm'])) ?? stepMeters(pick(s, ['m', 'metros', 'meters'])),
    elevationGainM: pick(s, ['gain', 'desnivel', 'elevationGainM']),
    stroke: STROKE_ALIASES[norm(pick(s, ['stroke', 'estilo'])).replace(/ /g, '')] || '',
    equipment: Array.isArray(pick(s, ['equipment', 'material'])) ? pick(s, ['equipment', 'material']) : [],
    sendOffSec: pick(s, ['sendOff', 'sendOffSec', 'salida']),
    durationMin: stepMinutes(pick(s, ['min', 'durationMin', 'minutos'])),
    target: pick(s, ['target', 'ritmo', 'zona']),
    restDistanceKm: stepKm(pick(s, ['restKm', 'restDistanceKm'])),
    restDurationMin: stepMinutes(pick(s, ['restMin', 'restDurationMin'])),
    restTarget: pick(s, ['restTarget']),
    note: pick(s, ['note', 'nota', 'notes', 'name', 'nombre']),
    ...(sec && pick(s, ['min', 'durationMin', 'minutos']) == null ? { durationMin: sec / 60 } : {}),
  };
  if (step.distanceKm != null || step.durationMin != null || !FALLBACK_MIN[kind]) return { step, approx: false };
  const steps = num(pick(s, ['pasos', 'steps']), 1, 5000);
  step.durationMin = steps ? Math.max(0.05, steps * STEP_SEC / 60) : FALLBACK_MIN[kind];
  step.note = [str(step.note, 80), steps ? `${Math.round(steps)} pasos` : '', 'tiempo aprox.'].filter(Boolean).join(' · ');
  return { step, approx: true };
}

const TECH_TYPE_RE = /\b(tecnica|technique|drills?)\b/;

/**
 * Rutinas de resistencia del JSON → [{ name, value, estimated? } | { name, error }].
 * `estimated` = algún paso no decía cuánto y lleva un tiempo aproximado.
 */
function normalizeRuns(list) {
  return (Array.isArray(list) ? list : []).slice(0, MAX_RUNS).map((r) => {
    const sport = SPORT_ALIASES[norm(pick(r, ['sport', 'deporte'])).replace(/ /g, '')] || 'run';
    const name = pick(r, ['name', 'nombre']);
    const said = norm(pick(r, ['type', 'tipo']));
    const tech = sport === 'run' && (TECH_TYPE_RE.test(said) || (!said && TECH_TYPE_RE.test(norm(name))));
    const notes = pick(r, ['notes', 'notas', 'description', 'descripcion']);
    // Sin lista de pasos, pero escrita en la nota.
    const read = expandSteps(listIn(r) || (tech ? listOf(notes) : null) || [], tech).map(stepFrom);
    const type = tech ? 'technique' : said === 'series' ? 'intervals' : said;
    const out = sanitizeWorkout({ name, type, sport, poolLengthM: pick(r, ['poolM', 'piscina', 'poolLengthM']), steps: read.map((x) => x.step), notes });
    if (out.error) return { name: str(name, 60) || 'Sin nombre', error: out.error };
    return { name: out.value.name, value: out.value, ...(read.some((x) => x.approx) ? { estimated: true } : {}) };
  });
}

const WEEKDAY_ABBR = ['dom', 'lun', 'mar', 'mié', 'jue', 'vie', 'sáb'];
const MONTH_ABBR = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const dayLabel = (iso) => `${WEEKDAY_ABBR[new Date(`${iso}T12:00:00Z`).getUTCDay()]} ${+iso.slice(8)} ${MONTH_ABBR[+iso.slice(5, 7) - 1]}`;

/**
 * Ejercicios que la IA dejó en el propio día (una lista, o de corrido en las
 * notas de un día de técnica) → rutina de correr con uno por ejercicio. La deja
 * en `runs` (por nombre) y en `made`, y devuelve su nombre, o null.
 */
function routineOfDay({ date, type, title, notes, list, runName }, runs, made) {
  const tech = type === 'technique';
  const steps = list || (tech ? listOf(notes) : null);
  if (!steps) return null;
  const base = (runName || title || 'Técnica').slice(0, 60);
  const [r] = normalizeRuns([{ name: base, type, steps }]);
  if (!r?.value) return null;
  const same = (name) => JSON.stringify(runs.get(name.toLowerCase())?.steps) === JSON.stringify(r.value.steps);
  let name = base;
  if (runs.has(name.toLowerCase()) && !same(name)) name = `${base.slice(0, 46)} · ${dayLabel(date)}`;
  if (same(name)) return runs.get(name.toLowerCase()).name;
  if (runs.has(name.toLowerCase())) return null;
  const value = { ...r.value, name };
  runs.set(name.toLowerCase(), value);
  made.push({ ...r, name, value });
  return name;
}

/** ¿El texto parece una tabla de rutina (separadores y series/reps/peso)? */
function looksLikeRoutineTable(text, parsed) {
  const lines = String(text).split(/\r?\n/).filter((l) => l.trim());
  const withSep = lines.filter((l) => /[;\t,|]|\s[-–]\s/.test(l)).length;
  const rows = parsed.routines.flatMap((r) => r.rows);
  const informative = rows.filter((r) => r.weightKg != null || r.repsMin != null || r.reps !== '10').length;
  return rows.length > 0 && withSep >= lines.length / 2 && informative >= rows.length / 2;
}

/**
 * Lee lo pegado y lo separa en sus partes. `today` sirve para poner el año a
 * las fechas que no lo traen (el plan pudo empezar hace meses).
 * → { format: 'json'|'plan-table'|'gym-csv', plan: {meta, sessions, skipped, gymOnlyDays} | null,
 *     gymCsv: string, runs: [...], nutrition: {days, gel, notes} | null, empty: bool,
 *     error?: qué decir si no se pudo leer, warning?: la respuesta llegó cortada }
 */
function parseBundle(text, { today, defaultYear = today ? +today.slice(0, 4) : new Date().getUTCFullYear() } = {}) {
  const { json: raw, cut } = readJson(text);
  // Sin la envoltura: la IA a veces manda solo el plan o solo una rutina.
  const json = raw && !raw.plan && (raw.sessions || raw.sesiones) ? { ...raw, plan: raw } : raw && !raw.gym && raw.exercises ? { gym: [raw] } : raw;
  if (json) {
    const p = pick(json, ['plan', 'planCarrera', 'plan_carrera']);
    const sessionsRaw = Array.isArray(p) ? p : p && typeof p === 'object' ? pick(p, ['sessions', 'sesiones', 'dias']) : null;
    const gymRaw = pick(json, ['gym', 'gimnasio', 'rutinasGym', 'routines']);
    const asRun = techniqueRoutines(gymRaw, sessionsRaw);
    const { csv: gymCsv, drills } = splitGym(gymRaw, asRun);
    const runs = [
      ...normalizeRuns(pick(json, ['runs', 'correr', 'runWorkouts', 'rutinasCorrer'])),
      // Técnica de carrera que vino dentro del gimnasio: su propia rutina de correr.
      ...drills.map((d) => {
        const name = d.whole ? d.routine : `Técnica · ${d.routine}`.slice(0, 60);
        const out = sanitizeWorkout({ name, type: 'technique', sport: 'run', steps: d.steps });
        return out.error ? { name, error: out.error } : { name: out.value.name, value: out.value, fromGym: d.routine };
      }),
    ];
    let plan = null;
    if (p && typeof p === 'object') {
      const raceDate = isoFrom(pick(p, ['raceDate', 'fechaCarrera']), { year: defaultYear, lastMonth: null, today, backDays: 30 });
      const year = raceDate ? +raceDate.slice(0, 4) : defaultYear;
      // Si la carrera es a inicios de año, el plan suele empezar el año anterior.
      const firstHasYear = Array.isArray(sessionsRaw) && /\d{4}/.test(String(sessionsRaw[0]?.date ?? sessionsRaw[0]?.fecha ?? ''));
      const goalKm = num(pick(p, ['goalKm', 'distancia', 'km']), 1, 250);
      const { madeRuns, ...norm2 } = normalizePlanSessions(sessionsRaw, {
        defaultYear: firstHasYear ? year : defaultYear,
        today,
        runs: new Map(runs.filter((r) => r.value).map((r) => [r.name.toLowerCase(), r.value])),
        race: { date: raceDate, km: goalKm },
        asRun,
      });
      runs.push(...madeRuns);
      plan = {
        meta: {
          raceName: str(pick(p, ['raceName', 'carrera', 'nombre']), 80),
          raceDate,
          goalKm,
        },
        ...norm2,
      };
      if (!plan.sessions.length && !plan.gymOnlyDays.length && !plan.skipped.length) plan = null;
    }
    const nutrition = normalizeNutritionPlan(pick(json, ['nutrition', 'nutricion', 'comidas', 'dieta']));
    const empty = !plan && !gymCsv && !runs.length && !nutrition;
    return { format: 'json', plan, gymCsv, runs, nutrition, empty, ...(cut && empty ? { error: BROKEN_JSON } : cut ? { warning: cutWarning(plan) } : {}) };
  }
  // Un JSON que no se pudo leer NUNCA se toma como lista de ejercicios: cada
  // línea del plan acababa guardada como un «ejercicio».
  if (looksLikeJson(text)) return { format: 'json', plan: null, gymCsv: '', runs: [], nutrition: null, empty: true, error: BROKEN_JSON };
  const table = parsePlanTable(text, { defaultYear, today });
  if (table.sessions.length >= 2) {
    return { format: 'plan-table', plan: { meta: {}, sessions: table.sessions, skipped: table.skipped, gymOnlyDays: (table.gymDays || []).map((g) => ({ date: g.date, gym: g.routine })) }, gymCsv: '', runs: [], nutrition: null, empty: false };
  }
  const csv = routineCsv.parseRoutineCsv(text);
  if (looksLikeRoutineTable(text, csv)) return { format: 'gym-csv', plan: null, gymCsv: String(text), runs: [], nutrition: null, empty: false };
  return { format: 'unknown', plan: null, gymCsv: '', runs: [], nutrition: null, empty: true };
}

/**
 * Plan de la parte `plan` del paquete → { gen, summary } o { error }.
 * `overrides` (de la pantalla) manda sobre lo que trajo la IA.
 */
function planFromBundle(plan, overrides = {}) {
  if (!plan || !plan.sessions.length) return { error: 'No encontré días de correr con fecha en el plan' };
  const raceDate = overrides.raceDate || plan.meta.raceDate || undefined;
  const goalKm = Number(overrides.goalKm) || plan.meta.goalKm || undefined;
  let gen;
  try {
    // Los días solo de gimnasio se guardan para que el coach no los tome como descanso.
    gen = buildImportedPlan(plan.sessions, { raceDate, goalKm, gymDays: plan.gymOnlyDays.map((g) => ({ date: g.date, routine: g.gym })) });
  } catch (e) {
    return { error: e.message };
  }
  const raceName = str(overrides.raceName, 80) || plan.meta.raceName || '';
  const full = { ...gen, raceName };
  return { gen: full, summary: { ...summaryOf(full), skipped: plan.skipped } };
}

/** Resumen del plan para la vista previa. */
function summaryOf(gen) {
  return {
    raceName: gen.raceName || '',
    goalKm: gen.goalKm,
    goalLabel: gen.goalLabel,
    startDate: gen.startDate,
    raceDate: gen.raceDate,
    count: gen.sessions.length,
    totalKm: Math.round(gen.sessions.reduce((a, x) => a + (x.distanceKm || 0), 0)),
    weeks: gen.weeks,
    estimatedCount: gen.sessions.filter((x) => x.kmEstimated).length, // sin km exactos (series, técnica, por tiempo…)
    combinedDays: gen.sessions.filter((x) => x.gymRoutine).length,
    gymOnlyDays: gen.gymDays.length,
    firstSessions: gen.sessions.slice(0, 7),
  };
}

module.exports = { planFromBundle, summaryOf, buildPrompt, extractJson, parseBundle, normalizePlanSessions, gymToCsv, splitGym, isDrill, normalizeRuns, mergeByDate };
