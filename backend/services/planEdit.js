// Editar una sesión del plan propio: qué se corre, cuántos km y qué día.
// Los planes de un grupo no se editan aquí: el atleta le pide el cambio a su
// coach (utils/changeRequests.js). Funciones puras: `plan` es el documento
// TrainingPlan o un objeto con la misma forma. Ver docs/RUN_FEATURES.md.

const { parseDate, mondayOf, fmtDate } = require('./planGenerator');
const { normalizeSessionEdit, applySessionEdit } = require('../utils/changeRequests');
const { distanceFromTexts } = require('../utils/sessionKm');

const WEEK_MS = 7 * 86400000;
const round1 = (n) => Math.round(n * 10) / 10;
const mondayStr = (date) => fmtDate(mondayOf(parseDate(date)));
const plain = (s) => (s?.toObject ? s.toObject() : s);

class PlanEditError extends Error {
  constructor(message, { status = 400, code, ...extra } = {}) {
    super(message);
    this.status = status;
    this.code = code;
    this.extra = extra;
  }
}

/**
 * Ordena las sesiones, les pone su número de semana y recalcula los km de cada
 * semana. Conserva la fase de las semanas que ya existían; las de un plan
 * importado que se quedan sin sesiones desaparecen. Muta y devuelve `plan`.
 */
function rebuildWeeks(plan) {
  const sessions = [...(plan.sessions || [])].map(plain).sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : 0));
  const old = new Map((plan.weeks || []).map(plain).map((w) => [w.weekStart, w]));
  const byWeek = new Map([...old].map(([k, w]) => [k, { phase: w.phase, targetKm: 0, n: 0 }]));
  for (const s of sessions) {
    const k = mondayStr(s.date);
    if (!byWeek.has(k)) byWeek.set(k, { phase: 'custom', targetKm: 0, n: 0 });
    const w = byWeek.get(k);
    w.targetKm = round1(w.targetKm + (s.distanceKm || 0));
    w.n += 1;
  }
  const kept = [...byWeek].filter(([, w]) => w.n || w.phase !== 'custom').sort(([a], [b]) => (a < b ? -1 : 1));
  if (!kept.length) return plan;
  const indexOf = (k) => Math.round((Date.parse(k) - Date.parse(kept[0][0])) / WEEK_MS) + 1;
  for (const s of sessions) s.week = indexOf(mondayStr(s.date));
  plan.weeks = kept.map(([k, w]) => ({ index: indexOf(k), phase: w.phase, weekStart: k, targetKm: w.targetKm }));
  plan.sessions = sessions;
  return plan;
}

/** Días entre los que se puede mover una sesión, o null si el plan es de un coach. */
function editRange(plan) {
  if (!plan || plan.group) return null;
  const first = (plan.weeks || [])[0]?.weekStart || plan.startDate;
  return { from: first < plan.startDate ? first : plan.startDate, to: plan.raceDate };
}

function moveSession(plan, s, date, swap) {
  if (!parseDate(date)) throw new PlanEditError('Fecha inválida');
  if (s.done) throw new PlanEditError('Ya está marcada como hecha: desmárcala para cambiarla de día');
  const range = editRange(plan);
  const isGoal = s.type === 'race' && s.date === plan.raceDate;
  if (date < range.from) throw new PlanEditError('Ese día es de antes de que empiece tu plan');
  const other = plan.sessions.find((x) => x !== s && x.date === date);
  if (isGoal) {
    // Cambió la fecha de la carrera: es el último día del plan.
    if (plan.sessions.some((x) => x !== s && x.date >= date)) throw new PlanEditError('Tienes sesiones ese día o después: muévelas antes de adelantar la carrera');
    plan.raceDate = date;
  } else {
    if (date > range.to) throw new PlanEditError('Ese día es después de tu carrera');
    if (other?.type === 'race') throw new PlanEditError('Ese día es tu carrera');
    if (other?.done) throw new PlanEditError(`Ese día ya hiciste «${other.title || 'otra sesión'}»`);
    if (other && !swap) {
      throw new PlanEditError(`Ese día ya tienes «${other.title || 'otra sesión'}»`, { status: 409, code: 'DATE_TAKEN', title: other.title || '' });
    }
    if (other) other.date = s.date;
  }
  s.date = date;
}

/**
 * Cambia una sesión del plan propio. `body`: { type?, title?, description?,
 * distanceKm?, date?, swap? }; solo se toca lo que viene. `distanceKm` vacío =
 * sin km exactos (se aproximan con el texto, como al importar). Si ese día ya
 * hay otra sesión lanza DATE_TAKEN; con `swap` las intercambia. Muta `plan`.
 */
function editSession(plan, sid, body = {}) {
  if (plan.group) throw new PlanEditError('Este plan lo lleva tu coach: pídele el cambio', { status: 403, code: 'COACH_PLAN' });
  const sessions = [...plan.sessions].map(plain);
  const s = sessions.find((x) => String(x._id) === String(sid));
  if (!s) throw new PlanEditError('Sesión no encontrada', { status: 404 });
  const draft = { sessions, weeks: plan.weeks, startDate: plan.startDate, raceDate: plan.raceDate };

  let edit;
  try {
    const { gymRoutine, ...rest } = body;
    edit = normalizeSessionEdit(rest);
  } catch (e) { throw new PlanEditError(e.message); }
  if (edit.type === 'rest' || (edit.type === 'race' && s.type !== 'race')) throw new PlanEditError('Tipo de sesión inválido');
  if (edit.distanceKm === 0) throw new PlanEditError('Pon los km, o déjalos vacíos si no son exactos');
  const wasApprox = !!s.kmEstimated;
  const cleared = 'distanceKm' in body && edit.distanceKm == null;
  if (cleared && s.type === 'race') throw new PlanEditError('La carrera necesita sus km');
  // Cambió de tipo (de técnica a fondo, p. ej.): la rutina de antes ya no toca.
  if (edit.type && edit.type !== s.type) delete s.runRoutine;
  applySessionEdit(draft, s, edit, { byCoach: false });
  if (edit.distanceKm != null) s.kmEstimated = false; // puso los km: ya son exactos

  // Sin km exactos: se vuelven a aproximar con lo que ahora dice la sesión.
  const retold = ['type', 'title', 'description'].some((k) => edit[k] != null);
  if (cleared || (wasApprox && retold && edit.distanceKm == null)) {
    const { km } = distanceFromTexts(s.type, [s.title], [s.description]);
    if (km > 0 || cleared) s.distanceKm = round1(km);
    s.kmEstimated = true;
  }
  if (body.date && body.date !== s.date) moveSession(draft, s, String(body.date), body.swap === true);

  rebuildWeeks(draft);
  plan.sessions = draft.sessions;
  plan.weeks = draft.weeks;
  plan.raceDate = draft.raceDate;
  if (draft.sessions[0].date < plan.startDate) plan.startDate = draft.sessions[0].date;
  return plan;
}

module.exports = { editSession, editRange, rebuildWeeks, PlanEditError };
