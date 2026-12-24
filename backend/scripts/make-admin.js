// Da o quita el rol de administrador de la plataforma (revisa verificaciones
// de clubes). El rol no se puede cambiar desde la app.
//
//   node scripts/make-admin.js <correo o usuario>           → lo hace admin
//   node scripts/make-admin.js <correo o usuario> --remove  → vuelve a 'user'
require('dotenv').config();
const mongoose = require('mongoose');
const User = require('../models/User');

(async () => {
  const [id, flag] = process.argv.slice(2);
  if (!id) {
    console.error('Uso: node scripts/make-admin.js <correo o usuario> [--remove]');
    process.exit(1);
  }
  await mongoose.connect(process.env.MONGODB_URI);
  const user = await User.findOne(id.includes('@') ? { email: id.toLowerCase() } : { username: id });
  if (!user) {
    console.error(`No existe una cuenta con "${id}"`);
    process.exit(1);
  }
  user.role = flag === '--remove' ? 'user' : 'admin';
  await user.save();
  console.log(`${user.username} ahora tiene el rol "${user.role}"`);
  await mongoose.disconnect();
})().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
