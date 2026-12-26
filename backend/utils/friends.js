const Club = require('../models/Club');
const Challenge = require('../models/Challenge');
const Friendship = require('../models/Friendship');

/**
 * "Amigos" = compañeros de club + rivales de retos + amigos aceptados. Devuelve ObjectIds
 * únicos (sin el propio usuario).
 */
async function friendIds(userId) {
  const [clubs, challenges, friendships] = await Promise.all([
    Club.find({ members: userId }).select('members').lean(),
    Challenge.find({ $or: [{ creator: userId }, { opponent: userId }] }).select('creator opponent').limit(200).lean(),
    Friendship.find({ $or: [{ a: userId }, { b: userId }], status: 'accepted' }).select('a b').limit(400).lean(),
  ]);
  const ids = new Map();
  const add = (id) => { if (id && String(id) !== String(userId)) ids.set(String(id), id); };
  for (const c of clubs) c.members.forEach(add);
  for (const ch of challenges) { add(ch.creator); add(ch.opponent); }
  for (const f of friendships) { add(f.a); add(f.b); }
  return [...ids.values()];
}

module.exports = { friendIds };
