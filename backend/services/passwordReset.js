const crypto = require('crypto');

// Recuperar la contraseña con un código de 6 dígitos enviado al correo de la
// cuenta. Lógica pura (sin Mongo ni red); las rutas están en routes/auth.js.
// Ver docs/AUTH.md («Recuperar contraseña»).

const CODE_TTL_MS = 15 * 60 * 1000; // vence a los 15 minutos
const MAX_ATTEMPTS = 5; // luego hay que pedir otro
const RESEND_COOLDOWN_MS = 60 * 1000; // no más de un correo por minuto

/** Código de 6 dígitos (con ceros a la izquierda). */
function generateCode() {
  return String(crypto.randomInt(0, 1000000)).padStart(6, '0');
}

/** Huella del código ligada al usuario: en la base nunca va el código. */
function hashCode(userId, code) {
  return crypto.createHash('sha256').update(`${userId}:${code}`).digest('hex');
}

/** Lo que se guarda en user.passwordReset al enviar un código. */
function newReset(userId, code, now = Date.now()) {
  return { codeHash: hashCode(userId, code), expiresAt: new Date(now + CODE_TTL_MS), attempts: 0, sentAt: new Date(now) };
}

/** ¿Ya se envió uno hace menos de un minuto? (no se reenvía). */
function inCooldown(reset, now = Date.now()) {
  return !!reset?.sentAt && now - new Date(reset.sentAt).getTime() < RESEND_COOLDOWN_MS;
}

/**
 * Revisa el código escrito. → 'ok' | 'expired' (no hay o venció) |
 * 'locked' (demasiados intentos) | 'wrong'.
 */
function checkCode(userId, reset, code, now = Date.now()) {
  if (!reset?.codeHash || !reset.expiresAt || new Date(reset.expiresAt).getTime() <= now) return 'expired';
  if ((reset.attempts || 0) >= MAX_ATTEMPTS) return 'locked';
  const typed = String(code ?? '').replace(/\D/g, '');
  if (typed.length !== 6) return 'wrong';
  const a = Buffer.from(hashCode(userId, typed), 'hex');
  const b = Buffer.from(reset.codeHash, 'hex');
  return a.length === b.length && crypto.timingSafeEqual(a, b) ? 'ok' : 'wrong';
}

/** Correo con el código. */
function resetEmail({ name, code }) {
  const hi = name ? `Hola ${name},` : 'Hola,';
  return {
    subject: `${code} es tu código para cambiar la contraseña`,
    text: `${hi}\n\nTu código de HybridPace para cambiar la contraseña es ${code}. Vence en 15 minutos.\n\nSi no lo pediste, ignora este correo: tu contraseña no cambia.`,
    html: `<p>${hi}</p><p>Tu código de HybridPace para cambiar la contraseña es:</p><p style="font-size:28px;font-weight:700;letter-spacing:6px">${code}</p><p>Vence en 15 minutos.</p><p style="color:#777">Si no lo pediste, ignora este correo: tu contraseña no cambia.</p>`,
  };
}

module.exports = { CODE_TTL_MS, MAX_ATTEMPTS, RESEND_COOLDOWN_MS, generateCode, hashCode, newReset, inCooldown, checkCode, resetEmail };
