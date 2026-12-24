// Datos del alta por pasos (nombre y edad, dónde vive, contacto, cuerpo,
// objetivo y para qué usa la app). Lógica pura: la usan routes/auth.js y
// los tests. Mantener FEATURES sincronizado con lib/models/app_features.dart.

/** Usos de la app que cada cuenta activa o desactiva. Los minijuegos, la
 *  billetera y el coach no están aquí: vienen siempre activos. */
const FEATURES = ['run', 'trail', 'ride', 'swim', 'gym', 'steps', 'nutrition', 'body'];

const MIN_AGE = 13;
const MAX_AGE = 100;

/** Correo en minúsculas, o null si no es válido. */
function normalizeEmail(value) {
  if (typeof value !== 'string') return null;
  const email = value.trim().toLowerCase();
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email)) return null;
  return email;
}

/** Celular de Perú: 9 dígitos que empiezan en 9 (acepta +51 y espacios). */
function normalizePhone(value) {
  if (typeof value !== 'string' && typeof value !== 'number') return null;
  let digits = String(value).replace(/[^\d]/g, '');
  if (digits.length === 11 && digits.startsWith('51')) digits = digits.slice(2);
  return /^9\d{8}$/.test(digits) ? digits : null;
}

/** Lista sin repetidos de usos válidos, o null si no queda ninguno. */
function normalizeFeatures(value) {
  if (!Array.isArray(value)) return null;
  const list = FEATURES.filter((f) => value.includes(f));
  return list.length ? list : null;
}

/** Año de nacimiento a partir de la edad, o null si la edad no es válida. */
function birthYearFromAge(age, now = new Date()) {
  if (!Number.isInteger(age) || age < MIN_AGE || age > MAX_AGE) return null;
  return now.getFullYear() - age;
}

/** País, departamento o provincia: texto corto, o null. */
function cleanPlace(value) {
  if (typeof value !== 'string') return null;
  const text = value.trim();
  return text.length >= 2 && text.length <= 60 ? text : null;
}

/** Base del usuario interno cuando la cuenta se crea con correo: la parte
 *  antes de la @ con solo letras, números, _ y . (3–16 caracteres). */
function usernameBase(email) {
  const local = String(email).split('@')[0].replace(/[^a-zA-Z0-9_.]/g, '').slice(0, 16);
  return local.length >= 3 ? local : `${local}user`.slice(0, 16);
}

module.exports = {
  FEATURES,
  MIN_AGE,
  MAX_AGE,
  normalizeEmail,
  normalizePhone,
  normalizeFeatures,
  birthYearFromAge,
  cleanPlace,
  usernameBase,
};
