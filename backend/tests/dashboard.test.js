const test = require('node:test');
const assert = require('node:assert');
const D = require('../utils/dashboard');

const today = '2027-01-20'; // miércoles

test('plan: hechas de las planificadas del mes, la próxima y días a la carrera', () => {
  const plan = {
    raceName: '10K Lima', raceDate: '2027-02-14',
    sessions: [
      { date: '2027-01-05', type: 'easy', title: 'Rodaje', distanceKm: 6, done: true },
      { date: '2027-01-10', type: 'long', title: 'Fondo', distanceKm: 12, done: false },
      { date: '2027-01-15', type: 'rest' },
      { date: '2027-01-18', type: 'intervals', title: '6x800', distanceKm: 9, done: true, doneKm: 9.4 },
      { date: '2027-01-21', type: 'easy', title: 'Rodaje', distanceKm: 8, done: false },
      { date: '2026-12-30', type: 'easy', title: 'Viejo', distanceKm: 5, done: true },
    ],
  };
  const v = D.planView(plan, today);
  assert.equal(v.headline, '2 de 3 sesiones hechas este mes.');
  assert.match(v.detail, /Sigue mañana: Rodaje 8 km\. Faltan 25 días para 10K Lima\./);
  assert.equal(v.calendar.length, 4);
  assert.equal(v.calendar.find((c) => c.date === '2027-01-10').missed, true);
  assert.equal(v.doneKm, 15.4);
  assert.equal(D.planView(null, today).has, false);
});

test('músculos: por catálogo o por nombre, sin calentamiento, frase y 1RM', () => {
  const at = (d) => new Date(`${d}T15:00:00Z`);
  const workouts = [
    { date: at('2027-01-18'), duration: 3600, exercises: [
      { exercise: '0043', exerciseName: 'Sentadilla', setLogs: [
        { weightKg: 40, reps: 10, type: 'warmup' }, { weightKg: 80, reps: 8 }, { weightKg: 80, reps: 8 }, { weightKg: 85, reps: 6 },
      ] },
      { exercise: 'custom_peso_muerto_rumano', exerciseName: 'Peso muerto rumano', setsCompleted: 3, weightKg: 60, repsCompleted: '10' },
    ] },
    { date: at('2027-01-10'), exercises: [{ exercise: 'custom_press_banca', exerciseName: 'Press banca', setsCompleted: 2, weightKg: 50, repsCompleted: '8' }] },
    { date: at('2026-12-01'), exercises: [{ exercise: 'custom_curl', exerciseName: 'Curl', setsCompleted: 9 }] },
  ];
  const v = D.muscleView(workouts, new Map([['0043', 'quads']]), { today, tz: -300 });
  const z = Object.fromEntries(v.zones.map((x) => [x.key, x.sets]));
  assert.equal(z.quads, 3);
  assert.equal(z.hamstrings, 3);
  assert.equal(z.glutes, 1.5);
  assert.equal(z.chest, 2);
  assert.equal(z.biceps, 0);
  assert.equal(v.headline, 'Las piernas llevan la carga.');
  assert.match(v.detail, /^3 series duras de (cuádriceps|isquiotibiales) en 28 días/);
  assert.equal(v.totalSets, 8);
  assert.equal(v.mainLift.name, 'Sentadilla');
  assert.equal(v.mainLift.best, 102); // 85 × (1 + 6/30)
  assert.equal(D.muscleView([], new Map(), { today }).has, false);
});

test('músculos por nombre en español', () => {
  assert.deepEqual(D.musclesFor('Hip thrust con barra').map((m) => m.muscle), ['glutes', 'hamstrings']);
  assert.equal(D.musclesFor('Dominadas').map((m) => m.muscle)[0], 'lats');
  assert.equal(D.musclesFor('Plancha').map((m) => m.muscle)[0], 'abs');
  assert.deepEqual(D.musclesFor('Algo raro'), []);
});

