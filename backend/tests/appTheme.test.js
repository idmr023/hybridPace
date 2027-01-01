const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const { APP_THEMES, THEME_BY_MOUNTAIN, cleanTheme } = require('../utils/appTheme');
const { MOUNTAINS, mountainForWeek } = require('../utils/summit');
const { weekInfo } = require('../services/leagueService');

const dart = fs.readFileSync(path.join(__dirname, '../../app_pasos/lib/config/app_palette.dart'), 'utf8');

test('tema: solo claves conocidas', () => {
  assert.strictEqual(cleanTheme('selva'), 'selva');
  assert.strictEqual(cleanTheme('semana'), 'semana');
  for (const bad of ['rosado', '', null, undefined, 3, { $ne: 1 }]) assert.strictEqual(cleanTheme(bad), null);
});

test('tema: las claves son las mismas que en la app', () => {
  const inApp = [...dart.matchAll(/^ {4}key: '(\w+)'/gm)].map((m) => m[1]);
  assert.deepStrictEqual([...inApp, 'semana'].sort(), [...APP_THEMES].sort());
});

test('«cambia solo»: la app reparte los temas en el mismo orden que las montañas', () => {
  const order = dart.match(/_byMountain = \[([^\]]+)\]/)[1].split(',').map((s) => s.trim());
  assert.deepStrictEqual(order, MOUNTAINS.map((m) => THEME_BY_MOUNTAIN[m.key]));
  const names = [...dart.match(/mountainNames = \[([^\]]+)\]/)[1].matchAll(/'([^']+)'/g)].map((m) => m[1]);
  assert.deepStrictEqual(names, MOUNTAINS.map((m) => m.name));
});

test('«cambia solo»: la cuenta de semanas de la app da la montaña del servidor', () => {
  // Misma fórmula que AppPalette.mountainIndex; sus casos están también en
  // app_pasos/test/app_palette_test.dart.
  const DAY = 86400000;
  const LIMA = 5 * 3600000;
  const index = (now) => {
    const days = Math.trunc((now.getTime() - LIMA) / DAY);
    const monday = days - ((days + 3) % 7);
    return Math.trunc((monday * DAY + LIMA) / (7 * DAY)) % MOUNTAINS.length;
  };
  for (let t = Date.UTC(2026, 11, 20); t < Date.UTC(2027, 2, 20); t += 5 * 3600000 + 1234567) {
    const now = new Date(t);
    assert.strictEqual(MOUNTAINS[index(now)].key, mountainForWeek(weekInfo(now).start).key, now.toISOString());
  }
  assert.strictEqual(index(new Date('2027-01-01T12:00:00Z')), MOUNTAINS.indexOf(mountainForWeek(weekInfo(new Date('2027-01-01T12:00:00Z')).start)));
});
