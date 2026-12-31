const test = require('node:test');
const assert = require('node:assert/strict');
const TrainingPlan = require('../models/TrainingPlan');
const { buildImportedPlan } = require('../services/planImport');
const { editSession, editRange, rebuildWeeks } = require('../services/planEdit');

const S = (date, type, distanceKm, title, extra = {}) => ({ date, type, distanceKm, title, description: '', ...extra });

/** Documento de Mongoose de verdad (sin base de datos), como en la ruta. */
function makePlan(extra = {}) {
  const gen = buildImportedPlan([
    S('2027-01-04', 'easy', 8, 'Rodaje'),
    S('2027-01-07', 'intervals', 5.4, '6x800', { kmEstimated: true, description: '6x800 rec 2\'' }),
    S('2027-01-10', 'long', 16, 'Fondo'),
    S('2027-01-12', 'easy', 6, 'Rodaje corto'),
    S('2027-01-31', 'race', 21.1, 'Media de Lima'),
  ], { raceDate: '2027-01-31', goalKm: 21.1 });
  return new TrainingPlan({ ...gen, user: '64b000000000000000000001', ...extra });
}
const at = (plan, date) => plan.sessions.find((s) => s.date === date);
const edit = (plan, date, body) => editSession(plan, at(plan, date)._id, body);

test('editar: qué se corre, km y detalle, con los km de la semana al día', () => {
  const plan = makePlan();
  const id = String(at(plan, '2027-01-04')._id);
  edit(plan, '2027-01-04', { type: 'tempo', title: 'Tempo 3 km', distanceKm: '10,5', description: '3 km fuertes' });
  const s = at(plan, '2027-01-04');
  assert.equal(String(s._id), id); // misma sesión: conserva comentarios y bitácora
  assert.deepEqual([s.type, s.title, s.distanceKm, s.description], ['tempo', 'Tempo 3 km', 10.5, '3 km fuertes']);
  assert.ok(!s.custom); // no es un ajuste del coach
  assert.equal(plan.weeks[0].targetKm, 31.9);
  assert.equal(plan.validateSync(), undefined);
});

test('editar: solo toca lo que viene y no pierde lo ya hecho', () => {
  const plan = makePlan();
  Object.assign(at(plan, '2027-01-04'), { done: true, doneKm: 7.2, gymRoutine: 'Pierna' });
  edit(plan, '2027-01-04', { title: 'Rodaje con amigos', done: false, gymRoutine: 'Otra' });
  const s = at(plan, '2027-01-04');
  assert.deepEqual([s.title, s.type, s.distanceKm, s.done, s.doneKm, s.gymRoutine], ['Rodaje con amigos', 'easy', 8, true, 7.2, 'Pierna']);
});

test('editar: km aproximados', () => {
  const plan = makePlan();
  // Cambia las series sin decir km: se vuelven a aproximar.
  edit(plan, '2027-01-07', { title: '10x800', description: '10x800 rec 2\'' });
  assert.deepEqual([at(plan, '2027-01-07').distanceKm, at(plan, '2027-01-07').kmEstimated], [8, true]);
  // Pone los km: ya son exactos.
  edit(plan, '2027-01-07', { distanceKm: 11 });
  assert.deepEqual([at(plan, '2027-01-07').distanceKm, at(plan, '2027-01-07').kmEstimated], [11, false]);
  // Los borra: "sin km exactos", con o sin de dónde sacarlos.
  edit(plan, '2027-01-04', { distanceKm: '', description: '40 min' });
  assert.deepEqual([at(plan, '2027-01-04').distanceKm, at(plan, '2027-01-04').kmEstimated], [6.2, true]);
  edit(plan, '2027-01-12', { distanceKm: '', type: 'technique', title: 'Escaleras' });
  assert.deepEqual([at(plan, '2027-01-12').distanceKm, at(plan, '2027-01-12').kmEstimated], [0, true]);
});

