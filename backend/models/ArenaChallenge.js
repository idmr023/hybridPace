const mongoose = require('mongoose');

// Reto entre amigos de cualquier tipo (pasos, flexiones, km…): 1 vs 1 o en
// grupo (hasta 20). Se entra por código o por invitación de un amigo. Sin
// apuestas: las apuestas quedan en los retos de pasos (models/Challenge.js).
// Ver docs/FRIENDS.md.
const arenaChallengeSchema = new mongoose.Schema({
  code: { type: String, required: true, unique: true, uppercase: true },
  creator: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  type: { type: String, required: true },
  mode: { type: String, enum: ['duel', 'group'], default: 'duel' },
  title: { type: String, default: '', maxlength: 40 },
  durationDays: { type: Number, required: true },
  startDate: { type: Date, required: true },
  endDate: { type: Date, required: true },
  participants: [{
    user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    joinedAt: { type: Date, default: Date.now },
    _id: false,
  }],
  // Amigos invitados que aún no responden.
  invited: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }],
  // Al terminar (cierre perezoso al consultarlo).
  finishedAt: { type: Date, default: null },
  winners: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }],
}, { timestamps: true });

arenaChallengeSchema.index({ 'participants.user': 1, endDate: -1 });
arenaChallengeSchema.index({ invited: 1 });

module.exports = mongoose.model('ArenaChallenge', arenaChallengeSchema);
