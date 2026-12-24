const test = require('node:test');
const assert = require('node:assert/strict');
const {
  currentRewindYear, yearAvailable, yearRange, activities, longestStreak, tripFor, gymStats, buildRewind,
} = require('../services/rewind');

// Hora de Lima (UTC−5) → Date.
const lima = (iso) => new Date(new Date(`${iso}Z`).getTime() + 5 * 3600000);

test('temporada: diciembre muestra el año que termina, enero el anterior', () => {
  assert.equal(currentRewindYear(lima('2026-12-01T00:00:00')), 2026);
  assert.equal(currentRewindYear(lima('2026-12-24T10:00:00')), 2026);
  assert.equal(currentRewindYear(lima('2027-01-31T23:59:00')), 2026);
  assert.equal(currentRewindYear(lima('2027-02-01T00:00:00')), null);
  assert.equal(currentRewindYear(lima('2026-11-30T23:59:00')), null);
  assert.equal(currentRewindYear(lima('2027-12-05T08:00:00')), 2027);
  // 30 nov 23:00 en Lima ya es 1 dic en UTC: todavía no sale.
  assert.equal(currentRewindYear(new Date('2026-12-01T04:00:00Z')), null);
});

test('años disponibles: los pasados siempre, el actual solo en temporada', () => {
  const june2027 = lima('2027-06-01T12:00:00');
  assert.equal(yearAvailable(2026, june2027), true);
  assert.equal(yearAvailable(2027, june2027), false);
  assert.equal(yearAvailable(2027, lima('2027-12-02T12:00:00')), true);
  assert.equal(yearAvailable(2025, june2027), false); // antes de la primera edición
  assert.equal(yearAvailable(2026.5, june2027), false);
});

test('rango del año en hora local', () => {
  const { from, to } = yearRange(2026, -300);
  assert.equal(from.toISOString(), '2026-01-01T05:00:00.000Z');
  assert.equal(to.toISOString(), '2027-01-01T05:00:00.000Z');
});

test('actividades: la misma carrera en la app y en Strava cuenta una vez', () => {
  const list = activities({
    runs: [{ sport: 'run', startedAt: lima('2026-03-01T07:00:00'), totalDistance: 10, avgPace: 6, code: 'AAA111' }],
    trainings: [
      { sport: 'run', startDate: lima('2026-03-01T07:05:00'), distance: 10100, movingTime: 3600 },
      { sport: 'ride', startDate: lima('2026-03-02T07:00:00'), distance: 40000, movingTime: 5400 },
    ],
    workouts: [{ date: lima('2026-03-03T19:00:00'), duration: 3000, exercises: [] }],
  });
  assert.deepEqual(list.map((a) => a.kind), ['run', 'ride', 'gym']);
  assert.equal(list[0].sec, 3600); // 10 km a 6 min/km
});

test('racha: días seguidos sin repetir', () => {
  assert.equal(longestStreak([]), 0);
  assert.equal(longestStreak(['2026-01-01', '2026-01-02', '2026-01-02', '2026-01-03', '2026-01-10']), 3);
  assert.equal(longestStreak(['2026-02-28', '2026-03-01']), 2);
});

test('viaje equivalente: el más largo que entra', () => {
  assert.equal(tripFor(20), null);
  assert.deepEqual(tripFor(620), { km: 560, label: 'Lima a Trujillo', times: 1.1 });
});

test('gimnasio: volumen sin calentamiento, ejercicio más repetido y más pesado', () => {
  const g = gymStats([
    { exercises: [
      { exerciseName: 'Sentadilla', setLogs: [{ type: 'warmup', weightKg: 40, reps: 10 }, { weightKg: 100, reps: 5 }, { weightKg: 100, reps: 5 }] },
      { exerciseName: 'Press banca', setLogs: [{ weightKg: 60, reps: 8 }] },
    ] },
    { exercises: [{ exerciseName: 'Sentadilla', setLogs: [{ weightKg: 110, reps: 3 }] }, { exerciseName: 'Calentamiento', setLogs: [] }] },
    { exercises: [{ exerciseName: 'Calentamiento', setLogs: [] }] },
    { exercises: [{ exerciseName: 'Calentamiento', setLogs: [] }] },
    // Entrenos antiguos sin series: peso × reps × series.
    { exercises: [{ exerciseName: 'Remo', weightKg: 50, repsCompleted: '10', setsCompleted: 3 }] },
  ]);
  assert.equal(g.workouts, 5);
  assert.equal(g.volumeKg, 1000 + 480 + 330 + 1500);
  assert.deepEqual(g.topExercise, { name: 'Sentadilla', sessions: 2 });
  assert.deepEqual(g.heaviest, { name: 'Sentadilla', kg: 110 });
});

test('sin actividad no hay Rewind; con pocos días de pasos tampoco', () => {
  assert.equal(buildRewind({ year: 2026 }), null);
  const fewSteps = [1, 2, 3].map((d) => ({ day: lima(`2026-05-0${d}T00:00:00`), steps: 5000 }));
  assert.equal(buildRewind({ year: 2026, stepDays: fewSteps }), null);
  const week = [1, 2, 3, 4, 5, 6, 7].map((d) => ({ day: lima(`2026-05-0${d}T00:00:00`), steps: 5000 + d }));
  const r = buildRewind({ year: 2026, stepDays: week });
  assert.equal(r.steps.total, 35028);
  assert.equal(r.steps.bestDay.steps, 5007);
  assert.equal(r.totals.activities, 0);
  assert.equal(r.persona.id, 'starter');
});

