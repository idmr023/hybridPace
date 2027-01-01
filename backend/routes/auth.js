const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');
const User = require('../models/User');
const Club = require('../models/Club');
const { clubBrand } = require('../utils/clubBranding');
const { normalizeLook, lookOf } = require('../utils/climberLook');
const { cleanTheme } = require('../utils/appTheme');
const auth = require('../middleware/auth');
const { deleteAccount, blockingEvents } = require('../services/accountDeletion');
const { sendEmail, isEmailEnabled } = require('../services/mailer');
const passwordReset = require('../services/passwordReset');
const {
  normalizeEmail, normalizePhone, normalizeFeatures, birthYearFromAge, cleanPlace, usernameBase,
  MIN_AGE, MAX_AGE
} = require('../utils/signup');

const router = express.Router();

const validateUsername = (username) =>
  typeof username === 'string' && /^[a-zA-Z0-9_.]{3,20}$/.test(username.trim());

const validatePassword = (password) =>
  typeof password === 'string' && password.length >= 6 && password.length <= 128;

// Token de sesión que se entrega al cambiar la contraseña. iat va en segundos
// enteros: se redondea hacia arriba para que quede después de
// passwordChangedAt (si no, middleware/auth.js lo rechazaría como viejo y la
// app cerraría la sesión justo al cambiarla).
function sessionTokenAfterChange(userId, changedAt) {
  return jwt.sign(
    { userId, purpose: 'session', iat: Math.ceil(changedAt.getTime() / 1000) },
    process.env.JWT_SECRET,
    { expiresIn: '30d' }
  );
}

// Marca del cambio de contraseña: siempre después del token que entregó el
// cambio anterior (su iat va redondeado hacia arriba), para que ese token
// también caduque aunque se vuelva a cambiar en el mismo segundo.
function nextPasswordChangedAt(prev, now = Date.now()) {
  const floor = prev ? Math.ceil(new Date(prev).getTime() / 1000) * 1000 + 1 : 0;
  return new Date(Math.max(now, floor));
}

const ACCOUNT_TYPES = ['athlete', 'coach'];
// Los que se pueden elegir al crear la cuenta; el resto se gana por nivel.
const STARTER_AVATARS = ['runner', 'fire', 'star', 'crown'];
const VALID_GOALS = ['lose_weight', 'gain_muscle', 'maintain', 'endurance', 'general'];

/** Club principal de la cuenta («modo club»), solo mientras siga siendo
 *  miembro; null = corre por su cuenta. */
async function primaryClubOf(user) {
  if (!user.primaryClub) return null;
  return clubBrand(await Club.findOne({ _id: user.primaryClub, members: user._id }).select('name accent logoVersion verification.status').lean());
}

/** Datos del usuario que recibe la app (login, registro, perfil). `club` =
 *  resultado de [primaryClubOf]. */
function userView(user, club = null) {
  return {
    club,
    id: user._id,
    username: user.username,
    displayName: user.displayName,
    role: user.role,
    accountType: user.accountType || 'athlete',
    avatar: user.avatar,
    look: lookOf(user),
    theme: user.theme || null,
    xp: user.xp,
    level: user.level,
    title: user.title,
    weight: user.weight,
    height: user.height,
    goal: user.goal,
    email: user.email || '',
    phone: user.phone || '',
    birthYear: user.birthYear || null,
    country: user.country || '',
    department: user.department || '',
    province: user.province || '',
    // null = todos los usos activos (cuentas anteriores a esta función).
    features: Array.isArray(user.features) && user.features.length ? [...user.features] : null,
    hasStrava: !!(user.strava && user.strava.accessToken)
  };
}

