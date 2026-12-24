// Verificación de clubes: evita que alguien cree un club con el nombre y el
// logo de un team real y lo publique como si fuera suyo.
//
//   none     → club privado: solo se entra con su código de invitación.
//   pending  → el creador pidió la verificación y espera revisión.
//   approved → HybridPace comprobó que quien lo creó representa al team:
//              puede aparecer en la lista pública y se entra sin código.
//   rejected → no se aprobó (con el motivo); puede volver a pedirla.
//
// Solo un administrador de la plataforma (User.role === 'admin') aprueba o
// rechaza. Lógica pura: la usan routes/clubs.js, routes/admin.js y los tests.

const STATUSES = ['none', 'pending', 'approved', 'rejected'];
const MIN_EVIDENCE = 10;
const MAX_EVIDENCE = 400;

const bad = (message, status = 400) => Object.assign(new Error(message), { status });

const statusOf = (club) => (STATUSES.includes(club?.verification?.status) ? club.verification.status : 'none');
const isVerified = (club) => statusOf(club) === 'approved';

/** Lo que ve un miembro del club sobre su verificación. */
function verificationView(club) {
  const v = club?.verification || {};
  return {
    status: statusOf(club),
    evidence: v.evidence || '',
    note: v.note || '',
    requestedAt: v.requestedAt || null,
    reviewedAt: v.reviewedAt || null,
  };
}

/** Texto con que el creador demuestra que representa al team (Instagram o
 *  web del club y cómo contactarlo). Lanza si es muy corto. */
function cleanEvidence(value) {
  const text = String(value ?? '').trim().slice(0, MAX_EVIDENCE);
  if (text.length < MIN_EVIDENCE) {
    throw bad('Cuéntanos cómo comprobar que representas al club (Instagram o web del club y un contacto)');
  }
  return text;
}

/** Nueva verificación al pedirla. Solo el creador; no si ya está aprobada. */
function requestVerification(club, userId, evidence, now = new Date()) {
  if (String(club.owner?._id ?? club.owner) !== String(userId)) throw bad('Solo el creador del club puede pedir la verificación', 403);
  if (isVerified(club)) throw bad('El club ya está verificado');
  return { status: 'pending', evidence: cleanEvidence(evidence), note: '', requestedBy: userId, requestedAt: now, reviewedBy: null, reviewedAt: null };
}

/** Nueva verificación tras la revisión de un administrador. */
function reviewVerification(club, adminId, status, note, now = new Date()) {
  if (!['approved', 'rejected'].includes(status)) throw bad('Decisión inválida');
  if (statusOf(club) === 'none') throw bad('Ese club no pidió verificación');
  const text = String(note ?? '').trim().slice(0, 280);
  if (status === 'rejected' && text.length < 3) throw bad('Escribe el motivo del rechazo');
  const v = club.verification?.toObject ? club.verification.toObject() : { ...club.verification };
  return { ...v, status, note: text, reviewedBy: adminId, reviewedAt: now };
}

/** Verificación en blanco: el control del club pasó a alguien que el creador
 *  no eligió (heredó un miembro al borrarse la cuenta del dueño). */
const REVOKED = { status: 'none', evidence: '', note: '', requestedBy: null, requestedAt: null, reviewedBy: null, reviewedAt: null };

module.exports = {
  STATUSES, MIN_EVIDENCE, MAX_EVIDENCE, REVOKED, statusOf, isVerified, verificationView, cleanEvidence,
  requestVerification, reviewVerification,
};
