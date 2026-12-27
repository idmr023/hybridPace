// Rango unificado: nivel → liga, km por deporte sin contar dos veces la misma
// carrera, puntos que nunca bajan de 0 y lo que da o quita la semana.
const test = require('node:test');
const assert = require('node:assert');
const xp = require('../services/xpService');
const { zoneFor, zoneCounts } = require('../services/leagueService');

test('cada 10 niveles, una liga', () => {
  assert.equal(xp.tierForLevel(0).name, 'Bronce');
  assert.equal(xp.tierForLevel(9).name, 'Bronce');
  assert.equal(xp.tierForLevel(10).name, 'Plata');
  assert.equal(xp.tierForLevel(25).name, 'Oro');
  assert.equal(xp.tierForLevel(49).name, 'Diamante');
  assert.equal(xp.tierForLevel(80).name, 'Leyenda');
});

test('km: el mismo día en vivo y en Strava cuenta el mayor', () => {
  const live = [{ day: '2026-12-01', points: 1000 }, { day: '2026-12-02', points: 300 }];
  const sessions = [{ day: '2026-12-01', points: 1050 }, { day: '2026-12-03', points: 500 }];
  assert.equal(xp.kmPoints(live, sessions), 1050 + 300 + 500);
});

test('los puntos nunca bajan de 0 y la semana da o quita según el nivel', () => {
  assert.equal(xp.totalPoints({ stepsXp: 100, gymXp: 0, gameXp: 0, runXp: 50, adjust: -500 }), 0);
  assert.equal(xp.totalPoints({ stepsXp: 1000, gymXp: 200, gameXp: 0, runXp: 300, adjust: -250 }), 1250);
  // Nivel 5: tramo de 6000 puntos.
  assert.equal(xp.weeklyPointsDelta(5, 'promoted'), 1500);
  assert.equal(xp.weeklyPointsDelta(5, 'demoted'), -900);
  assert.equal(xp.weeklyPointsDelta(5, 'stayed'), 0);
  assert.ok(xp.weeklyPointsDelta(30, 'promoted') > xp.weeklyPointsDelta(5, 'promoted'));
});

test('zonas en cualquier liga: arriba suma, abajo o en 0 resta', () => {
  assert.deepEqual(zoneCounts(20, 0), { promote: 5, demote: 5 });
  assert.deepEqual(zoneCounts(20, 5), { promote: 5, demote: 5 });
  assert.equal(zoneFor(1, 20, 0, 300), 'promote');
  assert.equal(zoneFor(20, 20, 0, 300), 'demote');
  assert.equal(zoneFor(10, 20, 3, 0), 'demote'); // semana sin entrenar
  assert.equal(zoneFor(10, 20, 3, 120), 'stay');
  assert.equal(zoneFor(1, 2, 0, 50), 'promote');
  assert.equal(zoneFor(2, 2, 0, 50), 'stay');
});