router.post('/register', async (req, res) => {
  try {
    const { password, displayName, accountType, avatar } = req.body;
    let { username } = req.body;

    // Alta por pasos: entra con correo y el usuario interno sale del correo.
    let email;
    if (req.body.email !== undefined) {
      email = normalizeEmail(req.body.email);
      if (!email) return res.status(400).json({ error: 'Escribe un correo válido' });
    }
    const derivedUsername = username === undefined && !!email;
    if (derivedUsername) username = usernameBase(email);

    const extra = {};
    if (req.body.phone !== undefined && req.body.phone !== '') {
      extra.phone = normalizePhone(req.body.phone);
      if (!extra.phone) return res.status(400).json({ error: 'El celular debe tener 9 dígitos y empezar en 9' });
    }
    if (req.body.age !== undefined) {
      extra.birthYear = birthYearFromAge(req.body.age);
      if (!extra.birthYear) return res.status(400).json({ error: `La edad debe estar entre ${MIN_AGE} y ${MAX_AGE} años` });
    }
    for (const field of ['country', 'department', 'province']) {
      if (req.body[field] === undefined) continue;
      extra[field] = cleanPlace(req.body[field]);
      if (!extra[field]) return res.status(400).json({ error: 'Lugar inválido' });
    }
    if (req.body.weight !== undefined) {
      if (typeof req.body.weight !== 'number' || req.body.weight < 20 || req.body.weight > 500) {
        return res.status(400).json({ error: 'El peso debe estar entre 20 y 500 kg' });
      }
      extra.weight = req.body.weight;
    }
    if (req.body.height !== undefined) {
      if (typeof req.body.height !== 'number' || req.body.height < 50 || req.body.height > 300) {
        return res.status(400).json({ error: 'La altura debe estar entre 50 y 300 cm' });
      }
      extra.height = req.body.height;
    }
    if (req.body.goal !== undefined) {
      if (!VALID_GOALS.includes(req.body.goal)) return res.status(400).json({ error: 'Meta inválida' });
      extra.goal = req.body.goal;
    }
    if (req.body.features !== undefined) {
      extra.features = normalizeFeatures(req.body.features);
      if (!extra.features) return res.status(400).json({ error: 'Elige al menos un uso de la app' });
    }
    if (req.body.look !== undefined) {
      extra.look = normalizeLook(req.body.look);
      if (!extra.look) return res.status(400).json({ error: 'Aspecto del avatar inválido' });
    }

    if (!validateUsername(username)) {
      return res.status(400).json({ error: 'El usuario debe tener entre 3 y 20 caracteres (letras, números, _ y .)' });
    }
    if (!validatePassword(password)) {
      return res.status(400).json({ error: 'La contraseña debe tener entre 6 y 128 caracteres' });
    }
    if (displayName !== undefined && (typeof displayName !== 'string' || displayName.trim().length < 2 || displayName.trim().length > 30)) {
      return res.status(400).json({ error: 'El nombre debe tener entre 2 y 30 caracteres' });
    }
    if (accountType !== undefined && !ACCOUNT_TYPES.includes(accountType)) {
      return res.status(400).json({ error: 'Tipo de cuenta inválido' });
    }
    if (avatar !== undefined && !STARTER_AVATARS.includes(avatar)) {
      return res.status(400).json({ error: 'Avatar inválido' });
    }

    if (email && await User.exists({ email })) {
      return res.status(400).json({ error: 'Ese correo ya tiene una cuenta. Inicia sesión.' });
    }

    username = username.trim();
    if (derivedUsername) {
      // El usuario interno no lo elige la persona: si está tomado, se le suma un número.
      const base = username.slice(0, 16);
      for (let i = 0; i < 6 && await User.exists({ username }); i++) {
        username = `${base}${Math.floor(1000 + Math.random() * 9000)}`;
      }
    }
    const existingUser = await User.findOne({ username });
    if (existingUser) {
      return res.status(400).json({ error: 'El usuario ya existe' });
    }

    const hashedPassword = await bcrypt.hash(password, 10);
    const user = new User({
      username,
      password: hashedPassword,
      displayName: displayName ? displayName.trim() : username,
      ...(email ? { email } : {}),
      ...extra,
      accountType: accountType || 'athlete',
      avatar: avatar || 'runner',
      coachSince: accountType === 'coach' ? new Date() : null
    });
    await user.save();

    const token = jwt.sign(
      { userId: user._id, purpose: 'session' },
      process.env.JWT_SECRET,
      { expiresIn: '30d' }
    );

    res.status(201).json({
      token,
      user: userView(user)
    });
  } catch (error) {
    res.status(500).json({ error: 'Error al registrar usuario' });
  }
});