test('carrera: deriva cardiaca, parciales y frase', () => {
  const split = (sec, hr) => ({ distance: 1000, movingTime: sec, averageHeartRate: hr });
  const steady = [split(300, 150), split(300, 151), split(300, 152), split(300, 152), split(300, 153), split(300, 154)];
  assert.ok(D.hrDrift(steady) < 3);
  const fading = [split(300, 150), split(300, 152), split(300, 154), split(310, 168), split(315, 172), split(320, 175)];
  assert.ok(D.hrDrift(fading) > 8);
  assert.equal(D.hrDrift([split(300, 150)]), null);
  const v = D.runView({ title: 'Rodaje', date: '2027-01-19', distanceM: 6000, movingSec: 1800, avgHr: 152, splits: steady, source: 'strava' });
  assert.equal(v.headline, 'Rodaje: 6 km en 30:00.');
  assert.match(v.detail, /base aeróbica aguantó/);
  assert.equal(v.pace, '5:00');
  assert.equal(v.splits.length, 6);
  const noHr = D.runView({ title: 'App', distanceM: 5000, movingSec: 1500, splits: [], source: 'app' });
  assert.equal(noHr.detail, 'Sin datos de pulso en esta carrera.');
  assert.equal(D.runView(null).has, false);
});

test('nutrición: proteína de hoy contra la meta', () => {
  const targets = { proteinG: { target: 110 }, kcal: { target: 2750 }, carbsG: { target: 420 }, fatG: { target: 70 } };
  const v = D.nutritionView({ targets, totals: { kcal: 1500, proteinG: 68, carbsG: 200, fatG: 40 }, week: [{ date: 'a', protein: 100 }, { date: 'b', protein: 68 }], kindLabel: 'Día suave', mealsToday: 3 });
  assert.equal(v.headline, '68 g de proteína hoy. Faltan 42 g.');
  assert.match(v.detail, /^Día suave: meta 2750 kcal y 110 g de proteína\. Promedio de la semana: 84 g\./);
  assert.equal(D.nutritionView({ targets, totals: { proteinG: 120 }, mealsToday: 2 }).headline, '120 g de proteína: ¡meta cumplida!');
  assert.equal(D.nutritionView({ targets: null, totals: {}, week: [] }).headline, 'Aún no anotas comidas.');
});

test('recuperación: carga, sensación, dolor y sueño', () => {
  const good = D.recoveryView({ risk: { acwr: 1.0, acuteKm: 30 }, checks: [{ feeling: 4 }, { feeling: 5 }], sleepHours: 8 });
  assert.equal(good.level, 'good');
  assert.equal(good.score, 99);
  assert.match(good.headline, /^La recuperación va bien\. Preparación 99\.$/);
  const bad = D.recoveryView({ risk: { acwr: 1.6 }, checks: [{ feeling: 2, pain: { level: 4 } }], sleepHours: 5.5, yesterdayHard: true });
  assert.equal(bad.level, 'low');
  assert.ok(bad.factors.some((f) => f.kind === 'pain'));
  const none = D.recoveryView({});
  assert.equal(none.has, false);
});

test('recuperación: sin 4 semanas de historial no usa la carga', () => {
  const v = D.recoveryView({ risk: { level: 'unknown', acwr: 4 }, checks: [] });
  assert.equal(v.has, false);
  assert.equal(v.acwr, null);
  assert.ok(v.factors.some((f) => f.kind === 'info'));
  const w = D.recoveryView({ risk: { level: 'unknown', acwr: 4 }, checks: [{ feeling: 4 }] });
  assert.equal(w.has, true);
  assert.equal(w.score, 86);
});

test('estado de forma: frase por frescura y carga', () => {
  assert.deepEqual(D.formText({ tsb: 18.2, form: 'fresh', acwr: 1.1, status: 'optimal' }), {
    headline: 'Estás fresco: buen momento para apretar.',
    detail: 'Frescura +18.2. Carga en zona segura (1.1× tu media).',
  });
  assert.match(D.formText({ tsb: -35, form: 'overreached', acwr: 1.6, status: 'danger' }).detail, /riesgo de lesión alto/);
  assert.match(D.formText({ tsb: 0, form: 'neutral', acwr: null, status: 'building' }).detail, /21 días/);
});
