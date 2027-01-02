// La respuesta de la IA casi nunca es JSON perfecto. Ver utils/looseJson.js.
const test = require('node:test');
const assert = require('node:assert/strict');
const { readJson, looksLikeJson } = require('../utils/looseJson');
const { parseBundle } = require('../services/bundleImport');

const GOOD = `{
  "plan": { "raceName": "Maratón de Lima", "raceDate": "2027-05-16", "goalKm": 42.2,
    "sessions": [
      { "date": "2027-01-03", "type": "long", "km": 10, "title": "Fondo 10 km", "notes": "FC < 165" },
      { "date": "2027-01-04", "type": "intervals", "km": null, "title": "Series", "notes": "NOTA", "gym": "Pierna" },
      { "date": "2027-01-06", "type": "easy", "km": 8, "title": "Rodaje suave", "notes": "Z2" }
    ] },
  "gym": [{ "name": "Pierna", "exercises": [{ "name": "Sentadilla", "sets": 4, "reps": "8-10", "weightKg": 60, "restSec": 120 }] }],
  "runs": []
}`;
const read = (t) => parseBundle(t, { today: '2027-01-02' });
const days = (b) => (b.plan?.sessions || []).map((s) => s.date.slice(5));
const ALL = ['01-03', '01-04', '01-06'];

test('errores típicos de las IA: el plan y el gimnasio entran completos', () => {
  const note = (n) => GOOD.replace('NOTA', n);
  const cases = {
    'comillas de segundos al final': note(`rec 1'30"`),
    'comillas de segundos y coma': note(`rec 1'30", luego suave`),
    'comillas de segundos en paréntesis': note(`10x(1' fuerte / 1'30" suave)`),
    'palabras entre comillas': note('correr "fácil" y "suelto", sin reloj'),
    'comillas tipográficas dentro': note('ritmo “cómodo” siempre'),
    'comillas tipográficas en todo': GOOD.replace(/"/g, (m, i) => (i % 2 ? '”' : '“')),
    'salto de línea dentro del texto': note('línea 1\nlínea 2'),
    'falta una coma': GOOD.replace('"FC < 165" },', '"FC < 165" }'),
    'sobra una coma': GOOD.replace('"Z2" }', '"Z2" },'),
    comentarios: GOOD.replace('"runs"', '// mis rutinas\n  "runs"'),
    'charla antes y después': `¡Claro! Aquí tienes [tu plan]:\n\n\`\`\`json\n${GOOD}\n\`\`\`\n¿Quieres que agregue algo más?`,
    'sin comillas en las claves': GOOD.replace(/"(\w+)":/g, '$1:'),
    'comillas simples': GOOD.replace(/"/g, "'"),
  };
  for (const [name, text] of Object.entries(cases)) {
    const b = read(text);
    assert.deepEqual(days(b), ALL, name);
    assert.match(b.gymCsv, /Sentadilla/, name);
    assert.equal(b.warning, undefined, name);
  }
  assert.equal(read(note(`rec 1'30", luego suave`)).plan.sessions[1].description, `rec 1'30", luego suave`);
});

test('un plan largo con una sola comilla suelta (así se volvió «Rutina importada»)', () => {
  const rows = Array.from({ length: 25 }, (_, i) => `{ "date": "2027-01-${String(i + 3).padStart(2, '0')}", "type": "easy", "km": 8, "title": "Rodaje 10 km", "notes": "${i === 6 ? `rec 1'30" suave` : 'FC < 165'}" }`);
  const b = read(`{\n  "plan": { "raceName": "Maratón de Lima", "raceDate": "2027-05-16", "goalKm": 42.2,\n    "sessions": [\n      ${rows.join(',\n      ')}\n    ] }\n}`);
  assert.deepEqual([b.format, b.plan.sessions.length, b.gymCsv], ['json', 25, '']);
});

test('respuesta cortada: entra lo que llegó completo y avisa; con la segunda parte, todo', () => {
  const cut = GOOD.indexOf('"2027-01-06"') + 30;
  const half = read(GOOD.slice(0, cut));
  assert.deepEqual(days(half), ['01-03', '01-04']);
  assert.match(half.warning, /cortada.*04\/01\/2027/);
  for (const two of [`${GOOD.slice(0, cut)}\n${GOOD.slice(cut)}`, `\`\`\`json\n${GOOD.slice(0, cut)}\n\`\`\`\nSigo:\n\`\`\`json\n${GOOD.slice(cut)}\n\`\`\``]) {
    assert.deepEqual(days(read(two)), ALL);
    assert.equal(read(two).warning, undefined);
  }
});

test('varios bloques, o sin la envoltura: se junta lo que venga', () => {
  const j = JSON.parse(GOOD);
  const blocks = `Plan:\n\`\`\`json\n${JSON.stringify({ plan: j.plan })}\n\`\`\`\nGimnasio:\n\`\`\`json\n${JSON.stringify({ gym: j.gym })}\n\`\`\``;
  for (const t of [blocks, JSON.stringify({ sessions: j.plan.sessions, gym: j.gym })]) {
    assert.deepEqual(days(read(t)), ALL);
    assert.match(read(t).gymCsv, /Sentadilla/);
  }
  assert.deepEqual(days(read(JSON.stringify(j.plan.sessions))), ALL);
  assert.match(read(JSON.stringify(j.gym)).gymCsv, /Sentadilla/);
  assert.match(read(JSON.stringify(j.gym[0])).gymCsv, /Sentadilla/);
});

test('un plan que no se puede leer nunca se vuelve una rutina de gimnasio', () => {
  for (const t of ['{', '{\n  "plan": {\n', '{ "plan": { "sessions": [ { "date"']) {
    const b = read(t);
    assert.deepEqual([b.empty, b.gymCsv, b.plan], [true, '', null], t);
    assert.match(b.error, /incompleta/, t);
  }
});

test('una tabla de ejercicios se sigue leyendo como tabla', () => {
  const table = 'Ejercicio;Reps;Peso;Series\nSentadilla {goblet};10;20;3\nPress [banca];8-10;40;4';
  assert.equal(looksLikeJson(table), false);
  assert.equal(readJson(table).json, null);
  assert.equal(read(table).format, 'gym-csv');
  for (const t of ['# Pierna\nSentadilla - 4x8 - 60 kg', '[A] Remo - 4x8 - 40 kg', 'Rutina: Pierna']) assert.equal(looksLikeJson(t), false, t);
});