test('editar: cambiar de día, a otra semana y con intercambio', () => {
  const plan = makePlan();
  edit(plan, '2027-01-10', { date: '2027-01-20' }); // semana 3, que no existía
  assert.equal(at(plan, '2027-01-20').week, 3);
  assert.deepEqual(plan.weeks.map((w) => [w.index, w.weekStart, w.targetKm]), [
    [1, '2027-01-04', 13.4], [2, '2027-01-11', 6], [3, '2027-01-18', 16], [4, '2027-01-25', 21.1],
  ]);
  assert.deepEqual(plan.sessions.map((s) => s.date), [...plan.sessions.map((s) => s.date)].sort());

  assert.throws(() => edit(plan, '2027-01-12', { date: '2027-01-07' }), (e) => e.code === 'DATE_TAKEN' && e.status === 409 && /6x800/.test(e.message));
  assert.equal(at(plan, '2027-01-12').title, 'Rodaje corto'); // el aviso no cambió nada
  edit(plan, '2027-01-12', { date: '2027-01-07', swap: true });
  assert.equal(at(plan, '2027-01-07').title, 'Rodaje corto');
  assert.equal(at(plan, '2027-01-12').title, '6x800');
  assert.equal(at(plan, '2027-01-12').week, 2);
});

test('editar: límites de fecha y sesiones ya hechas', () => {
  const plan = makePlan();
  Object.assign(at(plan, '2027-01-04'), { done: true });
  assert.throws(() => edit(plan, '2027-01-04', { date: '2027-01-05' }), /desmárcala/);
  assert.throws(() => edit(plan, '2027-01-07', { date: '2027-01-04', swap: true }), /ya hiciste/);
  assert.throws(() => edit(plan, '2027-01-07', { date: '2027-01-03' }), /antes de que empiece/);
  assert.throws(() => edit(plan, '2027-01-07', { date: '2027-02-01' }), /después de tu carrera/);
  assert.throws(() => edit(plan, '2027-01-07', { date: '2027-01-31', swap: true }), /es tu carrera/);
  assert.throws(() => edit(plan, '2027-01-07', { date: '2027-02-31' }), /Fecha inválida/);
  assert.deepEqual(editRange(plan), { from: '2027-01-04', to: '2027-01-31' });
});

test('editar: mover la carrera mueve la meta, sin dejar sesiones después', () => {
  const plan = makePlan();
  edit(plan, '2027-01-31', { date: '2027-02-07' });
  assert.equal(plan.raceDate, '2027-02-07');
  assert.throws(() => edit(plan, '2027-02-07', { date: '2027-01-11' }), /antes de adelantar/);
  assert.throws(() => edit(plan, '2027-02-07', { distanceKm: '' }), /necesita sus km/);
});

test('editar: datos inválidos, sesión ajena y plan de coach', () => {
  const plan = makePlan();
  assert.throws(() => edit(plan, '2027-01-04', { distanceKm: 0 }), /Pon los km/);
  assert.throws(() => edit(plan, '2027-01-04', { distanceKm: 900 }), /Kilómetros/);
  assert.throws(() => edit(plan, '2027-01-04', { type: 'yoga' }), /Tipo/);
  assert.throws(() => edit(plan, '2027-01-04', { type: 'race' }), /Tipo/);
  assert.throws(() => edit(plan, '2027-01-04', { title: ' ' }), /título/);
  assert.throws(() => editSession(plan, '64b0000000000000000000ff', { title: 'x' }), (e) => e.status === 404);
  const coached = makePlan({ group: '64b000000000000000000002' });
  assert.throws(() => edit(coached, '2027-01-04', { title: 'x' }), (e) => e.status === 403 && e.code === 'COACH_PLAN');
  assert.equal(editRange(coached), null);
});

test('rebuildWeeks: conserva la fase y las semanas vacías del plan generado', () => {
  const p = rebuildWeeks({
    weeks: [{ index: 1, phase: 'base', weekStart: '2027-01-04', targetKm: 9 }, { index: 2, phase: 'build', weekStart: '2027-01-11', targetKm: 5 }],
    sessions: [S('2027-01-05', 'easy', 4, 'A')],
  });
  assert.deepEqual(p.weeks, [{ index: 1, phase: 'base', weekStart: '2027-01-04', targetKm: 4 }, { index: 2, phase: 'build', weekStart: '2027-01-11', targetKm: 0 }]);
});