test('Rewind completo: totales, meses, cuándo entrena, carreras y récords del año', () => {
  const runs = [
    { sport: 'run', startedAt: lima('2026-03-07T06:10:00'), totalDistance: 21.1, avgPace: 5.5, code: 'R1' },
    { sport: 'run', startedAt: lima('2026-03-08T06:30:00'), totalDistance: 5, avgPace: 4.8, code: 'R2' },
    { sport: 'trail', startedAt: lima('2026-07-14T07:00:00'), totalDistance: 12, avgPace: 8, code: 'R3' },
  ];
  const workouts = Array.from({ length: 12 }, (_, i) => ({ date: lima(`2026-09-${String(i + 1).padStart(2, '0')}T19:00:00`), duration: 3600, exercises: [] }));
  const trainings = [{ sport: 'run', startDate: lima('2026-10-01T06:00:00'), distance: 30000, movingTime: 9900, elevationGain: 150 }];
  const r = buildRewind({
    year: 2026,
    name: 'Ana',
    runs,
    trainings,
    workouts,
    records: [
      { distance: 5000, seconds: 1440, achievedAt: lima('2026-03-08T07:00:00'), history: [{ seconds: 1500, achievedAt: lima('2025-06-01T07:00:00') }] },
      { distance: 10000, seconds: 3000, achievedAt: lima('2025-08-01T07:00:00'), history: [] },
    ],
    cheers: { total: 14, fans: 5 },
  });
  assert.equal(r.totals.activities, 16);
  assert.equal(r.totals.activeDays, 16);
  assert.equal(r.totals.footKm, 68.1);
  assert.equal(r.totals.elevationM, 150);
  assert.equal(r.totals.longestStreak, 12);
  assert.equal(r.bestMonth.name, 'septiembre');
  assert.equal(r.months[2].km, 26.1);
  assert.equal(r.runs.count, 4);
  assert.deepEqual(r.runs.longest, { km: 30, date: '2026-10-01', code: null });
  assert.equal(r.runs.fastestPace, 4.8);
  assert.equal(r.when.earliest, '06:00');
  // Solo el récord de 5K se hizo en 2026.
  assert.deepEqual(r.records.map((x) => x.distance), [5000]);
  assert.equal(r.cheers.total, 14);
  assert.equal(r.persona.id, 'hybrid');
  assert.deepEqual(r.trip, { km: 60, label: 'Lima a Chilca', times: 1.1 }); // 68,1 km
});

const { normalizeShape, elevationGain, trackingShape } = require('../services/rewindShapes');

test('forma: centrada, dentro del círculo de radio 1 y con 40 puntos', () => {
  // Un cuadrado de ~1 km en Lima.
  const lat = -12.1;
  const lng = -77.03;
  const d = 0.009;
  const shape = normalizeShape([[lat, lng], [lat + d, lng], [lat + d, lng + d], [lat, lng + d], [lat, lng]]);
  assert.equal(shape.length, 40);
  for (const [x, y] of shape) assert.ok(Math.hypot(x, y) <= 1.01);
  const xs = shape.map((p) => p[0]);
  assert.ok(Math.abs(Math.min(...xs) + Math.max(...xs)) < 0.05);
  // Norte arriba: el segundo tramo sube (y crece).
  assert.ok(shape[5][1] > shape[0][1]);
});

test('forma: nada si es muy corta o sin puntos válidos', () => {
  assert.equal(normalizeShape([]), null);
  assert.equal(normalizeShape([[-12, -77], [-12.0001, -77]]), null);
  assert.equal(normalizeShape([[0, 0], [0, 0]]), null);
});

test('desnivel: suma subidas y no el ruido del GPS', () => {
  // Ruido de ±8 m sobre terreno plano: nada.
  assert.equal(elevationGain(Array.from({ length: 300 }, (_, i) => 100 + (i % 2 ? 8 : -8))), 0);
  // Una subida de 100 m en 300 puntos, con ruido: cerca de 100.
  const climb = elevationGain(Array.from({ length: 300 }, (_, i) => 100 + i / 3 + (i % 2 ? 6 : -6)));
  assert.ok(climb >= 80 && climb <= 100, `${climb}`);
  const s = trackingShape([
    { latitude: -12.1, longitude: -77.03, altitude: 100, accuracy: 5 },
    { latitude: -12.09, longitude: -77.03, altitude: 150, accuracy: 80 },
    { latitude: -12.09, longitude: -77.02, altitude: 110, accuracy: 5 },
  ]);
  assert.equal(s.points.length, 40);
  assert.equal(s.gain, 0);
});

test('línea de tiempo: salidas en orden con día del año, sin gimnasio', () => {
  const { buildRewind } = require('../services/rewind');
  const shape = [[0, 0], [1, 0]];
  const r = buildRewind({
    year: 2026,
    runs: [
      { code: 'B', sport: 'run', startedAt: '2026-03-10T12:00:00Z', totalDistance: 8, avgPace: 6, rewindShape: { points: shape, gain: 40 } },
      { code: 'A', sport: 'run', startedAt: '2026-01-02T12:00:00Z', totalDistance: 5, avgPace: 6 },
    ],
    workouts: [{ date: '2026-02-01T12:00:00Z', duration: 3600, exercises: [] }],
  });
  assert.deepEqual(r.timeline.map((t) => t.day), [1, 68]);
  assert.equal(r.timeline[0].shape, null);
  assert.deepEqual(r.timeline[1].shape, shape);
  assert.equal(r.timeline[1].elevation, 40);
  assert.equal(r.totals.elevationM, 40);
});
