const test = require('node:test');
const assert = require('node:assert/strict');
const S = require('../utils/summit');
const { normalizeLook, lookOf, LOOK_OPTIONS, DEFAULT_LOOK } = require('../utils/climberLook');
const { CATALOG_BY_ID } = require('../services/walletService');

const near = (a, b, msg) => assert.ok(Math.abs(a - b) < 1e-9, `${msg || ''} ${a} ≠ ${b}`);
const huascaran = S.MOUNTAINS.find((m) => m.key === 'huascaran');
const ALL_GEAR = Object.fromEntries(Object.keys(S.GEAR).map((g) => [g, '2000-01-01']));
const week = (points, extra = {}) => points.map((p, i) => ({ key: `2027-01-0${4 + i}`, points: p, done: true, ...extra[i] }));

test('las montañas están bien formadas', () => {
  for (const m of S.MOUNTAINS) {
    assert.ok(m.summitM > m.baseM, m.key);
    const zones = S.zonesOf(m);
    assert.equal(zones[0].kind, 'base', `${m.key} empieza en la base`);
    assert.equal(zones[0].from, 0);
    assert.equal(zones[zones.length - 1].to, 1, `${m.key} acaba en la cumbre`);
    for (let i = 1; i < zones.length; i++) {
      assert.equal(zones[i].from, zones[i - 1].to);
      assert.ok(zones[i].to > zones[i].from);
    }
    for (const g of S.gearFor(m)) assert.ok(S.GEAR[g], `${m.key} pide ${g}`);
  }
});

test('cada pieza del equipo está en la tienda', () => {
  for (const g of Object.keys(S.GEAR)) {
    assert.equal(CATALOG_BY_ID[g]?.type, 'gear', g);
    assert.ok(CATALOG_BY_ID[g].price > 0);
  }
  for (const kind of Object.values(S.ZONE_KINDS)) if (kind.gear) assert.ok(S.GEAR[kind.gear]);
});

test('la montaña cambia cada semana y rota entre todas', () => {
  const monday = new Date('2027-01-04T05:00:00Z');
  const seen = new Set();
  for (let i = 0; i < S.MOUNTAINS.length; i++) {
    seen.add(S.mountainForWeek(new Date(monday.getTime() + i * 7 * 86400000)).key);
  }
  assert.equal(seen.size, S.MOUNTAINS.length);
  assert.equal(
    S.mountainForWeek(monday).key,
    S.mountainForWeek(new Date(monday.getTime() + S.MOUNTAINS.length * 7 * 86400000)).key);
});

test('puntos del día: pasos, gimnasio y km de cualquier deporte, con topes', () => {
  assert.equal(S.dayPoints({ steps: 8000 }), 80);
  assert.equal(S.dayPoints({ steps: 90000 }), 300);
  assert.equal(S.dayPoints({ workouts: 5 }), 100);
  assert.equal(S.dayPoints({ km: { run: 5 } }), 100);
  assert.equal(S.dayPoints({ km: { swim: 1 }, games: 9, tests: 9 }), 80 + 50 + 45);
  assert.equal(S.dayPoints({ km: { ride: 400 } }), 300);
  assert.equal(S.dayPoints({ km: { otro: 10 } }), 0);
  assert.equal(S.dayPoints(), 0);
});

test('con todo el equipo, cinco días llenos hacen cumbre', () => {
  const r = S.climb({ mountain: huascaran, days: week([150, 150, 150, 150, 150]), gearSince: ALL_GEAR });
  assert.equal(r.summited, true);
  assert.equal(r.summitDay, '2027-01-08');
  assert.equal(r.altitudeM, huascaran.summitM);
});

test('un día no sube más que su tope, por mucho que se entrene', () => {
  const r = S.climb({ mountain: huascaran, days: week([5000, 5000]), gearSince: ALL_GEAR });
  near(r.frac, 2 * S.DAY_CAP);
  assert.equal(r.summited, false);
});

