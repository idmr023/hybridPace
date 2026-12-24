// Solo administradores de la plataforma (User.role === 'admin'). Va después
// de `auth`. El rol no se puede poner desde la app ni desde ninguna ruta:
// se asigna con `node scripts/make-admin.js <correo o usuario>`.
module.exports = (req, res, next) => {
  if (req.user?.role !== 'admin') return res.status(403).json({ error: 'Solo para administradores' });
  next();
};
