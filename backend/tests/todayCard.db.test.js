const test = require('node:test');
const assert = require('node:assert/strict');
const mongoose = require('mongoose');
const express = require('express');
const jwt = require('jsonwebtoken');

// «Hoy te toca» contra MongoDB de verdad (base temporal). Se salta sin
// TEST_MONGODB_URI. No usar la de producción:
//   TEST_MONGODB_URI=mongodb://127.0.0.1:27017 node --test tests/todayCard.db.test.js
test('«ya lo hice» marca el plan y borrarlo lo deshace', { skip: !process.env.TEST_MONGODB_URI }, async (t) => {
  process.env.JWT_SECRET = process.env.JWT_SECRET || 'solo-pruebas';
  const User = require('../models/User');
  const TrainingPlan = require('../models/TrainingPlan');
  const { localDateStr } = require('../services/planGenerator');
  await mongoose.connect(process.env.TEST_MONGODB_URI, { dbName: `hoy_${Date.now()}` });
  const app = express().use(express.json()).use('/coach', require('../routes/coach')).use('/plan', require('../routes/plan'));
  const server = app.listen(0);
  t.after(async () => {
    server.close();
    await mongoose.connection.dropDatabase();
    await mongoose.disconnect();
  });
  const ana = await User.create({ username: 'ana', password: 'secreta1', displayName: 'Ana' });
  const token = jwt.sign({ id: ana._id, userId: ana._id }, process.env.JWT_SECRET);
  const call = async (method, path, body) => {
    const r = await fetch(`http://127.0.0.1:${server.address().port}${path}`, {
      method, headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' }, body: body && JSON.stringify(body),
    });
    return { status: r.status, ...(await r.json()) };
  };
  const day = (n) => localDateStr(new Date(Date.now() + n * 86400000), -300);
  await TrainingPlan.create({
    user: ana._id, goalKm: 10, raceDate: day(30), startDate: day(-7), source: 'imported',
    sessions: [{ date: day(0), type: 'easy', title: 'Rodaje suave', distanceKm: 8 }, { date: day(3), type: 'long', title: 'Fondo', distanceKm: 14 }],
  });
  const isDone = async () => (await TrainingPlan.findOne({ user: ana._id }).lean()).sessions.some((s) => s.done);

  const before = await call('GET', '/coach/today?tz=-300');
  assert.equal(before.status, 200, JSON.stringify(before));
  assert.deepEqual([before.card.status, before.card.moveTo, before.card.next.title], [null, day(1), 'Fondo']);

  const yes = await call('POST', '/coach/today', { status: 'done', feeling: 4, tzOffsetMin: -300 });
  assert.deepEqual([yes.stage, yes.card.status, yes.planned.done, await isDone()], ['answered', 'done', true, true]);
  // Corregir la cara no pierde lo que marcó.
  await call('POST', '/coach/today', { status: 'done', feeling: 2, tzOffsetMin: -300 });
  await call('DELETE', '/coach/today?tz=-300');
  assert.equal(await isDone(), false);
  // De «ya lo hice» a «hoy no»: también se desmarca.
  await call('POST', '/coach/today', { status: 'done', feeling: 4, tzOffsetMin: -300 });
  const no = await call('POST', '/coach/today', { status: 'skipped', reason: 'time', tzOffsetMin: -300 });
  assert.deepEqual([no.card.status, no.planned.done, await isDone()], ['skipped', false, false]);
  await call('DELETE', '/coach/today?tz=-300');

  // Marcada a mano en el plan: borrar la respuesta no la toca.
  const sid = before.card.sessionId;
  await call('PATCH', `/plan/sessions/${sid}`, { done: true, doneKm: 7.5 });
  await call('POST', '/coach/today', { status: 'done', feeling: 4, tzOffsetMin: -300 });
  await call('DELETE', '/coach/today?tz=-300');
  assert.equal(await isDone(), true);
  await call('PATCH', `/plan/sessions/${sid}`, { done: false });

  // Pasarla a mañana y devolverla.
  assert.equal((await call('PUT', `/plan/sessions/${sid}`, { date: before.card.moveTo })).status, 200);
  const moved = await call('GET', '/coach/today?tz=-300');
  assert.deepEqual([moved.planned.kind, moved.card.next.date, moved.card.next.title], ['rest', day(1), 'Rodaje suave']);
  assert.equal((await call('PUT', `/plan/sessions/${sid}`, { date: day(0) })).status, 200);
  assert.equal((await call('GET', '/coach/today?tz=-300')).planned.title, 'Rodaje suave');
});
