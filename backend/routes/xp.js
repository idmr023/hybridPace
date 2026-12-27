const express = require('express');
const auth = require('../middleware/auth');
const UserReward = require('../models/UserReward');
const PersonalRecord = require('../models/PersonalRecord');
const { REWARDS, WEIGHT_REWARDS, TIERS, progressToNext, getUserXpData, applyXpData } = require('../services/xpService');

const router = express.Router();

router.get('/', auth, async (req, res) => {
  try {
    const data = await getUserXpData(req.user);
    const { totalSteps, stepsXp, gymXp, gameXp, runXp, adjust, totalXp, level, bestLevel, tier } = data;
    // Guarda el nivel al día (puede haber bajado por el ranking semanal).
    if (req.user.xp !== totalXp || req.user.level !== level || (req.user.bestLevel || 0) !== bestLevel) {
      applyXpData(req.user, data);
      await req.user.save();
    }
    const progress = progressToNext(totalXp, level);
    const claimed = await UserReward.find({ user: req.user._id });
    const claimedRewards = claimed.map(c => c.reward);
    const next = TIERS[tier.index + 1] || null;

    const availableRewards = Object.values(REWARDS).map(r => ({
      ...r,
      // Lo alcanzado no se pierde al bajar de nivel.
      unlocked: bestLevel >= r.level,
      claimed: claimedRewards.includes(r.key),
    }));

    res.json({
      xp: totalXp,
      stepsXp,
      gymXp,
      gameXp,
      runXp,
      adjust,
      totalSteps,
      level,
      bestLevel,
      // Liga = tramo de niveles; next: la siguiente y desde qué nivel.
      tier,
      nextTier: next ? { ...next, levelsLeft: next.minLevel - level } : null,
      tiers: TIERS,
      title: req.user.title || '',
      progress: {
        earned: progress.earned,
        needed: progress.needed,
        percent: Math.round(progress.progress),
      },
      rewards: availableRewards,
    });
  } catch (error) {
    res.status(500).json({ error: 'Error al obtener XP' });
  }
});

router.get('/rewards', auth, async (req, res) => {
  try {
    const { totalSteps, totalXp, level, bestLevel } = await getUserXpData(req.user);
    const claimed = await UserReward.find({ user: req.user._id });
    const claimedRewards = claimed.map(c => c.reward);

    const rewards = Object.values(REWARDS).map(r => ({
      ...r,
      unlocked: bestLevel >= r.level,
      claimed: claimedRewards.includes(r.key),
    }));

    res.json({ rewards, level, xp: totalXp, totalSteps });
  } catch (error) {
    res.status(500).json({ error: 'Error al obtener recompensas' });
  }
});

router.post('/claim/:rewardKey', auth, async (req, res) => {
  try {
    const { rewardKey } = req.params;

    if (!REWARDS[rewardKey]) {
      return res.status(400).json({ error: 'Recompensa no válida' });
    }

    const { totalXp, level, bestLevel } = await getUserXpData(req.user);
    const reward = REWARDS[rewardKey];

    if (bestLevel < reward.level) {
      return res.status(403).json({ error: 'No has alcanzado el nivel requerido' });
    }

    const existing = await UserReward.findOne({ user: req.user._id, reward: rewardKey });
    if (existing) {
      return res.status(400).json({ error: 'Recompensa ya reclamada' });
    }

    await UserReward.create({ user: req.user._id, reward: rewardKey });

    if (reward.title) req.user.title = reward.title;
    if (reward.avatar) req.user.avatar = reward.avatar;
    await req.user.save();

    res.json({
      success: true,
      reward,
      user: {
        id: req.user._id,
        username: req.user.username,
        displayName: req.user.displayName,
        role: req.user.role,
        avatar: req.user.avatar,
        xp: totalXp,
        level,
        title: req.user.title,
      },
    });
  } catch (error) {
    res.status(500).json({ error: 'Error al reclamar recompensa' });
  }
});

router.get('/weight-rewards', auth, async (req, res) => {
  try {
    const topPR = await PersonalRecord.findOne({ user: req.user._id })
      .sort({ maxWeightKg: -1 })
      .select('maxWeightKg');
    const maxKg = topPR?.maxWeightKg || 0;

    const rewards = Object.values(WEIGHT_REWARDS).map(r => ({
      ...r,
      unlocked: maxKg >= r.minKg,
    }));

    res.json({ rewards, maxKg });
  } catch (error) {
    res.status(500).json({ error: 'Error al obtener logros de peso' });
  }
});

module.exports = router;
