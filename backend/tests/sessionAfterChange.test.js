const test = require('node:test');
const assert = require('node:assert/strict');
const jwt = require('jsonwebtoken');

// Reproduce la regla de middleware/auth.js con el token que entrega
// PUT /auth/password: el nuevo vale, uno del mismo segundo de antes no.
test('el token nuevo al cambiar la contraseña sigue valiendo; el anterior no', () => {
  process.env.JWT_SECRET = process.env.JWT_SECRET || 'test-secret';
  const changedAt = new Date(Math.floor(Date.now() / 1000) * 1000 + 400); // a mitad de un segundo
  const valid = (tok) => jwt.verify(tok, process.env.JWT_SECRET).iat * 1000 >= changedAt.getTime();
  const before = jwt.sign({ userId: 'u', iat: Math.floor(changedAt.getTime() / 1000) }, process.env.JWT_SECRET);
  const after = jwt.sign({ userId: 'u', iat: Math.ceil(changedAt.getTime() / 1000) }, process.env.JWT_SECRET);
  assert.equal(valid(before), false);
  assert.equal(valid(after), true);
});

test('dos cambios en el mismo segundo: el token del primero también caduca', () => {
  const { nextPasswordChangedAt } = require('../routes/auth');
  const t0 = Math.floor(Date.now() / 1000) * 1000 + 300;
  const first = nextPasswordChangedAt(null, t0);
  const firstTokenIat = Math.ceil(first.getTime() / 1000);
  const second = nextPasswordChangedAt(first, t0 + 200);
  assert.ok(firstTokenIat * 1000 < second.getTime());
  assert.equal(nextPasswordChangedAt(first, t0 + 5000).getTime(), t0 + 5000, 'si pasó el segundo, usa la hora actual');
});
