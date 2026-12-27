// Rango unificado: un solo número de puntos. El nivel sale de los puntos y
// cada tramo de 10 niveles es una liga (Bronce → Leyenda). Se suma con la
// actividad (pasos, gimnasio, juego, correr, bici, nadar) y se gana o pierde
// con el ranking semanal y los duelos (User.rankAdjust). Ver docs/LEAGUES.md.
const mongoose = require('mongoose');
const StepEntry = require('../models/StepEntry');
const TrackingSession = require('../models/TrackingSession');
const TrainingSession = require('../models/TrainingSession');

const TIERS = [
  { index: 0, key: 'bronce', name: 'Bronce', color: '#CD7F32', minLevel: 0 },
  { index: 1, key: 'plata', name: 'Plata', color: '#C0C8D4', minLevel: 10 },
  { index: 2, key: 'oro', name: 'Oro', color: '#F59E0B', minLevel: 20 },
  { index: 3, key: 'platino', name: 'Platino', color: '#5EEAD4', minLevel: 30 },
  { index: 4, key: 'diamante', name: 'Diamante', color: '#60A5FA', minLevel: 40 },
  { index: 5, key: 'leyenda', name: 'Leyenda', color: '#A855F7', minLevel: 50 },
];

/** Liga de un nivel: cada 10 niveles, una liga. */
function tierForLevel(level) {
  return TIERS[Math.max(0, Math.min(TIERS.length - 1, Math.floor((level || 0) / 10)))];
}

// Puntos por km según el deporte (1 km a pie ≈ 1300 pasos ≈ 130 puntos).
const KM_POINTS = { run: 100, trail: 120, walk: 60, hike: 80, ride: 30, swim: 400 };

const REWARDS = {
  reward_10: { key: 'reward_10', level: 10, title: 'Caminante', avatar: 'walker' },
  reward_20: { key: 'reward_20', level: 20, title: 'Maratonista', avatar: 'marathon' },
  reward_30: { key: 'reward_30', level: 30, title: 'Ultramaratonista', avatar: 'ultra' },
  reward_40: { key: 'reward_40', level: 40, title: 'Leyenda', avatar: 'legend' },
  reward_50: { key: 'reward_50', level: 50, title: 'Titán', avatar: 'titan' },
};

const WEIGHT_REWARDS = {
  pr_25: { key: 'pr_25', minKg: 25, title: 'Principiante', icon: 'fitness_center', description: 'Levanta 25kg en un ejercicio' },
  pr_50: { key: 'pr_50', minKg: 50, title: 'Intermedio', icon: 'fitness_center', description: 'Levanta 50kg en un ejercicio' },
  pr_75: { key: 'pr_75', minKg: 75, title: 'Avanzado', icon: 'fitness_center', description: 'Levanta 75kg en un ejercicio' },
  pr_100: { key: 'pr_100', minKg: 100, title: 'Experto', icon: 'fitness_center', description: 'Levanta 100kg en un ejercicio' },
  pr_150: { key: 'pr_150', minKg: 150, title: 'Élite', icon: 'fitness_center', description: 'Levanta 150kg en un ejercicio' },
  pr_200: { key: 'pr_200', minKg: 200, title: 'Master', icon: 'fitness_center', description: 'Levanta 200kg en un ejercicio' },
};

function xpForLevel(level) {
  return (1000 * level * (level + 1)) / 2;
}

function levelFromXp(totalXp) {
  let l = 0;
  while (xpForLevel(l + 1) <= totalXp) l++;
  return l;
}

function xpFromSteps(totalSteps) {
  return Math.floor(totalSteps / 10);
}

function progressToNext(totalXp, currentLevel) {
  const currentLevelXp = xpForLevel(currentLevel);
  const nextLevelXp = xpForLevel(currentLevel + 1);
  const needed = nextLevelXp - currentLevelXp;
  const earned = totalXp - currentLevelXp;
  return { earned, needed, progress: needed > 0 ? (earned / needed) * 100 : 100 };
}

function bestRewardForLevel(level) {
  return Object.values(REWARDS)
    .filter(r => level >= r.level)
    .sort((a, b) => b.level - a.level)[0] || null;
}

function bestTitleForLevel(level) {
  const reward = bestRewardForLevel(level);
  return reward ? reward.title : '';
}

async function getTotalSteps(userId) {
  const result = await StepEntry.aggregate([
    { $match: { user: userId } },
    { $group: { _id: null, total: { $sum: '$steps' } } }
  ]);
  return result[0]?.total || 0;
}