router.post('/login', async (req, res) => {
  try {
    const { username, password } = req.body;

    if (typeof username !== 'string' || typeof password !== 'string' || !username.trim() || !password) {
      return res.status(400).json({ error: 'Usuario o contraseña incorrectos' });
    }

    // Se entra con el usuario o con el correo (un usuario nunca lleva @).
    const id = username.trim();
    const user = await User.findOne(id.includes('@') ? { email: id.toLowerCase() } : { username: id });
    if (!user) {
      return res.status(400).json({ error: 'Usuario o contraseña incorrectos' });
    }

    const validPassword = await bcrypt.compare(password, user.password);
    if (!validPassword) {
      return res.status(400).json({ error: 'Usuario o contraseña incorrectos' });
    }

    const token = jwt.sign(
      { userId: user._id, purpose: 'session' },
      process.env.JWT_SECRET,
      { expiresIn: '30d' }
    );

    res.json({
      token,
      user: userView(user, await primaryClubOf(user))
    });
  } catch (error) {
    res.status(500).json({ error: 'Error al iniciar sesión' });
  }
});

router.get('/profile', auth, async (req, res) => {
  try {
    res.json({
      user: userView(req.user, await primaryClubOf(req.user))
    });
  } catch (error) {
    res.status(500).json({ error: 'Error al obtener perfil' });
  }
});

// POST /api/auth/coach → entra por "Soy coach" con una cuenta de atleta:
// la marca como coach (idempotente). Ver docs/PUBLIC_WEB.md.
router.post('/coach', auth, async (req, res) => {
  try {
    if (req.user.accountType !== 'coach') {
      req.user.accountType = 'coach';
      req.user.coachSince = new Date();
      await req.user.save();
    }
    res.json({ user: userView(req.user, await primaryClubOf(req.user)) });
  } catch (error) {
    res.status(500).json({ error: 'No se pudo activar la cuenta de coach' });
  }
});

router.put('/profile', auth, async (req, res) => {
  try {
    const { displayName, avatar, weight, height, goal } = req.body;

    if (displayName !== undefined) {
      if (displayName.trim().length < 2 || displayName.trim().length > 30) {
        return res.status(400).json({ error: 'El nombre debe tener entre 2 y 30 caracteres' });
      }
      req.user.displayName = displayName.trim();
    }

    const validAvatars = ['runner', 'crown', 'fire', 'star', 'walker', 'marathon', 'ultra', 'legend', 'titan'];
    if (avatar !== undefined) {
      if (!validAvatars.includes(avatar)) {
        return res.status(400).json({ error: 'Avatar inválido' });
      }
      req.user.avatar = avatar;
    }

    if (weight !== undefined) {
      if (typeof weight !== 'number' || weight < 20 || weight > 500) {
        return res.status(400).json({ error: 'El peso debe estar entre 20 y 500 kg' });
      }
      req.user.weight = weight;
    }

    if (height !== undefined) {
      if (typeof height !== 'number' || height < 50 || height > 300) {
        return res.status(400).json({ error: 'La altura debe estar entre 50 y 300 cm' });
      }
      req.user.height = height;
    }

    if (req.body.look !== undefined) {
      const look = normalizeLook(req.body.look);
      if (!look) {
        return res.status(400).json({ error: 'Aspecto del avatar inválido' });
      }
      req.user.look = look;
    }

    if (req.body.theme !== undefined) {
      const theme = cleanTheme(req.body.theme);
      if (!theme) return res.status(400).json({ error: 'Ese tema no existe' });
      req.user.theme = theme;
    }

    if (req.body.features !== undefined) {
      const features = normalizeFeatures(req.body.features);
      if (!features) {
        return res.status(400).json({ error: 'Elige al menos un uso de la app' });
      }
      req.user.features = features;
    }

    // Correo: para entrar y para recuperar la contraseña.
    if (req.body.email !== undefined) {
      const email = normalizeEmail(req.body.email);
      if (!email) return res.status(400).json({ error: 'Escribe un correo válido' });
      if (email !== req.user.email && await User.exists({ email, _id: { $ne: req.user._id } })) {
        return res.status(409).json({ error: 'Ese correo ya está en otra cuenta' });
      }
      req.user.email = email;
    }

    if (goal !== undefined) {
      if (!VALID_GOALS.includes(goal)) {
        return res.status(400).json({ error: 'Meta inválida' });
      }
      req.user.goal = goal;
    }

    // «¿Cómo corres?»: null = por mi cuenta; un club mío = modo club.
    if (req.body.primaryClub !== undefined) {
      const id = req.body.primaryClub;
      if (id === null) {
        req.user.primaryClub = null;
      } else if (mongoose.isValidObjectId(id) && await Club.exists({ _id: id, members: req.user._id })) {
        req.user.primaryClub = id;
      } else {
        return res.status(400).json({ error: 'Primero únete a ese club' });
      }
    }

    await req.user.save();

    res.json({
      user: userView(req.user, await primaryClubOf(req.user))
    });
  } catch (error) {
    res.status(500).json({ error: 'Error al actualizar perfil' });
  }
});

