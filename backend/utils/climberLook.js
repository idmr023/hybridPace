// Aspecto del avatar de La Expedición: lo elige la persona al crear la cuenta y lo
// cambia en Editar perfil. Son índices de paletas que dibuja la app
// (lib/models/climber_look.dart ↔ este archivo: mantener sincronizados).
const LOOK_OPTIONS = {
  skin: 6,       // tonos de piel
  face: 5,       // caras (ojos y boca)
  hair: 6,       // peinados (0 = sin pelo)
  hairColor: 6,  // colores de pelo
  color: 6,      // color de la ropa
};

const DEFAULT_LOOK = { skin: 1, face: 0, hair: 1, hairColor: 0, color: 0 };

/**
 * Aspecto válido a partir de lo que mande el cliente, o null si no sirve
 * (no es un objeto, o trae un índice fuera de su paleta). Lo que no venga
 * toma el valor por defecto.
 */
function normalizeLook(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) return null;
  const look = {};
  for (const [key, count] of Object.entries(LOOK_OPTIONS)) {
    const v = input[key];
    if (v === undefined || v === null) {
      look[key] = DEFAULT_LOOK[key];
      continue;
    }
    if (!Number.isInteger(v) || v < 0 || v >= count) return null;
    look[key] = v;
  }
  return look;
}

/** Aspecto guardado de un usuario (o el de serie si aún no eligió). */
function lookOf(user) {
  return normalizeLook(user && user.look && typeof user.look.toObject === 'function' ? user.look.toObject() : user && user.look)
    || { ...DEFAULT_LOOK };
}

module.exports = { LOOK_OPTIONS, DEFAULT_LOOK, normalizeLook, lookOf };
