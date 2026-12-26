// Reglas puras de la red de amigos (ver docs/FRIENDS.md y routes/friends.js).

const MAX_FRIENDS = 200;
const MAX_PENDING_OUT = 50;
const FEATURE = 'steps'; // «Retos entre amigos» en utils/signup.js

/** Los dos ids ordenados: la clave única de la pareja. */
function pairOf(x, y) {
  const [a, b] = [String(x), String(y)].sort();
  return { a, b };
}

/** El otro de la pareja. */
const otherOf = (f, me) => (String(f.a) === String(me) ? f.b : f.a);

/** ¿La cuenta tiene activos los retos entre amigos? (sin lista = todo activo). */
function usesFriends(user) {
  return !Array.isArray(user?.features) || !user.features.length || user.features.includes(FEATURE);
}

/**
 * Relación vista por `me`: none | friends | outgoing (yo la envié) | incoming
 * (me la enviaron). `f` puede ser null.
 */
function relationFor(f, me) {
  if (!f) return 'none';
  if (f.status === 'accepted') return 'friends';
  return String(f.requester) === String(me) ? 'outgoing' : 'incoming';
}

/**
 * Qué pasa al pedir amistad. → {action: 'create'|'accept'|'noop', relation}
 * | {error, status}. `counts` = {friends, pendingOut} de quien pide.
 */
function requestDecision({ me, target, existing, counts = {} }) {
  if (!target) return { error: 'Usuario no encontrado', status: 404 };
  if (String(target._id) === String(me._id)) return { error: 'No puedes agregarte a ti', status: 400 };
  if (!usesFriends(me)) return { error: 'Activa «Retos entre amigos» en Funciones de la app', status: 403 };
  if (!usesFriends(target)) return { error: 'Esa persona no usa retos entre amigos', status: 403 };
  const rel = relationFor(existing, me._id);
  if (rel === 'friends' || rel === 'outgoing') return { action: 'noop', relation: rel };
  if ((counts.friends || 0) >= MAX_FRIENDS) return { error: `Máximo ${MAX_FRIENDS} amigos`, status: 400 };
  if (rel === 'incoming') return { action: 'accept', relation: 'friends' };
  if ((counts.pendingOut || 0) >= MAX_PENDING_OUT) return { error: 'Tienes demasiadas solicitudes sin responder', status: 400 };
  return { action: 'create', relation: 'outgoing' };
}

/** Texto de búsqueda seguro para RegExp, o null si es muy corto. */
function searchPattern(q) {
  const s = String(q ?? '').trim().replace(/^@/, '').slice(0, 30);
  if (s.length < 2) return null;
  return new RegExp(s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i');
}

/** Lo que se muestra de otra cuenta. */
const publicUser = (u) => u && ({ _id: u._id, username: u.username, name: u.displayName || u.username, avatar: u.avatar || null, level: u.level || 0 });

module.exports = { MAX_FRIENDS, MAX_PENDING_OUT, FEATURE, pairOf, otherOf, usesFriends, relationFor, requestDecision, searchPattern, publicUser };
