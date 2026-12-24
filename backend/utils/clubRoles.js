// Roles dentro de un club (funciones puras, sin base de datos).
//
//   owner  → creador del club. Edita todo, nombra o quita co-admins.
//   admin  → co-organizador (coach, capitán de grupo). Edita el club,
//            programa salidas y, más adelante, gestiona eventos e inscritos.
//   member → corredor del club.
//
// Ver docs/PANEL.md.

const ROLES = ['owner', 'admin', 'member'];
const MAX_ADMINS = 10;

const same = (a, b) => String(a?._id ?? a) === String(b?._id ?? b);

/** Rol de `userId` en `club` ({ owner, admins, members }) o null si no es miembro. */
function clubRole(club, userId) {
  if (!club || !userId) return null;
  if (same(club.owner, userId)) return 'owner';
  const isMember = (club.members || []).some((m) => same(m, userId));
  if (!isMember) return null;
  if ((club.admins || []).some((a) => same(a, userId))) return 'admin';
  return 'member';
}

/** ¿Puede organizar el club (editar metas, salidas, eventos)? */
function canManage(club, userId) {
  const r = clubRole(club, userId);
  return r === 'owner' || r === 'admin';
}

/**
 * Nueva lista de co-admins tras nombrar (`makeAdmin = true`) o quitar a
 * `targetId`. Lanza Error con `status` si la operación no es válida.
 */
function setAdmin(club, targetId, makeAdmin) {
  const admins = (club.admins || []).filter((a) => !same(a, targetId));
  if (!makeAdmin) return admins;
  if (same(club.owner, targetId)) throw Object.assign(new Error('El creador ya organiza el club'), { status: 400 });
  if (!(club.members || []).some((m) => same(m, targetId))) {
    throw Object.assign(new Error('Esa persona no es miembro del club'), { status: 400 });
  }
  if (admins.length >= MAX_ADMINS) {
    throw Object.assign(new Error(`Máximo ${MAX_ADMINS} co-admins por club`), { status: 400 });
  }
  return [...admins, targetId];
}

/** ¿Puede salir del club? El creador solo si deja a un organizador que él
 *  nombró (o si es el último): el control nunca pasa a un miembro cualquiera. */
function canLeave(club, leaverId, remainingMembers) {
  if (!same(club.owner, leaverId) || !remainingMembers.length) return true;
  return (club.admins || []).some((a) => !same(a, leaverId) && remainingMembers.some((m) => same(m, a)));
}

/**
 * Al salir alguien: deja de ser admin y, si era el dueño, el club pasa al
 * primer co-admin (o al primer miembro). Devuelve { owner, admins, unvetted }.
 * `unvetted` = heredó un miembro que el creador no eligió (solo pasa al
 * borrarse la cuenta del dueño; al salir a mano lo impide [canLeave]): quien
 * llama debe quitarle la verificación al club.
 */
function afterLeave(club, leaverId, remainingMembers) {
  let admins = (club.admins || []).filter((a) => !same(a, leaverId) && remainingMembers.some((m) => same(m, a)));
  let owner = club.owner;
  if (same(club.owner, leaverId)) {
    const unvetted = !admins.length;
    owner = admins[0] ?? remainingMembers[0];
    admins = admins.filter((a) => !same(a, owner));
    return { owner, admins, unvetted };
  }
  return { owner, admins, unvetted: false };
}

module.exports = { ROLES, MAX_ADMINS, clubRole, canManage, setAdmin, canLeave, afterLeave };
