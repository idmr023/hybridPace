// El día de técnica: todos los ejercicios que mandó la IA se guardan, sin
// importar cómo los escribió, y se ven en el día que toca.
const test = require('node:test');
const assert = require('node:assert');
const { parseBundle } = require('../services/bundleImport');
const { listOf, parseDrill } = require('../services/drillList');
const { routinesOfDay, itemsOf } = require('../services/dayRoutines');
const { todayCard } = require('../services/todayCard');
const { plannedFor } = require('../services/coachCompanion');
const { buildWeek } = require('../services/weekCalendar');
const { summarize } = require('../services/runWorkouts');

const DATE = '2027-01-07'; // jueves
const NAMES = ['Skipping A', 'Skipping B', 'Talones al glúteo', 'Carioca', 'Multisaltos', 'Zancadas caminando', 'Saltos al cajón', 'Plancha'];
const day = (x = {}) => ({ sessions: [{ date: DATE, type: 'technique', km: null, title: 'Técnica de carrera', ...x }] });
const runs = (r) => [{ name: 'Técnica jueves', type: 'technique', ...r }];
const read = (json) => parseBundle(JSON.stringify(json), { today: '2027-01-02' });
const titles = (b) => {
  const s = b.plan.sessions[0];
  const workouts = b.runs.filter((r) => r.value).map((r) => r.value);
  return routinesOfDay({ ...s, gym: s.gymRoutine }, workouts).flatMap((r) => r.items.filter((x) => x.kind === 'drill').map((x) => x.title));
};
const drill = (name) => ({ kind: 'drill', name, sets: 3, m: 30 });
const inOneLine = NAMES.map((n) => `${n} 3x30 m`).join(', ');

const SHAPES = {
  'un paso por ejercicio': { plan: day({ run: 'Técnica jueves' }), runs: runs({ steps: NAMES.map(drill) }) },
  'con "exercises" en vez de "steps"': { plan: day({ run: 'Técnica jueves' }), runs: runs({ exercises: NAMES.map((name) => ({ name, sets: 3, m: 30 })) }) },
  'lista dentro de un solo paso': { plan: day({ run: 'Técnica jueves' }), runs: runs({ steps: [{ kind: 'warmup', min: 10 }, { kind: 'drill', name: 'Técnica', drills: NAMES.map((name) => ({ name, sets: 3, m: 30 })) }] }) },
  'todos en el nombre de un paso': { plan: day({ run: 'Técnica jueves' }), runs: runs({ steps: [{ kind: 'warmup', min: 10 }, { kind: 'drill', name: inOneLine }] }) },
  'todos en la nota de un paso': { plan: day({ run: 'Técnica jueves' }), runs: runs({ steps: [{ kind: 'drill', name: 'Ejercicios de técnica', note: inOneLine }] }) },
  'sin "kind"': { plan: day({ run: 'Técnica jueves' }), runs: runs({ steps: NAMES.map((name) => ({ name, sets: 3, m: 30 })) }) },
  'con un "kind" que no existe': { plan: day({ run: 'Técnica jueves' }), runs: runs({ steps: NAMES.map((name) => ({ kind: 'strength', name, sets: 3, m: 30 })) }) },
  'pasos que son solo texto': { plan: day({ run: 'Técnica jueves' }), runs: runs({ steps: NAMES.map((n) => `${n} 3x30 m`) }) },
  'solo en las notas del día': { plan: day({ notes: inOneLine }) },
  'como lista en el propio día': { plan: day({ exercises: NAMES.map((name) => ({ name, sets: 3, reps: '20' })) }) },
  'como rutina de gimnasio «Jueves - Técnica»': { plan: day({ gym: 'Jueves - Técnica' }), gym: [{ name: 'Jueves - Técnica', exercises: NAMES.map((name) => ({ name, sets: 3, reps: '20' })) }] },
  'día "gym" con una rutina que es toda de técnica': { plan: day({ type: 'gym', gym: 'Jueves - Técnica' }), gym: [{ name: 'Jueves - Técnica', exercises: NAMES.map((name) => ({ name, sets: 3, reps: '20' })) }] },
};
for (const [how, json] of Object.entries(SHAPES)) {
  test(`día de técnica, ${how}: se ven los ${NAMES.length} ejercicios`, () => {
    const b = read(json);
    assert.equal(b.plan.sessions.length, 1);
    assert.deepEqual(titles(b), NAMES);
    assert.ok(!b.plan.sessions[0].gymRoutine, 'no se repite como gimnasio');
    assert.ok(b.runs.every((r) => !r.error));
  });
}

