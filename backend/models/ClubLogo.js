const mongoose = require('mongoose');

// Logo de un club («modo club»). Aparte del club para que las listas no
// carguen imágenes. ≤ 1 MB (la app lo recorta en cuadrado a 512 px antes de subirlo).
// `Club.logoVersion` sube con cada logo nuevo (0 = sin logo) y va en la URL
// pública para que la caché no muestre el anterior.
const clubLogoSchema = new mongoose.Schema({
  club: { type: mongoose.Schema.Types.ObjectId, ref: 'Club', required: true, unique: true },
  contentType: { type: String, enum: ['image/jpeg', 'image/png', 'image/webp'], required: true },
  data: { type: Buffer, required: true },
}, { timestamps: true });

module.exports = mongoose.model('ClubLogo', clubLogoSchema);
