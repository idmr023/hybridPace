const test = require('node:test');
const assert = require('node:assert');
const f = require('../utils/friendships');

const me = { _id: 'aaa', features: ['run', 'steps'] };
const ana = { _id: 'bbb', features: null };

test('pareja ordenada y el otro', () => {
  assert.deepEqual(f.pairOf('bbb', 'aaa'), { a: 'aaa', b: 'bbb' });
  assert.equal(f.otherOf({ a: 'aaa', b: 'bbb' }, 'aaa'), 'bbb');
});

test('relación vista por cada lado', () => {
  const pending = { a: 'aaa', b: 'bbb', requester: 'aaa', status: 'pending' };
  assert.equal(f.relationFor(null, 'aaa'), 'none');
  assert.equal(f.relationFor(pending, 'aaa'), 'outgoing');
  assert.equal(f.relationFor(pending, 'bbb'), 'incoming');
  assert.equal(f.relationFor({ ...pending, status: 'accepted' }, 'bbb'), 'friends');
});

test('usa retos entre amigos: sin lista = sí; lista sin steps = no', () => {
  assert.ok(f.usesFriends({ features: null }));
  assert.ok(f.usesFriends({ features: [] }));
  assert.ok(!f.usesFriends({ features: ['gym'] }));
});

test('pedir amistad: crear, aceptar la cruzada, repetir y errores', () => {
  assert.equal(f.requestDecision({ me, target: ana, existing: null }).action, 'create');
  assert.equal(f.requestDecision({ me, target: ana, existing: { requester: 'bbb', status: 'pending' } }).action, 'accept');
  assert.equal(f.requestDecision({ me, target: ana, existing: { requester: 'aaa', status: 'pending' } }).action, 'noop');
  assert.equal(f.requestDecision({ me, target: null }).status, 404);
  assert.equal(f.requestDecision({ me, target: me }).status, 400);
  assert.equal(f.requestDecision({ me: { _id: 'aaa', features: ['gym'] }, target: ana }).status, 403);
  assert.equal(f.requestDecision({ me, target: { _id: 'ccc', features: ['gym'] } }).status, 403);
  assert.equal(f.requestDecision({ me, target: ana, counts: { friends: f.MAX_FRIENDS } }).status, 400);
  assert.equal(f.requestDecision({ me, target: ana, counts: { pendingOut: f.MAX_PENDING_OUT } }).status, 400);
});

test('búsqueda: mínimo 2 letras, sin @ y escapando símbolos', () => {
  assert.equal(f.searchPattern('a'), null);
  assert.ok(f.searchPattern('@ana').test('Ana_run'));
  assert.ok(f.searchPattern('a.b').test('a.b'));
  assert.ok(!f.searchPattern('a.b').test('axb'));
});