/**
 * Puntos por kilómetros: carreras en vivo y sesiones (Strava, GPX, a mano).
 * Si un mismo día hay de las dos (la misma carrera grabada dos veces), cuenta
 * el mayor de los dos totales de ese día.
 */
function kmPoints(liveDays, sessionDays) {
  const byDay = new Map();
  const add = (rows, slot) => {
    for (const r of rows) {
      const cur = byDay.get(r.day) || { live: 0, sessions: 0 };
      cur[slot] += r.points;
      byDay.set(r.day, cur);
    }
  };
  add(liveDays, 'live');
  add(sessionDays, 'sessions');
  let total = 0;
  for (const d of byDay.values()) total += Math.max(d.live, d.sessions);
  return Math.floor(total);
}

async function getRunXp(userId) {
  const id = new mongoose.Types.ObjectId(String(userId));
  const perKm = {
    $switch: {
      branches: Object.entries(KM_POINTS).map(([sport, pts]) => ({ case: { $eq: [{ $ifNull: ['$sport', 'run'] }, sport] }, then: pts })),
      default: 0,
    },
  };
  const pointsExpr = (field, divisor) => ({ $multiply: [{ $divide: [{ $ifNull: [field, 0] }, divisor] }, perKm] });
  const [live, sessions] = await Promise.all([
    TrackingSession.aggregate([
      { $match: { runner: id, status: 'completed', deletedAt: null } },
      { $group: { _id: { $dateToString: { format: '%Y-%m-%d', date: '$startedAt', timezone: '-05:00' } }, points: { $sum: pointsExpr('$totalDistance', 1) } } },
    ]),
    TrainingSession.aggregate([
      { $match: { user: id, distance: { $gt: 0 } } },
      { $group: { _id: { $dateToString: { format: '%Y-%m-%d', date: '$startDate', timezone: '-05:00' } }, points: { $sum: pointsExpr('$distance', 1000) } } },
    ]),
  ]);
  const rows = (list) => list.map((r) => ({ day: r._id, points: r.points || 0 }));
  return kmPoints(rows(live), rows(sessions));
}

/** Puntos totales: actividad + lo ganado o perdido (nunca menos de 0). */
function totalPoints({ stepsXp, gymXp, gameXp, runXp, adjust }) {
  return Math.max(0, Math.round(stepsXp + gymXp + gameXp + runXp + adjust));
}

async function getUserXpData(user) {
  const [totalSteps, runXp] = await Promise.all([getTotalSteps(user._id), getRunXp(user._id)]);
  const stepsXp = xpFromSteps(totalSteps);
  const gymXp = user.gymXp || 0;
  const gameXp = user.gameXp || 0;
  const adjust = user.rankAdjust || 0;
  const totalXp = totalPoints({ stepsXp, gymXp, gameXp, runXp, adjust });
  const level = levelFromXp(totalXp);
  const bestLevel = Math.max(user.bestLevel || 0, level);
  return { totalSteps, stepsXp, gymXp, gameXp, runXp, adjust, totalXp, level, bestLevel, tier: tierForLevel(level) };
}

/** Deja en [user] los puntos, el nivel, el mejor nivel y el título (sin guardar). */
function applyXpData(user, data) {
  user.xp = data.totalXp;
  user.level = data.level;
  user.bestLevel = data.bestLevel;
  // El título es un logro: depende del mejor nivel alcanzado.
  const title = bestTitleForLevel(data.bestLevel);
  if (title && user.title !== title) user.title = title;
}

async function refreshUserLevel(user) {
  const data = await getUserXpData(user);
  applyXpData(user, data);
  await user.save();
  return { xp: data.totalXp, level: data.level, title: user.title, tier: data.tier };
}

/**
 * Puntos que da o quita el puesto de la semana: una parte del tramo del
 * nivel actual (a más nivel, más puntos en juego). Varias semanas malas
 * seguidas bajan de nivel, y con el nivel, de liga.
 */
function weeklyPointsDelta(level, result) {
  const span = xpForLevel(level + 1) - xpForLevel(level);
  if (result === 'promoted') return Math.round(span * 0.25);
  if (result === 'demoted') return -Math.round(span * 0.15);
  return 0;
}

module.exports = {
  TIERS,
  KM_POINTS,
  tierForLevel,
  kmPoints,
  getRunXp,
  totalPoints,
  applyXpData,
  weeklyPointsDelta,
  REWARDS,
  WEIGHT_REWARDS,
  xpForLevel,
  levelFromXp,
  xpFromSteps,
  progressToNext,
  bestRewardForLevel,
  bestTitleForLevel,
  getTotalSteps,
  getUserXpData,
  refreshUserLevel,
};
