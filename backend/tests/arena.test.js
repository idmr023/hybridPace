const test = require('node:test');
const assert = require('node:assert');
const A = require('../utils/arena');

test('hay 10 tipos de reto, y las apuestas no son parte de ellos', () => {
  assert.equal(A.TYPES.length, 10);
  assert.ok(A.TYPES.every((t) => !('wager' in t)));
  assert.deepEqual(A.TYPES.map((t) => t.key).slice(0, 3), ['steps', 'km', 'pushups']);
});

test('crear: tipo, duración, 1 vs 1 con un solo invitado, grupo hasta 20', () => {
  assert.equal(A.validateCreate({ type: 'x', durationDays: 7 }).error, 'Elige un tipo de reto');
  assert.ok(A.validateCreate({ type: 'pushups', durationDays: 5 }).error);
  assert.equal(A.validateCreate({ type: 'pushups', durationDays: 7, invite: ['a', 'b'] }).error, 'Un 1 vs 1 es con una sola persona');
  const g = A.validateCreate({ type: 'pushups', mode: 'group', durationDays: 7, invite: ['a', 'a', 'b'], title: '  Oficina  ' });
  assert.deepEqual(g.value, { type: 'pushups', mode: 'group', durationDays: 7, title: 'Oficina', invite: ['a', 'b'] });
  assert.ok(A.validateCreate({ type: 'squats', mode: 'group', durationDays: 7, invite: Array.from({ length: 20 }, (_, i) => `u${i}`) }).error);
  assert.equal(A.capacity({ mode: 'duel' }), 2);
  assert.equal(A.capacity({ mode: 'group' }), 20);
});

test('registro: valores, decimales y topes por registro y por día', () => {
  assert.deepEqual(A.validateAmount('pushups', '20'), { amount: 20 });
  assert.ok(A.validateAmount('pushups', 0).error);
  assert.ok(A.validateAmount('pushups', 501).error);
  assert.deepEqual(A.validateAmount('km', '5,256'), { amount: 5.26 });
  assert.deepEqual(A.validateAmount('plank', '1.25'), { amount: 1.3 });
  assert.deepEqual(A.validateAmount('active_days', 'x'), { amount: 1 });
  assert.deepEqual(A.applyDayCap('pushups', 100, 1950), { amount: 50 });
  assert.ok(A.applyDayCap('pushups', 10, 2000).error);
  assert.deepEqual(A.applyDayCap('steps', 9000, 5000), { amount: 9000, replace: true });
  assert.ok(A.applyDayCap('steps', 4000, 5000).error);
  assert.ok(A.applyDayCap('active_days', 1, 1).error);
});

test('ranking con empates y ganadores', () => {
  const p = [{ user: 'a', joinedAt: '2027-01-01' }, { user: 'b', joinedAt: '2027-01-02' }, { user: 'c', joinedAt: '2027-01-03' }];
  const rows = A.leaderboard(p, [{ user: 'b', amount: 30 }, { user: 'a', amount: 10 }, { user: 'a', amount: 20 }, { user: 'c', amount: 5 }]);
  assert.deepEqual(rows.map((r) => [r.user, r.total, r.rank]), [['a', 30, 1], ['b', 30, 1], ['c', 5, 3]]);
  assert.deepEqual(A.winnersOf(rows), ['a', 'b']);
  assert.deepEqual(A.winnersOf(A.leaderboard(p, [])), []);
});

test('día local y estado por fechas', () => {
  assert.equal(A.localDay('2027-01-08T03:00:00Z', -300), '2027-01-07');
  assert.equal(A.tzOf('9999'), -300);
  assert.equal(A.statusOf({ endDate: '2027-01-01' }, new Date('2027-01-02')), 'finished');
  assert.ok(A.isIn({ participants: [{ user: 'a' }] }, 'a'));
});

test('pruebas personales: niveles Bronce → Leyenda y progreso', () => {
  assert.equal(A.tierIndex('pushups_1min', 10), 0);
  assert.equal(A.tierIndex('pushups_1min', 25), 2);
  assert.equal(A.tierIndex('pushups_1min', 80), 5);
  const pr = A.tierProgress('pushups_1min', 20);
  assert.equal(pr.tier.name, 'Plata');
  assert.equal(pr.next.name, 'Oro');
  assert.equal(pr.toNext, 5);
  assert.equal(pr.pct, 50);
  assert.equal(A.tierProgress('pushups_1min', 70).next, null);
  assert.ok(A.validateAttempt('pushups_1min', 0).error);
  assert.ok(A.validateAttempt('pushups_1min', 151).error);
  assert.equal(A.validateAttempt('plank_hold', '95').value, 95);
  assert.equal(A.overallTier({ pushups_1min: 40, squats_1min: 10 }).name, 'Plata');
  assert.equal(A.overallTier({}), null);
  assert.deepEqual(A.TIERS.map((t) => t.name), ['Bronce', 'Plata', 'Oro', 'Platino', 'Diamante', 'Leyenda']);
});
