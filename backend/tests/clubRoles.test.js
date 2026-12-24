const test = require('node:test');
const assert = require('node:assert/strict');
const { clubRole, canManage, setAdmin, canLeave, afterLeave, MAX_ADMINS } = require('../utils/clubRoles');

const club = { owner: 'o', admins: ['a'], members: ['o', 'a', 'm'] };

test('clubRole distingue dueño, co-admin, miembro y ajeno', () => {
  assert.equal(clubRole(club, 'o'), 'owner');
  assert.equal(clubRole(club, 'a'), 'admin');
  assert.equal(clubRole(club, 'm'), 'member');
  assert.equal(clubRole(club, 'x'), null);
  // Funciona con ObjectId poblados ({ _id }).
  assert.equal(clubRole({ owner: { _id: 'o' }, members: [{ _id: 'o' }] }, 'o'), 'owner');
});

test('un admin que ya no es miembro no conserva el rol', () => {
  assert.equal(clubRole({ owner: 'o', admins: ['a'], members: ['o'] }, 'a'), null);
});

test('canManage: solo dueño y co-admins', () => {
  assert.equal(canManage(club, 'o'), true);
  assert.equal(canManage(club, 'a'), true);
  assert.equal(canManage(club, 'm'), false);
  assert.equal(canManage(club, 'x'), false);
});

test('setAdmin nombra y quita co-admins', () => {
  assert.deepEqual(setAdmin(club, 'm', true), ['a', 'm']);
  assert.deepEqual(setAdmin(club, 'a', false), []);
  assert.deepEqual(setAdmin(club, 'a', true), ['a'], 'no duplica');
});

test('setAdmin rechaza al dueño, a ajenos y el exceso', () => {
  assert.throws(() => setAdmin(club, 'o', true), /creador/);
  assert.throws(() => setAdmin(club, 'x', true), /no es miembro/);
  const many = Array.from({ length: MAX_ADMINS }, (_, i) => `u${i}`);
  assert.throws(() => setAdmin({ owner: 'o', admins: many, members: ['o', ...many, 'z'] }, 'z', true), /Máximo/);
});

test('afterLeave: si sale el dueño, hereda el primer co-admin', () => {
  const r = afterLeave(club, 'o', ['a', 'm']);
  assert.equal(r.owner, 'a');
  assert.deepEqual(r.admins, []);
});

test('afterLeave: sin co-admins hereda el primer miembro', () => {
  const r = afterLeave({ owner: 'o', admins: [], members: ['o', 'm'] }, 'o', ['m']);
  assert.equal(r.owner, 'm');
  // Heredó alguien que el creador no eligió: hay que quitar la verificación.
  assert.equal(r.unvetted, true);
  assert.equal(afterLeave(club, 'o', ['a', 'm']).unvetted, false);
  assert.equal(afterLeave(club, 'm', ['o', 'a']).unvetted, false);
});

test('canLeave: el creador solo sale si deja a un organizador que nombró', () => {
  assert.equal(canLeave(club, 'o', ['a', 'm']), true);
  assert.equal(canLeave({ owner: 'o', admins: [], members: ['o', 'm'] }, 'o', ['m']), false);
  // Un organizador que ya no es miembro no cuenta.
  assert.equal(canLeave({ owner: 'o', admins: ['x'], members: ['o', 'm'] }, 'o', ['m']), false);
  // El último del club sí puede salir (el club se borra).
  assert.equal(canLeave({ owner: 'o', admins: [], members: ['o'] }, 'o', []), true);
  assert.equal(canLeave(club, 'm', ['o', 'a']), true);
  assert.equal(canLeave(club, 'a', ['o', 'm']), true);
});

test('afterLeave: un co-admin que sale deja de ser admin', () => {
  const r = afterLeave(club, 'a', ['o', 'm']);
  assert.equal(r.owner, 'o');
  assert.deepEqual(r.admins, []);
});
