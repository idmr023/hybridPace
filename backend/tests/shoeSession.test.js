// Con qué zapatillas corriste: al elegir o cambiar, los km pasan de una a otra.
// Modelos simulados; se llama directo al manejador de la ruta.
const test = require('node:test');
const assert = require('node:assert');
const path = require('node:path');

const shoes = new Map();
const mkShoe = (id, km = 0) => {
  const s = { _id: id, user: 'u1', name: id, km, runs: 0, initialKm: 0, warnKm: 600, limitKm: 800, async save() {} };
  shoes.set(id, s);
  return s;
};
const training = { _id: '64b000000000000000000001', user: 'u1', distance: 10500, sport: 'run', shoe: null, shoeKm: 0, saved: 0, async save() { this.saved++; } };

const mock = (file, exports) => { require.cache[path.resolve(__dirname, '..', file)] = { exports }; };
mock('middleware/auth.js', (req, _res, next) => next());
mock('models/Shoe.js', {
  findOne: async (q) => { const s = shoes.get(String(q._id)); return s && s.user === q.user ? s : null; },
  find: () => ({ sort: () => ({ lean: async () => [...shoes.values()] }) }),
});
mock('models/TrackingSession.js', { findOne: async () => null });
mock('models/TrainingSession.js', { findOne: async (q) => (q._id === training._id && q.user === 'u1' ? training : null) });

const router = require('../routes/shoes');
const handler = (method, p) => {
  const layer = router.stack.find((l) => l.route?.path === p && l.route.methods[method]);
  const fns = layer.route.stack.map((s) => s.handle);
  return fns[fns.length - 1];
};
const call = async (method, params, body = {}) => {
  let out;
  const res = { status(c) { this.code = c; return this; }, json(b) { out = { code: this.code || 200, ...b }; } };
  await handler(method, '/session/:kind/:id')({ user: { _id: 'u1' }, params, body }, res);
  return out;
};

test('elegir y cambiar la zapatilla de una sesión mueve sus km', async () => {
  const a = mkShoe('64b0000000000000000000aa', 100);
  const b = mkShoe('64b0000000000000000000bb', 5);
  const params = { kind: 'training', id: training._id };

  let r = await call('put', params, { shoeId: a._id });
  assert.equal(r.current, a._id);
  assert.equal(a.km, 110.5);
  assert.equal(a.runs, 1);
  assert.equal(training.shoeKm, 10.5);

  r = await call('put', params, { shoeId: b._id });
  assert.equal(a.km, 100);
  assert.equal(a.runs, 0);
  assert.equal(b.km, 15.5);

  r = await call('put', params, { shoeId: null });
  assert.equal(r.current, null);
  assert.equal(b.km, 5);
  assert.equal(training.shoe, null);

  r = await call('get', params);
  assert.equal(r.km, 10.5);
  assert.equal((await call('put', { kind: 'training', id: 'nope' }, {})).code, 404);
});