router.put('/password', auth, async (req, res) => {
  try {
    const { currentPassword, newPassword } = req.body;

    if (typeof currentPassword !== 'string' || !currentPassword) {
      return res.status(400).json({ error: 'La contraseña actual es requerida' });
    }
    if (!validatePassword(newPassword)) {
      return res.status(400).json({ error: 'La contraseña debe tener entre 6 y 128 caracteres' });
    }

    const valid = await bcrypt.compare(currentPassword, req.user.password);
    if (!valid) {
      return res.status(400).json({ error: 'La contraseña actual es incorrecta' });
    }

    req.user.password = await bcrypt.hash(newPassword, 10);
    req.user.passwordChangedAt = nextPasswordChangedAt(req.user.passwordChangedAt);
    await req.user.save();

    const token = sessionTokenAfterChange(req.user._id, req.user.passwordChangedAt);

    res.json({ success: true, token });
  } catch (error) {
    res.status(500).json({ error: 'Error al cambiar la contraseña' });
  }
});

// POST /api/auth/delete-account { password } → borra la cuenta y sus datos, sin
// vuelta atrás. 409 si dejaría sin organizador un evento próximo con inscritos.
router.post('/delete-account', auth, async (req, res) => {
  try {
    const { password } = req.body;
    if (typeof password !== 'string' || !password) {
      return res.status(400).json({ error: 'Escribe tu contraseña para confirmar' });
    }
    if (!(await bcrypt.compare(password, req.user.password))) {
      return res.status(400).json({ error: 'La contraseña es incorrecta' });
    }
    const events = await blockingEvents(req.user._id);
    if (events.length) {
      return res.status(409).json({
        error: `Tienes eventos próximos con inscritos (${events.join(', ')}). Cancélalos o suma a alguien más al club antes de eliminar tu cuenta.`,
      });
    }
    await deleteAccount(req.user);
    res.json({ success: true });
  } catch (error) {
    console.error('Eliminar cuenta:', error.message);
    res.status(500).json({ error: 'No se pudo terminar de eliminar la cuenta. Inténtalo de nuevo.' });
  }
});

router.put('/security-question', auth, async (req, res) => {
  try {
    const { question, answer } = req.body;
    if (!question || !answer) {
      return res.status(400).json({ error: 'Pregunta y respuesta requeridas' });
    }
    req.user.securityQuestion = question;
    req.user.securityAnswer = await bcrypt.hash(answer.toLowerCase().trim(), 10);
    await req.user.save();
    res.json({ success: true });
  } catch (error) {
    res.status(500).json({ error: 'Error al guardar pregunta de seguridad' });
  }
});

router.get('/security-question/:username', async (req, res) => {
  try {
    const user = await User.findOne({ username: req.params.username });
    if (!user || !user.securityQuestion) {
      return res.status(404).json({ error: 'Usuario no encontrado o sin pregunta de seguridad' });
    }
    res.json({ question: user.securityQuestion });
  } catch (error) {
    res.status(500).json({ error: 'Error al obtener pregunta de seguridad' });
  }
});

router.post('/verify-security', async (req, res) => {
  try {
    const { username, answer } = req.body;
    const user = await User.findOne({ username });
    if (!user || !user.securityAnswer) {
      return res.status(404).json({ error: 'Usuario no encontrado o sin pregunta de seguridad' });
    }

    const valid = await bcrypt.compare(answer.toLowerCase().trim(), user.securityAnswer);
    if (!valid) {
      return res.status(403).json({ error: 'Respuesta incorrecta' });
    }

    const resetToken = jwt.sign(
      { userId: user._id, purpose: 'reset' },
      process.env.JWT_SECRET,
      { expiresIn: '15m' }
    );

    res.json({ resetToken });
  } catch (error) {
    res.status(500).json({ error: 'Error al verificar respuesta' });
  }
});

