const mongoose = require('mongoose');
const { APP_THEMES } = require('../utils/appTheme');

const userSchema = new mongoose.Schema({
  username: {
    type: String,
    required: true,
    unique: true,
    trim: true,
    minlength: 3
  },
  password: {
    type: String,
    required: true,
    minlength: 6
  },
  displayName: {
    type: String,
    default: ''
  },
  role: {
    type: String,
    enum: ['user', 'admin'],
    default: 'user'
  },
  // Cómo entra a la app (Sprint 10): "Soy atleta" (gratis) o "Soy coach"
  // (directo al Panel del coach; la prueba gratis y el cobro llegan en S11).
  // Es la misma cuenta: un coach también puede correr. Ver docs/PUBLIC_WEB.md.
  accountType: {
    type: String,
    enum: ['athlete', 'coach'],
    default: 'athlete'
  },
  coachSince: {
    type: Date,
    default: null
  },
  // El atleta deja que sus coaches vean su resumen en video (mes/año, sin
  // Strava). Apagado por defecto. Ver docs/REWIND.md («Resumen en video»).
  shareSummaryWithCoach: {
    type: Boolean,
    default: false
  },
  // El atleta deja que sus coaches vean en «Mi panel» su gimnasio, comidas y
  // recuperación (el plan y sus carreras de la app ya los ven). Sin Strava.
  // Apagado por defecto. Ver docs/DASHBOARD.md.
  shareDashboardWithCoach: {
    type: Boolean,
    default: false
  },
  avatar: {
    type: String,
    default: 'runner'
  },
  // Aspecto del avatar de La Expedición (índices de paletas, utils/climberLook.js).
  // Sin valor = el de serie.
  look: {
    type: new mongoose.Schema({
      skin: Number, face: Number, hair: Number, hairColor: Number, color: Number,
    }, { _id: false }),
    default: undefined
  },
  // Tema de la app elegido en Menú → Jugar y compartir → Temas (utils/appTheme.js). Sin valor =
  // el clásico.
  // Semana desde la que le tocan las paradas de La Expedición (apps que las tienen).
  summitStopsFrom: { type: String, default: undefined },
  theme: { type: String, enum: APP_THEMES, default: undefined },
  xp: {
    type: Number,
    default: 0
  },
  gymXp: {
    type: Number,
    default: 0
  },
  gameXp: {
    type: Number,
    default: 0
  },
  level: {
    type: Number,
    default: 0
  },
  // Rango unificado (services/xpService.js): puntos ganados o perdidos fuera
  // de la actividad (ranking semanal, duelos). Puede ser negativo.
  rankAdjust: { type: Number, default: 0 },
  // El nivel más alto alcanzado: las recompensas no se pierden al bajar.
  bestLevel: { type: Number, default: 0 },
  title: {
    type: String,
    default: ''
  },
  passwordChangedAt: {
    type: Date,
    default: null
  },
  // Código para recuperar la contraseña por correo (services/passwordReset.js):
  // solo su huella, cuándo vence, intentos fallidos y cuándo se envió.
  passwordReset: {
    codeHash: { type: String, default: null },
    expiresAt: { type: Date, default: null },
    attempts: { type: Number, default: 0 },
    sentAt: { type: Date, default: null }
  },
  securityQuestion: {
    type: String,
    default: ''
  },
  securityAnswer: {
    type: String,
    default: ''
  },
  weight: {
    type: Number,
    default: 0
  },
  height: {
    type: Number,
    default: 0
  },
  goal: {
    type: String,
    enum: ['lose_weight', 'gain_muscle', 'maintain', 'endurance', 'general'],
    default: 'general'
  },
  // Alta por pasos (ver utils/signup.js). El correo también sirve para
  // entrar. Sin valor por defecto: el índice único es "sparse" y las cuentas
  // antiguas no lo tienen (nunca guardar '' ni null).
  email: {
    type: String,
    trim: true,
    lowercase: true,
    index: { unique: true, sparse: true }
  },
  phone: {
    type: String,
    default: ''
  },
  birthYear: {
    type: Number,
    default: null
  },
  country: {
    type: String,
    default: ''
  },
  department: {
    type: String,
    default: ''
  },
  province: {
    type: String,
    default: ''
  },
  // Usos de la app activos en esta cuenta (correr, gimnasio…). Sin valor =
  // todos (cuentas anteriores a esta función).
  features: {
    type: [String],
    default: undefined
  },
  // «¿Cómo corres?»: null = por mi cuenta; un club = «modo club» (la app
  // toma su color y pone lo del club primero). Solo vale mientras sea miembro.
  primaryClub: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'Club',
    default: null
  },
  // Contactos de emergencia (SOS por WhatsApp). Máx. 3.
  emergencyContacts: {
    type: [{
      name: { type: String, trim: true, maxlength: 40 },
      phone: { type: String, trim: true, maxlength: 20 }, // con código de país: 51999888777
      _id: false,
    }],
    default: [],
  },
  strava: {
    accessToken: { type: String, default: '' },
    refreshToken: { type: String, default: '' },
    expiresAt: { type: Number, default: 0 },
    athleteId: { type: Number, default: null }
  }
}, {
  timestamps: true
});

module.exports = mongoose.model('User', userSchema);