test('más de 30 ejercicios no tumban la rutina', () => {
  const b = read({ plan: day({ run: 'Técnica jueves' }), runs: runs({ steps: Array.from({ length: 34 }, (_, i) => drill(`Ejercicio ${i + 1}`)) }) });
  assert.equal(titles(b).length, 34);
});

test('técnica mezclada con fuerza: la fuerza sigue en gimnasio y la técnica se ve ese día', () => {
  const b = read({
    plan: day({ type: 'gym', gym: 'Día 4' }),
    gym: [{ name: 'Día 4', exercises: [{ name: 'Sentadilla', sets: 4, reps: '8', weightKg: 50 }, { name: 'Peso muerto', sets: 3, reps: '8', weightKg: 60 }, ...['Skipping A', 'Carioca', 'Multisaltos'].map((name) => ({ name, sets: 3, m: 20 }))] }],
  });
  const [s] = b.plan.sessions;
  assert.equal(s.type, 'technique');
  assert.equal(s.gymRoutine, 'Día 4');
  assert.deepEqual(titles(b), ['Skipping A', 'Carioca', 'Multisaltos']);
  assert.equal(b.gymCsv.trim().split('\n').length, 3);
});

test('un ejercicio de técnica suelto no convierte un día de gimnasio en uno de correr', () => {
  const b = read({ plan: day({ type: 'gym', gym: 'Pierna' }), gym: [{ name: 'Pierna', exercises: [{ name: 'Sentadilla', sets: 4, reps: '8', weightKg: 50 }, { name: 'Zancadas', sets: 3, reps: '10' }, { name: 'Carioca', sets: 2, m: 20 }] }] });
  assert.equal(b.plan.sessions.length, 0);
  assert.deepEqual(b.plan.gymOnlyDays, [{ date: DATE, gym: 'Pierna' }]);
});

test('dos jueves con el mismo título y ejercicios distintos: una rutina para cada uno', () => {
  const notes = ['skipping 3x30 m, talones 3x30 m', 'carioca 3x20 m, multisaltos 3x10, progresivos 4x80 m', 'skipping 3x30 m, talones 3x30 m'];
  const b = read({ plan: { sessions: notes.map((n, i) => ({ date: `2027-01-${String(7 + 7 * i).padStart(2, '0')}`, type: 'technique', title: 'Técnica', notes: n })) } });
  assert.deepEqual(b.plan.sessions.map((s) => s.runRoutine), ['Técnica', 'Técnica · jue 14 ene', 'Técnica']);
  assert.deepEqual(b.runs.map((r) => r.value.steps.length), [2, 3]);
});

test('leer ejercicios de corrido: medidas, descansos, vueltas y lo que no es una lista', () => {
  assert.deepEqual(parseDrill('Skipping A 3x30 m (rec 30 s)'), { name: 'Skipping A', restSec: 30, sets: 3, m: 30, measured: true });
  assert.deepEqual(listOf('Técnica: skipping A (3 x 30 m), talones 2x0,5 min + 4 progresivos de 80 m').map((x) => [x.name, x.sets, x.m ?? x.min]), [['Skipping A', 3, 30], ['Talones', 2, 0.5], ['Progresivos', 4, 80]]);
  assert.deepEqual(listOf('3 vueltas: skipping 30 m + carioca 20 m').map((x) => x.sets), [3, 3]);
  assert.deepEqual(listOf('skipping, talones y carioca').map((x) => x.name), ['Skipping', 'Talones', 'Carioca']);
  for (const one of ['Skipping A, rodilla alta, espalda recta', 'Progresivos 60 m, 80 m, 100 m', '6 x 800 m a 4:30', 'Mirada al frente y hombros relajados', '']) assert.equal(listOf(one), null, one);
});

