// Cuenta de coach de prueba para ver el Panel del coach: crea (o reutiliza)
// el usuario `coach_prueba`, un club suyo sin verificar y un grupo de
// entrenamiento con un plan de 4 semanas y dos rutinas (gimnasio y series).
//
//   node scripts/create-test-coach.js           → crea lo que falte
//   node scripts/create-test-coach.js --reset   → además le pone una contraseña nueva
//
// La contraseña nunca sale por consola: se guarda en backend/.env.test-coach.local
// (ignorado por git).
require('dotenv').config();
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const bcrypt = require('bcryptjs');
const mongoose = require('mongoose');
const User = require('../models/User');
const Club = require('../models/Club');
const TrainingGroup = require('../models/TrainingGroup');
const { parseBundle } = require('../services/bundleImport');
const { routinesFromBundle } = require('../services/groupRoutines');

const USERNAME = 'coach_prueba';
const EMAIL = 'coach.prueba@hybridpace.test';
const CLUB_NAME = 'Club de prueba (coach)';
const GROUP_NAME = 'Grupo de prueba 10K';
const OUT = path.join(__dirname, '..', '.env.test-coach.local');

const day = (d) => d.toISOString().slice(0, 10);

/** Plan de ejemplo: 4 semanas desde el próximo lunes, mar/jue/sáb. */
function samplePlan() {
  const now = new Date();
  const monday = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + ((8 - now.getUTCDay()) % 7 || 7)));
  const sessions = [];
  for (let w = 0; w < 4; w++) {
    const at = (offset) => day(new Date(monday.getTime() + (w * 7 + offset) * 86400000));
    sessions.push({ date: at(1), type: 'easy', distanceKm: 6 + w, title: 'Rodaje suave', description: 'Z2, conversando', gymRoutine: 'Fuerza corredor' });
    sessions.push({ date: at(3), type: 'intervals', distanceKm: 8, title: '6x800', description: 'Rutina: 6x800 · a 4:45, rec 2\'' });
    sessions.push({ date: at(5), type: 'long', distanceKm: 10 + 2 * w, title: 'Fondo', description: 'Suave y constante' });
  }
  return {
    raceName: 'Carrera 10K de prueba',
    goalKm: 10,
    goalLabel: '10K',
    raceDate: day(new Date(monday.getTime() + 34 * 86400000)),
    startDate: sessions[0].date,
    sessions,
    updatedAt: new Date(),
  };
}

const SAMPLE_ROUTINES = JSON.stringify({
  gym: [{ name: 'Fuerza corredor', exercises: [
    { name: 'Sentadilla', sets: 3, reps: '10', weightKg: null, restSec: 90 },
    { name: 'Puente de glúteo', sets: 3, reps: '12', weightKg: null, restSec: 60 },
    { name: 'Plancha', sets: 3, seconds: 40, weightKg: null, restSec: 45 },
  ] }],
  runs: [{ name: '6x800', type: 'intervals', steps: [
    { kind: 'warmup', min: 15, target: 'suave' },
    { kind: 'interval', repeat: 6, km: 0.8, target: '4:45', restMin: 2 },
    { kind: 'cooldown', min: 10 },
  ] }],
});

(async () => {
  const reset = process.argv.includes('--reset');
  await mongoose.connect(process.env.MONGODB_URI);

  let user = await User.findOne({ username: USERNAME });
  let password = null;
  if (!user || reset) password = crypto.randomBytes(9).toString('base64url');
  if (!user) {
    user = await User.create({
      username: USERNAME,
      email: EMAIL,
      password: await bcrypt.hash(password, 10),
      displayName: 'Coach de prueba',
      accountType: 'coach',
      coachSince: new Date(),
      avatar: 'star',
    });
    console.log(`Cuenta creada: ${USERNAME}`);
  } else {
    if (reset) user.password = await bcrypt.hash(password, 10);
    if (user.accountType !== 'coach') { user.accountType = 'coach'; user.coachSince = new Date(); }
    await user.save();
    console.log(`La cuenta ${USERNAME} ya existía${reset ? ': contraseña nueva' : ''}`);
  }

  let club = await Club.findOne({ owner: user._id, name: CLUB_NAME });
  if (!club) {
    let code;
    do code = Math.random().toString(36).substring(2, 8).toUpperCase(); while (await Club.exists({ code }));
    club = await Club.create({ name: CLUB_NAME, code, description: 'Club para probar el panel del coach', owner: user._id, members: [user._id] });
    console.log(`Club creado: ${CLUB_NAME} (código ${club.code})`);
  }
  if (!user.primaryClub) { user.primaryClub = club._id; await user.save(); }

  let group = await TrainingGroup.findOne({ club: club._id, name: GROUP_NAME });
  if (!group) {
    group = await TrainingGroup.create({
      club: club._id,
      name: GROUP_NAME,
      description: 'Plan de ejemplo de 4 semanas',
      coaches: [user._id],
      members: [],
      plan: samplePlan(),
      routines: routinesFromBundle(parseBundle(SAMPLE_ROUTINES)),
      createdBy: user._id,
    });
    console.log(`Grupo creado: ${GROUP_NAME}`);
  }

  if (password) {
    fs.writeFileSync(OUT, `# Coach de prueba (no subir a git)\nUSUARIO=${USERNAME}\nCORREO=${EMAIL}\nCONTRASENA=${password}\nCLUB_CODIGO=${club.code}\n`);
    console.log(`Contraseña guardada en ${path.relative(process.cwd(), OUT)}`);
  }
  await mongoose.disconnect();
})().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
