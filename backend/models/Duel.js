const mongoose = require('mongoose');

// Duelo de repeticiones verificadas con la cámara (ver utils/duels.js y
// docs/DUELS.md). async: el retador deja su serie y alguien de su liga tiene
// 24 h para aceptarlo. live: los dos hacen la serie a la vez.
const setSchema = new mongoose.Schema({
  user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  level: { type: Number, default: 0 },
  reps: { type: Number, default: null }, // null = aún no juega
  at: { type: Date, default: null },
  points: { type: Number, default: 0 }, // puntos de rango que ganó (+) o perdió (−)
}, { _id: false });

const duelSchema = new mongoose.Schema({
  exercise: { type: String, required: true },
  mode: { type: String, enum: ['async', 'live'], required: true },
  tier: { type: Number, required: true }, // liga en la que se juega
  // async: open → accepted → done | expired | cancelled
  // live: waiting → ready → done | expired | cancelled
  status: { type: String, enum: ['open', 'accepted', 'waiting', 'ready', 'done', 'expired', 'cancelled'], required: true },
  challenger: { type: setSchema, required: true },
  rival: { type: setSchema, default: () => ({}) },
  expiresAt: { type: Date, default: null }, // async: hasta cuándo se puede aceptar
  playBy: { type: Date, default: null }, // async: hasta cuándo juega el rival
  startAt: { type: Date, default: null }, // live: inicio común de la serie
  winner: { type: String, enum: ['challenger', 'rival', 'draw', null], default: null },
  settled: { type: Boolean, default: false },
}, { timestamps: true });

duelSchema.index({ status: 1, mode: 1, exercise: 1, tier: 1, createdAt: 1 });
duelSchema.index({ 'challenger.user': 1, createdAt: -1 });
duelSchema.index({ 'rival.user': 1, createdAt: -1 });

module.exports = mongoose.model('Duel', duelSchema);
