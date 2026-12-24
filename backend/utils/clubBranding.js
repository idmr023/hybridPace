// «Modo club»: el club principal de una cuenta le da a la app su color de
// acento y pone lo del club primero en Inicio. Lógica pura (routes + tests).

/** Colores que un club puede elegir. Mismas claves que `AppTheme.accents`
 *  de la app (lib/config/theme.dart): mantener sincronizados. */
const CLUB_ACCENTS = ['orange', 'pink', 'purple', 'blue', 'teal', 'green'];
const DEFAULT_ACCENT = 'orange';

/** Clave de color válida, o null. */
function cleanAccent(value) {
  return CLUB_ACCENTS.includes(value) ? value : null;
}

// La app sube un PNG de 512 px ya recortado en cuadrado.
const MAX_LOGO_BYTES = 1024 * 1024;

/** Tipo de imagen según sus primeros bytes (no se confía en lo que diga el
 *  cliente), o null si no es JPEG, PNG ni WebP. */
function sniffImage(buf) {
  if (!Buffer.isBuffer(buf) || buf.length < 12) return null;
  if (buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return 'image/jpeg';
  if (buf.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'image/png';
  if (buf.toString('ascii', 0, 4) === 'RIFF' && buf.toString('ascii', 8, 12) === 'WEBP') return 'image/webp';
  return null;
}

/** Logo en base64 → `{ contentType, data }`. Lanza Error con `status` 400 si
 *  no es una imagen válida o pesa demasiado. */
function parseLogo(base64) {
  const bad = (message) => Object.assign(new Error(message), { status: 400 });
  if (typeof base64 !== 'string' || !base64) throw bad('Falta la imagen del logo');
  const data = Buffer.from(base64.replace(/^data:[^,]*,/, ''), 'base64');
  if (data.length > MAX_LOGO_BYTES) throw bad('El logo pesa demasiado (máximo 1 MB)');
  const contentType = sniffImage(data);
  if (!contentType) throw bad('El logo debe ser una imagen JPG, PNG o WebP');
  return { contentType, data };
}

/** Lo que la app necesita del club principal (va dentro del usuario).
 *  `logoVersion` > 0 = tiene logo en `/api/public/clubs/:id/logo?v=`. */
function clubBrand(club) {
  if (!club) return null;
  return {
    id: String(club._id),
    name: club.name,
    accent: cleanAccent(club.accent) || DEFAULT_ACCENT,
    logoVersion: Number(club.logoVersion) || 0,
    // Verificado por HybridPace (utils/clubVerification.js).
    verified: club.verification?.status === 'approved',
  };
}

/** Lo que se ve de un club sin ser miembro (alta de la cuenta): nunca el
 *  código ni la lista de miembros. */
function publicClubView(club) {
  return {
    ...clubBrand(club),
    description: club.description || '',
    membersCount: Array.isArray(club.members) ? club.members.length : 0,
  };
}

/** Texto de búsqueda → expresión segura (sin metacaracteres), o null. */
function searchRegex(q) {
  const text = String(q || '').trim().slice(0, 40);
  if (text.length < 2) return null;
  return new RegExp(text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i');
}

module.exports = {
  CLUB_ACCENTS, DEFAULT_ACCENT, MAX_LOGO_BYTES, cleanAccent, clubBrand, publicClubView, searchRegex, sniffImage, parseLogo,
};
