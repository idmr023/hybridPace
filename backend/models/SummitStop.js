const mongoose = require('mongoose');

// Parada de La Expedición que alguien ya pasó: una por persona, semana y parada.
// Ver docs/EXPEDICION.md.
const summitStopSchema = new mongoose.Schema({
  user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  week: { type: String, required: true }, // clave ISO de la semana, p. ej. 2027-W01
  stop: { type: Number, required: true, min: 0, max: 9 }, // 0 = la primera desde abajo
  // game = moviéndose; una tarea de TASKS; before = ya estaba más arriba cuando
  // llegaron las paradas.
  how: { type: String, required: true },
  day: { type: String, required: true }, // YYYY-MM-DD (Lima)
}, { timestamps: true });

summitStopSchema.index({ user: 1, week: 1, stop: 1 }, { unique: true });

module.exports = mongoose.model('SummitStop', summitStopSchema);
