const test = require('node:test');
const assert = require('node:assert');
const { periodOf, buildPeriodSummary } = require('../services/periodSummary');

const NOW = new Date('2026-12-25T15:00:00Z');

test('periodOf: mes y año válidos, sin futuro ni años previos a la app', () => {
  const feb = periodOf({ kind: 'month', year: 2026, month: 2 }, NOW);
  assert.strictEqual(feb.days, 28);
  assert.strictEqual(feb.label, 'febrero 2026');
  // Medianoche de Lima (UTC−5).
  assert.strictEqual(feb.from.toISOString(), '2026-02-01T05:00:00.000Z');
  assert.strictEqual(feb.to.toISOString(), '2026-03-01T05:00:00.000Z');
  assert.ok(periodOf({ kind: 'month', year: 2026, month: 12 }, NOW), 'el mes en curso vale');
  assert.strictEqual(periodOf({ kind: 'month', year: 2027, month: 1 }, NOW), null);
  assert.strictEqual(periodOf({ kind: 'month', year: 2026, month: 13 }, NOW), null);
  assert.strictEqual(periodOf({ kind: 'year', year: 2025 }, NOW), null);
  assert.strictEqual(periodOf({ kind: 'week', year: 2026 }, NOW), null);
  assert.strictEqual(periodOf({ kind: 'year', year: '2026' }, NOW).days, 365);
});

test('buildPeriodSummary: días desde el inicio del mes, totales y marcas del período', () => {
  const period = periodOf({ kind: 'month', year: 2026, month: 3 }, NOW);
  const shape = { points: [[0, 0], [0.5, 0.5]], gain: 12 };
  const s = buildPeriodSummary({
    period,
    name: 'Ana',
    place: 'Lima, Perú',
    runs: [
      { code: 'A', sport: 'run', startedAt: new Date('2026-03-01T12:00:00Z'), totalDistance: 5, avgPace: 6, rewindShape: shape },
      { code: 'B', sport: 'run', startedAt: new Date('2026-03-31T23:00:00Z'), totalDistance: 10, avgPace: 5, rewindShape: shape },
    ],
    trainings: [{ sport: 'ride', startDate: new Date('2026-03-10T12:00:00Z'), distance: 20000, movingTime: 3600, elevationGain: 100 }],
    records: [{ distance: 5000, seconds: 1500, achievedAt: new Date('2026-03-01T12:30:00Z'), history: [] }, { distance: 10000, seconds: 3000, achievedAt: new Date('2026-01-05T12:00:00Z') }],
  });
  assert.deepStrictEqual(s.period, { kind: 'month', year: 2026, month: 3, days: 31, label: 'marzo 2026' });
  // 31 de marzo 23:00 UTC = 18:00 en Lima → día 30 (el último del mes).
  assert.deepStrictEqual(s.timeline.map((o) => o.day), [0, 9, 30]);
  assert.strictEqual(s.timeline[0].shape.length, 2);
  assert.deepStrictEqual(s.totals, { activities: 3, km: 35, hours: 2.3, elevationM: 124 });
  assert.deepStrictEqual(s.records.map((r) => r.distance), [5000]);
});

test('buildPeriodSummary: sin salidas con distancia no hay video', () => {
  const period = periodOf({ kind: 'month', year: 2026, month: 4 }, NOW);
  assert.strictEqual(buildPeriodSummary({ period, workouts: [], runs: [] }), null);
});
