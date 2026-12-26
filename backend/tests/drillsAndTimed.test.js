// Importación inteligente: técnica de carrera separada del gimnasio, ejercicios
// por tiempo con cuenta atrás y el coach viendo el gimnasio del día.
const test = require('node:test');
const assert = require('node:assert');
const { parseBundle, buildPrompt, splitGym, isDrill } = require('../services/bundleImport');
const { parseReps } = require('../services/routineCsv');
const { plannedFor, routineForWeekday } = require('../services/coachCompanion');

test('reps por tiempo: 45 seg, 0:45, 1 min, 45\'\' → "Ns" (cuenta atrás)', () => {
  assert.equal(parseReps('45 seg').reps, '45s');
  assert.equal(parseReps('45 segundos').reps, '45s');
  assert.equal(parseReps('0:45').reps, '45s');
  assert.equal(parseReps('1 min').reps, '60s');
  assert.equal(parseReps('1,5 min').reps, '90s');
  assert.equal(parseReps("45''").reps, '45s');
  assert.equal(parseReps('8-12').reps, '8-12');
});

test('el prompt pide clasificar gym / correr / técnica y "seconds"', () => {
  const p = buildPrompt({ today: '2026-12-26' });
  assert.ok(p.includes('Técnica de carrera'));
  assert.ok(p.includes('NUNCA en "gym"'));
  assert.ok(p.includes('"seconds"'));
  assert.ok(!buildPrompt({ only: 'nutrition', today: '2026-12-26' }).includes('Técnica de carrera'));
});

test('técnica dentro del gimnasio pasa a una rutina de correr; plancha con seconds → 30s', () => {
  assert.ok(isDrill({ name: 'Skipping A' }));
  assert.ok(isDrill({ name: 'Pasos al muslo' }));
  assert.ok(isDrill({ name: 'Zancada', m: 30 }));
  assert.ok(!isDrill({ name: 'Sentadilla búlgara' }));
  const { csv, drills } = splitGym([{ name: 'Día 3 - Viernes', exercises: [
    { name: 'Sentadilla', sets: 3, reps: '10', weightKg: 40 },
    { name: 'Plancha', sets: 3, seconds: 30 },
    { name: 'Skipping A', sets: 3, reps: '20s' },
  ] }]);
  assert.ok(csv.includes('Plancha;3;30s'));
  assert.ok(!csv.includes('Skipping'));
  assert.equal(drills.length, 1);
  assert.equal(drills[0].steps[0].note, 'Skipping A · 3 × 20 s');
});

test('bundle: rutina de técnica con drills y el plan nombra la rutina del día', () => {
  const b = parseBundle(JSON.stringify({
    plan: { raceDate: '2027-03-01', sessions: [{ date: '2027-01-08', type: 'technique', km: 5, run: 'Técnica A', gym: 'Día 3 - Viernes' }] },
    gym: [{ name: 'Día 3 - Viernes', exercises: [{ name: 'Plancha', sets: 3, reps: '0:30' }, { name: 'Talones al glúteo', sets: 2, m: 30 }] }],
    runs: [{ name: 'Técnica A', type: 'technique', steps: [{ kind: 'warmup', min: 10 }, { kind: 'drill', name: 'Progresivos', sets: 4, m: 80 }] }],
  }), { defaultYear: 2027 });
  assert.ok(b.gymCsv.includes('Plancha;3;30s'));
  const names = b.runs.map((r) => r.name);
  assert.deepEqual(names, ['Técnica A', 'Técnica · Día 3 - Viernes']);
  assert.equal(b.runs[0].value.steps[1].note, 'Progresivos · 4 × 80 m');
  assert.equal(b.runs[0].value.steps[1].distanceKm, 0.32);
  const s = b.plan.sessions.find((x) => x.date === '2027-01-08');
  assert.equal(s.gymRoutine, 'Día 3 - Viernes');
  assert.ok(s.description.includes('Rutina: Técnica A'));
});

test('coach: ve el gimnasio del día por el nombre de la rutina ("Día 3 - Viernes")', () => {
  // 2027-01-08 es viernes.
  assert.equal(routineForWeekday('2027-01-08', ['Día 1 - Lunes', 'Día 3 - Viernes']), 'Día 3 - Viernes');
  assert.equal(routineForWeekday('2027-01-09', ['Día 3 - Viernes']), null);
  const plan = { sessions: [{ date: '2027-01-08', type: 'easy', distanceKm: 5, title: 'Rodaje' }], gymDays: [] };
  const p = plannedFor('2027-01-08', { plan, routines: ['Día 3 - Viernes'] });
  assert.equal(p.kind, 'run');
  assert.equal(p.gym, 'Día 3 - Viernes');
  // Sin carrera ese día: es día de gimnasio, no descanso.
  const g = plannedFor('2027-01-08', { plan: { sessions: [], gymDays: [] }, routines: ['Día 3 - Viernes'] });
  assert.equal(g.kind, 'gym');
});

test('coach de una cuenta solo de gimnasio: no pregunta por la carrera', () => {
  const { companionState } = require('../services/coachCompanion');
  const s = companionState({ today: '2026-12-26', name: 'gabi', gymOnly: true, routines: [] });
  assert.match(s.bubble, /Sube tu rutina de gimnasio/);
  assert.ok(!/carrera/.test(s.bubble));
  assert.deepEqual(s.quickReplies.map((q) => q.id), ['gym', 'chat']);
  const r = companionState({ today: '2026-12-26', name: 'gabi', gymOnly: true, routines: ['Día 1 - Lunes'] });
  assert.match(r.bubble, /Hoy no toca/);
  const runner = companionState({ today: '2026-12-26', name: 'rafa' });
  assert.match(runner.bubble, /a qué carrera vas/);
});

test('el calentamiento de una rutina de gimnasio queda marcado y sin peso', () => {
  const { parseRoutineCsv, isWarmupText } = require('../services/routineCsv');
  const { csv } = splitGym([{ name: 'Día 1 - Lunes', exercises: [
    { name: 'Bici estática', seconds: 300, warmup: true, weightKg: 10 },
    { name: 'Movilidad de cadera', reps: '10' },
    { name: 'Press de banca', sets: 4, reps: '8', weightKg: 60 },
  ] }]);
  const rows = parseRoutineCsv(csv).routines[0].rows;
  assert.deepEqual(rows.map((r) => r.warmup), [true, true, false]);
  assert.equal(rows[0].weightKg, null);
  assert.equal(rows[2].weightKg, 60);
  assert.equal(isWarmupText('Entrada en calor'), true);
  assert.equal(isWarmupText('Sentadilla'), false);
  // Un bloque "# Calentamiento" marca sus filas.
  const block = parseRoutineCsv('# Calentamiento\nejercicio;reps\nJumping jacks;30\n').routines[0];
  assert.equal(block.rows[0].warmup, true);
});