test('sin la pieza del tramo se sube a la mitad, y con ella normal', () => {
  // Día 1 llega a 0,20 (base). Día 2: 0,05 de base + el resto en frío a la mitad.
  const sin = S.climb({ mountain: huascaran, days: week([150, 150]), gearSince: {} });
  near(sin.frac, 0.25 + 0.15 * S.NO_GEAR_FACTOR);
  assert.equal(sin.zone, 'frio');
  assert.equal(sin.suffering, true);
  assert.equal(sin.missingGear, 'gear_abrigo');

  const con = S.climb({ mountain: huascaran, days: week([150, 150]), gearSince: { gear_abrigo: '2027-01-01' } });
  near(con.frac, 0.4);
  assert.equal(con.suffering, false);

  // Nunca más rápido que sin equipo necesario.
  const base = S.climb({ mountain: huascaran, days: week([150]), gearSince: {} });
  const baseConTodo = S.climb({ mountain: huascaran, days: week([150]), gearSince: ALL_GEAR });
  near(base.frac, baseConTodo.frac);
});

test('la pieza comprada a media semana vale desde ese día', () => {
  const r = S.climb({ mountain: huascaran, days: week([150, 150, 150]), gearSince: { gear_abrigo: '2027-01-06' } });
  // Día 2 sin abrigo: 0,325. Día 3 con abrigo: +0,175 hasta 0,5 y el resto en nieve a la mitad.
  near(r.frac, 0.5 + 0.025 * S.NO_GEAR_FACTOR);
});

test('descansar dos días no baja; al tercero el avatar se cansa y baja', () => {
  const dos = S.climb({ mountain: huascaran, days: week([150, 150, 0, 0]), gearSince: ALL_GEAR });
  near(dos.frac, 0.4);
  assert.equal(dos.fatigued, false);
  assert.equal(dos.idleDays, 2);

  const tres = S.climb({ mountain: huascaran, days: week([150, 150, 0, 0, 0]), gearSince: ALL_GEAR });
  near(tres.frac, 0.4 - S.SLIDE);
  assert.equal(tres.fatigued, true);

  // Volver a entrenar corta el cansancio.
  const vuelve = S.climb({ mountain: huascaran, days: week([150, 150, 0, 0, 0, 75]), gearSince: ALL_GEAR });
  assert.equal(vuelve.fatigued, false);
  near(vuelve.frac, 0.4 - S.SLIDE + 0.1);
});

test('no se baja del campamento alcanzado', () => {
  // Llega a 0,30 (tramo de frío, campamento en 0,25) y deja de entrenar.
  const r = S.climb({ mountain: huascaran, days: week([150, 75, 0, 0, 0, 0, 0]), gearSince: ALL_GEAR });
  near(r.frac, 0.25);
  near(r.peak, 0.3);
});

test('hoy sin actividad todavía no cuenta como día perdido', () => {
  const days = week([150, 0, 0, 0]);
  days[3].done = false;
  const r = S.climb({ mountain: huascaran, days, gearSince: ALL_GEAR });
  assert.equal(r.idleDays, 2);
  near(r.frac, 0.2);
});

test('los días sin entrenar de antes del lunes también cuentan', () => {
  const r = S.climb({ mountain: huascaran, days: week([0]), gearSince: ALL_GEAR, idleBefore: 5 });
  assert.equal(r.fatigued, true);
  near(r.frac, 0); // ya está en la base: no puede bajar más
});

test('ganar un duelo da un empujón extra, con máximo semanal', () => {
  const uno = S.climb({ mountain: huascaran, days: week([75], { 0: { duelWins: 1 } }), gearSince: ALL_GEAR });
  near(uno.frac, 0.1 + S.DUEL_BONUS);
  const muchos = S.climb({ mountain: huascaran, days: week([0], { 0: { duelWins: 40 } }), gearSince: ALL_GEAR });
  near(muchos.frac, S.MAX_DUEL_BONUS * S.DUEL_BONUS);
  assert.equal(muchos.idleDays, 0, 'un duelo cuenta como día activo');
});

test('quien hace cumbre ya no baja', () => {
  const r = S.climb({ mountain: huascaran, days: week([150, 150, 150, 150, 150, 0, 0]), gearSince: ALL_GEAR });
  assert.equal(r.frac, 1);
  assert.equal(r.summitDay, '2027-01-08');
  assert.equal(r.fatigued, false);
});

