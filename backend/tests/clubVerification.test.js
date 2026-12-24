const test = require('node:test');
const assert = require('node:assert/strict');
const {
  REVOKED, statusOf, isVerified, verificationView, cleanEvidence, requestVerification, reviewVerification,
} = require('../utils/clubVerification');
const requireAdmin = require('../middleware/requireAdmin');

const EVIDENCE = 'Instagram @teamlima, soy el capitán. Tel 987654321';
const now = new Date('2026-12-24T12:00:00Z');

test('estado: sin datos o con un valor raro → none; solo approved es verificado', () => {
  assert.equal(statusOf({}), 'none');
  assert.equal(statusOf({ verification: { status: 'hackeado' } }), 'none');
  assert.equal(isVerified({ verification: { status: 'pending' } }), false);
  assert.equal(isVerified({ verification: { status: 'approved' } }), true);
  assert.equal(verificationView({}).status, 'none');
});

test('pedir verificación: solo el creador, con evidencia, y queda pendiente', () => {
  const club = { owner: 'o', admins: ['a'], members: ['o', 'a', 'm'] };
  const v = requestVerification(club, 'o', `  ${EVIDENCE} `, now);
  assert.deepEqual(v, { status: 'pending', evidence: EVIDENCE, note: '', requestedBy: 'o', requestedAt: now, reviewedBy: null, reviewedAt: null });
  // Ni un organizador ni un miembro cualquiera pueden pedirla.
  for (const who of ['a', 'm', 'x']) assert.throws(() => requestVerification(club, who, EVIDENCE), (e) => e.status === 403);
  assert.throws(() => requestVerification(club, 'o', 'hola'), (e) => e.status === 400);
  assert.throws(() => requestVerification(club, 'o', undefined), (e) => e.status === 400);
  assert.throws(() => requestVerification({ ...club, verification: { status: 'approved' } }, 'o', EVIDENCE), /ya está verificado/);
  // Tras un rechazo puede volver a pedirla.
  assert.equal(requestVerification({ ...club, verification: { status: 'rejected', note: 'x' } }, 'o', EVIDENCE).status, 'pending');
});

test('evidencia: se recorta a 400 caracteres', () => {
  assert.equal(cleanEvidence('a'.repeat(900)).length, 400);
});

test('revisar: aprueba o rechaza (con motivo) lo que se pidió', () => {
  const club = { owner: 'o', verification: { status: 'pending', evidence: EVIDENCE, requestedBy: 'o', requestedAt: now } };
  const ok = reviewVerification(club, 'admin1', 'approved', '', now);
  assert.equal(ok.status, 'approved');
  assert.equal(ok.reviewedBy, 'admin1');
  assert.equal(ok.evidence, EVIDENCE);
  assert.equal(reviewVerification(club, 'admin1', 'rejected', 'No coincide con el Instagram', now).note, 'No coincide con el Instagram');
  assert.throws(() => reviewVerification(club, 'admin1', 'rejected', ''), /motivo/);
  assert.throws(() => reviewVerification(club, 'admin1', 'pending'), /inválida/);
  assert.throws(() => reviewVerification({ owner: 'o' }, 'admin1', 'approved'), /no pidió/);
  // Se puede retirar una verificación ya aprobada.
  assert.equal(reviewVerification({ verification: { status: 'approved' } }, 'admin1', 'rejected', 'Suplantación').status, 'rejected');
});

test('verificación retirada: vuelve a none', () => {
  assert.equal(statusOf({ verification: REVOKED }), 'none');
});

test('requireAdmin: solo deja pasar a role admin', () => {
  const run = (user) => {
    let code = 200;
    let passed = false;
    requireAdmin({ user }, { status: (c) => { code = c; return { json: () => {} }; } }, () => { passed = true; });
    return passed ? 'next' : code;
  };
  assert.equal(run({ role: 'admin' }), 'next');
  assert.equal(run({ role: 'user' }), 403);
  assert.equal(run({ role: 'user', accountType: 'coach' }), 403);
  assert.equal(run(undefined), 403);
});

test('el rol no se puede fijar al registrarse ni al editar el perfil', () => {
  const src = require('node:fs').readFileSync(require.resolve('../routes/auth'), 'utf8');
  assert.ok(!/req\.body\??\.role\b/.test(src));
  assert.ok(!/\brole\s*[,}].*=\s*req\.body/.test(src));
});
