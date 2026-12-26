const mongoose = require('mongoose');

// Un registro dentro de un reto entre amigos ("+20 flexiones"). `day` es el
// día local AAAA-MM-DD. En pasos hay uno por día (el total del podómetro).
const arenaLogSchema = new mongoose.Schema({
  challenge: { type: mongoose.Schema.Types.ObjectId, ref: 'ArenaChallenge', required: true },
  user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  day: { type: String, required: true },
  amount: { type: Number, required: true, min: 0 },
}, { timestamps: true });

arenaLogSchema.index({ challenge: 1, user: 1, day: 1 });

module.exports = mongoose.model('ArenaLog', arenaLogSchema);