test('las series no se confunden con técnica', () => {
  const b = read({ runs: [{ name: '6x800', type: 'series', steps: [{ kind: 'warmup', min: 15 }, { repeat: 6, m: 800, target: '4:30', restMin: 2 }, { kind: 'cooldown', min: 10 }] }] });
  assert.deepEqual(b.runs[0].value.steps.map((s) => s.kind), ['warmup', 'interval', 'cooldown']);
});

const workouts = [
  { _id: 'a', name: 'Técnica A', type: 'technique', km: 0.5, steps: [{ kind: 'warmup', durationMin: 10, note: 'trote' }, { kind: 'drill', distanceKm: 0.09, note: 'Skipping A · 3 × 30 m (rec 30 s)' }, { kind: 'drill', durationMin: 1, note: 'Talones · 3 × 20 s' }] },
  { _id: 'b', name: 'Técnica A larga', type: 'technique', km: 0.5, steps: [{ kind: 'drill', durationMin: 1, note: 'Carioca' }] },
  { _id: 'c', name: 'Técnica · Día 3', type: 'technique', km: 0.5, steps: [{ kind: 'drill', durationMin: 1, note: 'Skipping 3x20 m, talones 3x20 m' }] },
];

test('planes ya importados: la rutina se encuentra por «Rutina: X», por su gimnasio o por el título', () => {
  const names = (d) => routinesOfDay(d, workouts).map((r) => r.name);
  assert.deepEqual(names({ description: 'Suave · Rutina: Técnica A larga' }), ['Técnica A larga']);
  assert.deepEqual(names({ description: 'Rutina: Técnica A' }), ['Técnica A']);
  assert.deepEqual(names({ gym: 'Día 3' }), ['Técnica · Día 3']);
  assert.deepEqual(names({ title: 'técnica a' }), ['Técnica A']);
  assert.deepEqual(names({ runRoutine: 'Técnica A + Técnica A larga' }), ['Técnica A', 'Técnica A larga']);
  assert.deepEqual(names({ title: 'Rodaje suave' }), []);
  assert.deepEqual(itemsOf(workouts[0].steps), [
    { title: 'Calentamiento', detail: '10 min · trote', kind: 'warmup' },
    { title: 'Skipping A', detail: '3 × 30 m (rec 30 s)', kind: 'drill' },
    { title: 'Talones', detail: '3 × 20 s', kind: 'drill' },
  ]);
  assert.deepEqual(itemsOf(workouts[2].steps).map((x) => [x.title, x.detail]), [['Skipping', '3 × 20 m'], ['Talones', '3 × 20 m']]);
  assert.equal(summarize(workouts[0].steps), '10 min calentamiento · Skipping A · Talones');
});

test('la tarjeta de hoy y la semana traen los ejercicios del día', () => {
  const plan = { startDate: '2027-01-04', raceDate: '2027-03-01', sessions: [{ _id: 's1', date: DATE, type: 'technique', distanceKm: 3, kmEstimated: true, title: 'Técnica', description: 'Rutina: Técnica A', gymRoutine: 'Día 3' }] };
  const card = todayCard({ today: DATE, plan, runRoutines: workouts });
  assert.deepEqual(card.runRoutines.map((r) => [r.name, r.drills]), [['Técnica A', 2], ['Técnica · Día 3', 2]]);
  const week = buildWeek({ weekStart: DATE, today: DATE, plan, runRoutines: workouts });
  const item = week.days[3].items.find((x) => x.session);
  assert.equal(item.session.runRoutines[0].items.length, 3);
  assert.deepEqual(todayCard({ today: '2027-01-08', plan, runRoutines: workouts }).runRoutines, []);
});

test('la rutina de técnica que antes quedó como gimnasio no se cuenta dos veces', () => {
  const run = { _id: 'd', name: 'Jueves - Técnica', type: 'technique', km: 0.4, steps: [{ kind: 'drill', durationMin: 1, note: 'Skipping' }] };
  const p = plannedFor(DATE, { plan: null, routines: ['Jueves - Técnica'], runRoutines: [run] });
  assert.equal(p.kind, 'run');
  assert.equal(p.gym, null);
  assert.deepEqual(todayCard({ today: DATE, plan: null, routines: ['Jueves - Técnica'], runRoutines: [run] }).runRoutines.map((r) => r.name), ['Jueves - Técnica']);
});
