const mongoose = require('mongoose');

// Ánimo a otro escalador de La Expedición: uno por pareja y día (de Lima).
// Ver docs/EXPEDICION.md.
const summitCheerSchema = new mongoose.Schema({
  from: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  to: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  week: { type: String, required: true }, // clave ISO de la semana, p. ej. 2027-W01
  day: { type: String, required: true },  // YYYY-MM-DD (Lima)
}, { timestamps: true });

summitCheerSchema.index({ from: 1, to: 1, day: 1 }, { unique: true });
summitCheerSchema.index({ to: 1, week: 1, createdAt: -1 });

module.exports = mongoose.model('SummitCheer', summitCheerSchema);
