const mongoose = require('mongoose');

// Amistad entre dos cuentas (solicitud → aceptada). Un solo documento por
// pareja: `a` y `b` son los dos ids ordenados, así no puede haber dos
// solicitudes cruzadas. Ver docs/FRIENDS.md.
const friendshipSchema = new mongoose.Schema({
  a: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  b: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  requester: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  status: { type: String, enum: ['pending', 'accepted'], default: 'pending' },
  acceptedAt: { type: Date, default: null },
}, { timestamps: true });

friendshipSchema.index({ a: 1, b: 1 }, { unique: true });
friendshipSchema.index({ a: 1, status: 1 });
friendshipSchema.index({ b: 1, status: 1 });

module.exports = mongoose.model('Friendship', friendshipSchema);
