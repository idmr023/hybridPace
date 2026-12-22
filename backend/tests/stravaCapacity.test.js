const test = require('node:test');
const assert = require('node:assert');
const { isStravaCapacityError } = require('../routes/routes');

test('detecta el 403 de Strava por cupo de atletas lleno', () => {
  const err = { response: { status: 403, data: { message: 'Limit of connected athletes exceeded', errors: [] } } };
  assert.equal(isStravaCapacityError(err), true);
});

test('otros errores de Strava no son de cupo', () => {
  assert.equal(isStravaCapacityError({ response: { status: 400, data: { message: 'Bad Request' } } }), false);
  assert.equal(isStravaCapacityError({ response: { status: 403, data: { message: 'Forbidden' } } }), false);
  assert.equal(isStravaCapacityError(new Error('red')), false);
  assert.equal(isStravaCapacityError(null), false);
});