router.post('/reset-password', async (req, res) => {
  try {
    const { resetToken, newPassword } = req.body;

    if (!resetToken || !newPassword) {
      return res.status(400).json({ error: 'Token y nueva contraseña requeridos' });
    }

    const decoded = jwt.verify(resetToken, process.env.JWT_SECRET);
    if (decoded.purpose !== 'reset') {
      return res.status(403).json({ error: 'Token inválido' });
    }

    if (newPassword.length < 6) {
      return res.status(400).json({ error: 'La contraseña debe tener al menos 6 caracteres' });
    }

    const user = await User.findById(decoded.userId);
    if (!user) {
      return res.status(404).json({ error: 'Usuario no encontrado' });
    }

    user.password = await bcrypt.hash(newPassword, 10);
    user.passwordChangedAt = nextPasswordChangedAt(user.passwordChangedAt);
    await user.save();

    res.json({ success: true });
  } catch (error) {
    res.status(500).json({ error: 'Error al restablecer contraseña' });
  }
});

// Recuperar la contraseña con un código por correo (services/passwordReset.js).
const findByIdentifier = (id) => User.findOne(id.includes('@') ? { email: id.toLowerCase() } : { username: id });
const FORGOT_SENT = 'Si la cuenta existe y tiene correo, te enviamos un código. Revisa también la carpeta de spam.';

// POST /api/auth/forgot-password { identifier: usuario o correo } → envía un
// código de 6 dígitos al correo de la cuenta. Responde lo mismo exista o no la
// cuenta (no revela quién está registrado). 503 si el correo no está configurado.
router.post('/forgot-password', async (req, res) => {
  try {
    const id = typeof req.body?.identifier === 'string' ? req.body.identifier.trim() : '';
    if (!id) return res.status(400).json({ error: 'Escribe tu usuario o tu correo' });
    if (!isEmailEnabled()) {
      return res.status(503).json({ error: 'La recuperación por correo no está disponible por ahora. Escríbenos para ayudarte.' });
    }
    const user = await findByIdentifier(id);
    if (user?.email && !passwordReset.inCooldown(user.passwordReset)) {
      const code = passwordReset.generateCode();
      user.passwordReset = passwordReset.newReset(user._id, code);
      await user.save();
      const mail = passwordReset.resetEmail({ name: user.displayName || user.username, code });
      const result = await sendEmail({ to: user.email, ...mail });
      if (!result.sent) console.warn('forgot-password: correo no enviado', result.reason);
    }
    res.json({ success: true, message: FORGOT_SENT });
  } catch (error) {
    res.status(500).json({ error: 'No se pudo enviar el código' });
  }
});

// POST /api/auth/reset-password-code { identifier, code, newPassword } → cambia
// la contraseña con el código del correo. Cierra las sesiones abiertas.
router.post('/reset-password-code', async (req, res) => {
  try {
    const { identifier, code, newPassword } = req.body || {};
    if (typeof identifier !== 'string' || !identifier.trim()) return res.status(400).json({ error: 'Escribe tu usuario o tu correo' });
    if (!validatePassword(newPassword)) return res.status(400).json({ error: 'La contraseña debe tener entre 6 y 128 caracteres' });
    const user = await findByIdentifier(identifier.trim());
    const verdict = user ? passwordReset.checkCode(user._id, user.passwordReset, code) : 'expired';
    if (verdict === 'expired') return res.status(400).json({ error: 'El código venció o no es válido. Pide uno nuevo.' });
    if (verdict === 'locked') return res.status(429).json({ error: 'Demasiados intentos. Pide un código nuevo.' });
    if (verdict === 'wrong') {
      user.passwordReset.attempts = (user.passwordReset.attempts || 0) + 1;
      await user.save();
      const left = passwordReset.MAX_ATTEMPTS - user.passwordReset.attempts;
      return res.status(400).json({ error: left > 0 ? `Código incorrecto (te quedan ${left} intentos)` : 'Demasiados intentos. Pide un código nuevo.' });
    }
    user.password = await bcrypt.hash(newPassword, 10);
    user.passwordChangedAt = nextPasswordChangedAt(user.passwordChangedAt);
    user.passwordReset = { codeHash: null, expiresAt: null, attempts: 0, sentAt: null };
    await user.save();
    res.json({ success: true });
  } catch (error) {
    res.status(500).json({ error: 'No se pudo cambiar la contraseña' });
  }
});

module.exports = router;
module.exports.nextPasswordChangedAt = nextPasswordChangedAt;
module.exports.userView = userView;
