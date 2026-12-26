const mongoose = require('mongoose');

// Intento de una prueba personal ("flexiones en 1 minuto": 32). El nivel
// (Bronce → Leyenda) sale del mejor intento. Ver utils/arena.js (TESTS).
const skillAttemptSchema = new mongoose.Schema({
  user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  test: { type: String, required: true },
  value: { type: Number, required: true, min: 0 },
}, { timestamps: true });

skillAttemptSchema.index({ user: 1, test: 1, value: -1 });
skillAttemptSchema.index({ user: 1, createdAt: -1 });

module.exports = mongoose.model('SkillAttempt', skillAttemptSchema);