test('la forma del avatar sigue los días activos de los últimos 28', () => {
  assert.deepEqual([0, 3, 4, 9, 10, 16, 22, 28].map(S.bodyStage), [0, 0, 1, 1, 2, 3, 4, 4]);
});

test('orden de la montaña: más alto primero y, en la cumbre, quien llegó antes', () => {
  const order = S.rankClimbers([
    { id: 'a', frac: 0.5 },
    { id: 'b', frac: 1, summitDay: '2027-01-09' },
    { id: 'c', frac: 1, summitDay: '2027-01-08' },
    { id: 'd', frac: 0.5, points: 900 },
  ]).map((c) => c.id);
  assert.deepEqual(order, ['c', 'b', 'd', 'a']);
});

test('aspecto del avatar: solo índices dentro de cada paleta', () => {
  assert.deepEqual(normalizeLook({}), DEFAULT_LOOK);
  assert.deepEqual(normalizeLook({ skin: 5, face: 4, hair: 0, hairColor: 5, color: 5 }), { skin: 5, face: 4, hair: 0, hairColor: 5, color: 5 });
  assert.equal(normalizeLook({ skin: LOOK_OPTIONS.skin }), null);
  assert.equal(normalizeLook({ face: -1 }), null);
  assert.equal(normalizeLook({ color: '2' }), null);
  assert.equal(normalizeLook('rojo'), null);
  assert.equal(normalizeLook([1, 2]), null);
  assert.deepEqual(lookOf({}), DEFAULT_LOOK);
  assert.deepEqual(lookOf({ look: { color: 3 } }), { ...DEFAULT_LOOK, color: 3 });
});

test('cada montaña tiene una parada al final de cada tramo menos el último', () => {
  for (const m of S.MOUNTAINS) {
    assert.deepEqual(m.stops.map((s) => s.at), m.zones.slice(0, -1).map((z) => z.to), m.key);
    assert.equal(new Set(m.stops.map((s) => s.game)).size, m.stops.length, `${m.key} repite juego`);
    for (const s of m.stops) assert.ok(S.GAMES[s.game] && s.title && s.text);
  }
});

test('la tarea de cada parada cambia por semana, no se repite y respeta lo que usa la cuenta', () => {
  const monday = new Date('2027-01-04T05:00:00Z');
  const seen = new Set();
  for (let w = 0; w < 12; w++) {
    const weekStart = new Date(monday.getTime() + w * 7 * 86400000);
    const ids = [0, 1, 2].map((stop) => S.taskFor({ weekStart, stop, features: ['steps', 'nutrition'], company: 5 }));
    assert.equal(new Set(ids).size, 3);
    ids.forEach((i) => seen.add(i));
    for (const stop of [0, 1, 2]) {
      const gym = S.taskFor({ weekStart, stop, features: ['gym'], company: 0 });
      assert.ok(['poster', 'checkin'].includes(gym)); // siempre hay una que se puede hacer a solas
    }
  }
  assert.equal(seen.size, Object.keys(S.TASKS).length);
});

test('premio por puesto: solo con competencia y solo el podio', () => {
  assert.deepEqual([1, 2, 3, 4].map((p) => S.placeBonus(p, 5)), [2000, 1000, 500, 0]);
  assert.equal(S.placeBonus(1, 2), 0);
});

test('llega arriba el día que pasa la última parada, no el que juntó los puntos', () => {
  const mountain = S.MOUNTAINS[0];
  const state = { frac: 1, peak: 1, summited: true, summitDay: '2027-01-08', altitudeM: mountain.summitM };
  const passed = { 0: '2027-01-05', 1: '2027-01-06', 2: '2027-01-09' };
  assert.equal(S.applyStops({ mountain, state, passed }).summitDay, '2027-01-09');
  const waiting = S.applyStops({ mountain, state, passed: { 0: '2027-01-05' } });
  assert.deepEqual([waiting.stop, waiting.summited, waiting.summitDay], [1, false, null]);
  assert.ok(waiting.waitingM > 0);
});
