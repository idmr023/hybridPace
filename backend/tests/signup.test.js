const test = require('node:test');
const assert = require('node:assert/strict');
const {
  FEATURES, normalizeEmail, normalizePhone, normalizeFeatures, birthYearFromAge, cleanPlace, usernameBase,
} = require('../utils/signup');
const { userView } = require('../routes/auth');

test('correo: minúsculas y sin espacios; inválido → null', () => {
  assert.equal(normalizeEmail('  Ana.Perez@Gmail.com '), 'ana.perez@gmail.com');
  for (const bad of ['', 'ana', 'ana@', 'ana@gmail', 'a b@gmail.com', null, 5]) {
    assert.equal(normalizeEmail(bad), null);
  }
});

test('celular de Perú: 9 dígitos que empiezan en 9, con o sin +51', () => {
  assert.equal(normalizePhone('987654321'), '987654321');
  assert.equal(normalizePhone('+51 987 654 321'), '987654321');
  for (const bad of ['87654321', '887654321', '9876543210', 'abc', null]) {
    assert.equal(normalizePhone(bad), null);
  }
});

test('usos de la app: solo válidos, sin repetir y al menos uno', () => {
  assert.deepEqual(normalizeFeatures(['gym', 'run', 'gym', 'volar']), ['run', 'gym']);
  assert.equal(normalizeFeatures([]), null);
  assert.equal(normalizeFeatures(['volar']), null);
  assert.equal(normalizeFeatures('run'), null);
  assert.deepEqual(normalizeFeatures(FEATURES), FEATURES);
});

test('edad → año de nacimiento (13 a 100 años)', () => {
  const now = new Date(2026, 5, 1);
  assert.equal(birthYearFromAge(30, now), 1996);
  for (const bad of [12, 101, 20.5, '30', null]) assert.equal(birthYearFromAge(bad, now), null);
});

test('lugar: texto corto', () => {
  assert.equal(cleanPlace('  La Libertad '), 'La Libertad');
  assert.equal(cleanPlace(''), null);
  assert.equal(cleanPlace('x'.repeat(61)), null);
});

test('usuario interno desde el correo: válido para el registro', () => {
  const valid = /^[a-zA-Z0-9_.]{3,20}$/;
  for (const email of ['ana.perez@gmail.com', 'a@x.pe', 'jo+se-12@x.pe', 'unnombremuylargodeverdad@x.pe', '+@x.pe']) {
    assert.match(usernameBase(email), valid);
    // Queda sitio para el número que se suma si el usuario ya existe.
    assert.ok(usernameBase(email).length <= 16);
  }
});

test('userView: sin usos guardados → null (todos activos)', () => {
  assert.equal(userView({ _id: 'u1' }).features, null);
  assert.equal(userView({ _id: 'u1', features: [] }).features, null);
  assert.deepEqual(userView({ _id: 'u1', features: ['gym'], email: 'a@x.pe' }).features, ['gym']);
  assert.equal(userView({ _id: 'u1', email: 'a@x.pe' }).email, 'a@x.pe');
});
