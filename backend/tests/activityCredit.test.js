const test = require('node:test');
const assert = require('node:assert/strict');
const {
  dayCredit, earnRules, earnNotes, CREDIT_PER_KM, FOOT_SPORTS, STEPS_PER_KM, DAILY_CAP, MANUAL_CAP,
} = require('../utils/activityCredit');

test('un día solo de pasos paga los pasos, como antes', () => {
  assert.equal(dayCredit({ steps: 8200 }).credit, 8200);
  assert.equal(dayCredit({}).credit, 0);
});

test('correr paga por km y descuenta esos pasos del día', () => {
  // 15.000 pasos con una carrera de 10 km: 2.000 pasos + 15.000 de la carrera.
  const r = dayCredit({ steps: 15000, live: [{ sport: 'run', km: 10 }] });
  assert.equal(r.paidSteps, 2000);
  assert.equal(r.activity, 15000);
  assert.equal(r.credit, 17000);
});

test('una actividad a pie nunca hace que el día pague menos que sus pasos', () => {
  for (const sport of FOOT_SPORTS) {
    assert.ok(CREDIT_PER_KM[sport] >= STEPS_PER_KM, sport);
    for (const steps of [0, 3000, 12000, 26000]) {
      for (const km of [0.4, 3, 10, 21]) {
        const { credit } = dayCredit({ steps, sessions: [{ sport, km }] });
        assert.ok(credit >= steps, `${sport} ${km} km con ${steps} pasos`);
      }
    }
  }
});

test('caminar paga por km solo si no hay pasos que ya lo cubran', () => {
  assert.equal(dayCredit({ steps: 9000, sessions: [{ sport: 'walk', km: 5 }] }).credit, 9000);
  assert.equal(dayCredit({ steps: 0, sessions: [{ sport: 'walk', km: 5 }] }).credit, 6500);
});

test('bici, natación y gimnasio suman sin tocar los pasos', () => {
  const r = dayCredit({
    steps: 6000,
    live: [{ sport: 'ride', km: 20 }],
    sessions: [{ sport: 'swim', km: 1.5 }],
    workouts: 1,
  });
  assert.equal(r.paidSteps, 6000);
  assert.equal(r.credit, 6000 + 6000 + 6000 + 500);
});

test('el gimnasio paga como máximo dos entrenamientos al día', () => {
  assert.equal(dayCredit({ workouts: 5 }).credit, 1000);
});

test('la misma carrera en vivo y por Strava cuenta una sola vez', () => {
  const r = dayCredit({ live: [{ sport: 'run', km: 10 }], sessions: [{ sport: 'run', km: 10.2 }] });
  assert.equal(r.credit, Math.floor(10.2 * 1500));
  // Deportes distintos el mismo día sí se suman.
  const both = dayCredit({ live: [{ sport: 'run', km: 5 }], sessions: [{ sport: 'swim', km: 1 }] });
  assert.equal(both.credit, 7500 + 4000);
});

test('lo escrito a mano tiene tope y no paga más que lo medido', () => {
  assert.equal(dayCredit({ manual: [{ sport: 'swim', km: 10 }] }).credit, MANUAL_CAP);
  assert.equal(dayCredit({ manual: [{ sport: 'swim', km: 0.5 }] }).credit, 2000);
  // Con pasos: una carrera corta a mano paga igual que medida.
  const manual = dayCredit({ steps: 8000, manual: [{ sport: 'run', km: 3 }] }).credit;
  const measured = dayCredit({ steps: 8000, sessions: [{ sport: 'run', km: 3 }] }).credit;
  assert.equal(manual, measured);
  // Y una larga a mano, menos que medida, sin bajar de los pasos.
  const longManual = dayCredit({ steps: 30000, manual: [{ sport: 'run', km: 21 }] }).credit;
  const longMeasured = dayCredit({ steps: 30000, sessions: [{ sport: 'run', km: 21 }] }).credit;
  assert.ok(longManual >= 30000 && longManual <= longMeasured);
});

test('tope diario: las actividades no pasan de 30.000, los pasos solos sí', () => {
  assert.equal(dayCredit({ steps: 5000, live: [{ sport: 'run', km: 42 }] }).credit, DAILY_CAP);
  assert.equal(dayCredit({ steps: 41000 }).credit, 41000);
  assert.equal(dayCredit({ steps: 41000, sessions: [{ sport: 'swim', km: 3 }] }).credit, 41000);
});

test('deportes sin tarifa y distancias inválidas no pagan', () => {
  assert.equal(dayCredit({ sessions: [{ sport: 'other', km: 12 }, { sport: 'run', km: -3 }, { sport: 'run' }] }).credit, 0);
});

test('las reglas que enseña la app cubren todas las tarifas', () => {
  const keys = earnRules().map((r) => r.key);
  for (const sport of Object.keys(CREDIT_PER_KM)) assert.ok(keys.includes(sport), sport);
  assert.ok(keys.includes('steps') && keys.includes('gym'));
  assert.ok(earnNotes().some((n) => n.includes('5.000')) && earnNotes().some((n) => n.includes('30.000')));
});
