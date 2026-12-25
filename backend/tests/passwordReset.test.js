const test = require('node:test');
const assert = require('node:assert/strict');
const pr = require('../services/passwordReset');

const UID = '65f0c0ffee0000000000abcd';

test('código: 6 dígitos y la base solo guarda su huella', () => {
  for (let i = 0; i < 50; i++) assert.match(pr.generateCode(), /^\d{6}$/);
  const r = pr.newReset(UID, '012345', 1000);
  assert.notEqual(r.codeHash, '012345');
  assert.equal(r.codeHash.length, 64);
  assert.equal(r.expiresAt.getTime(), 1000 + 15 * 60 * 1000);
  assert.equal(r.attempts, 0);
  // La huella depende del usuario: el mismo código en otra cuenta no sirve.
  assert.notEqual(pr.hashCode(UID, '012345'), pr.hashCode('65f0c0ffee0000000000dcba', '012345'));
});

test('checkCode: ok, incorrecto, vencido, bloqueado', () => {
  const now = 10_000;
  const r = pr.newReset(UID, '482913', now);
  assert.equal(pr.checkCode(UID, r, '482913', now + 1000), 'ok');
  assert.equal(pr.checkCode(UID, r, ' 482 913 ', now + 1000), 'ok', 'acepta espacios');
  assert.equal(pr.checkCode(UID, r, '482914', now + 1000), 'wrong');
  assert.equal(pr.checkCode(UID, r, '48291', now + 1000), 'wrong');
  assert.equal(pr.checkCode(UID, r, '482913', now + pr.CODE_TTL_MS), 'expired');
  assert.equal(pr.checkCode(UID, null, '482913', now), 'expired');
  assert.equal(pr.checkCode(UID, { ...r, attempts: pr.MAX_ATTEMPTS }, '482913', now), 'locked');
  assert.equal(pr.checkCode('65f0c0ffee0000000000dcba', r, '482913', now), 'wrong', 'otro usuario');
});

test('no reenvía antes de un minuto', () => {
  const r = pr.newReset(UID, '111111', 0);
  assert.equal(pr.inCooldown(r, 30_000), true);
  assert.equal(pr.inCooldown(r, 61_000), false);
  assert.equal(pr.inCooldown(null, 0), false);
});

test('correo: lleva el código y dice que vence', () => {
  const m = pr.resetEmail({ name: 'Ana', code: '482913' });
  assert.match(m.subject, /482913/);
  assert.match(m.text, /Hola Ana/);
  assert.match(m.html, /482913/);
  assert.match(m.text, /15 minutos/);
});
