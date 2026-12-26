// Importación del historial de Strava para el Rewind: pide todas las páginas
// del rango y no repite el mismo rango seguido. Strava y Mongo simulados.
const test = require('node:test');
const assert = require('node:assert');
const path = require('node:path');

const calls = [];
const pages = { 1: Array.from({ length: 100 }, (_, i) => ({ id: i + 1 })), 2: [{ id: 101 }, { id: 102 }] };
require.cache[path.resolve(__dirname, '../services/stravaClient.js')] = {
  exports: {
    hasStrava: (u) => !!u.strava,
    getStravaAccessToken: async () => 'tok',
    stravaGet: async (_t, url, q) => { calls.push(q); return pages[q.page] || []; },
  },
};
require.cache[path.resolve(__dirname, '../routes/training.js')] = {
  exports: { toSessionFromStrava: (user, act) => ({ user, stravaActivityId: act.id, source: 'strava' }), summaryFields: (d) => d },
};
const TrainingSession = require('../models/TrainingSession');
const saved = new Set();
TrainingSession.updateOne = async (q) => {
  const k = q.stravaActivityId;
  const isNew = !saved.has(k);
  saved.add(k);
  return { upsertedCount: isNew ? 1 : 0 };
};
const { backfillStrava } = require('../services/stravaBackfill');

test('trae todas las páginas del año y no repite el mismo rango seguido', async () => {
  const user = { _id: 'u1', strava: { athleteId: 1 } };
  const from = new Date('2026-01-01T05:00:00Z');
  const to = new Date('2027-01-01T05:00:00Z');
  const now = Date.parse('2026-12-26T12:00:00Z');
  assert.equal(await backfillStrava(user, from, to, { now }), 102);
  assert.equal(calls.length, 2);
  assert.equal(calls[0].after, Math.floor(from / 1000));
  assert.equal(calls[0].before, Math.floor(now / 1000)); // no pide el futuro
  assert.equal(await backfillStrava(user, from, to, { now: now + 60000 }), 0);
  assert.equal(calls.length, 2);
  assert.equal(await backfillStrava({ _id: 'u2' }, from, to, { now }), 0); // sin Strava
});
