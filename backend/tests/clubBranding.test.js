const test = require('node:test');
const assert = require('node:assert/strict');
const {
  CLUB_ACCENTS, MAX_LOGO_BYTES, cleanAccent, clubBrand, publicClubView, searchRegex, sniffImage, parseLogo,
} = require('../utils/clubBranding');
const { userView } = require('../routes/auth');

test('color del club: solo los de la paleta', () => {
  for (const a of CLUB_ACCENTS) assert.equal(cleanAccent(a), a);
  for (const bad of ['red', '#ff0000', '', null, 3]) assert.equal(cleanAccent(bad), null);
});

test('marca del club: id, nombre y color (naranja si no eligió o es inválido)', () => {
  assert.equal(clubBrand(null), null);
  assert.deepEqual(clubBrand({ _id: 'c1', name: 'Team Lima', accent: 'blue' }), { id: 'c1', name: 'Team Lima', accent: 'blue', logoVersion: 0, verified: false });
  assert.equal(clubBrand({ _id: 'c1', name: 'X', verification: { status: 'approved' } }).verified, true);
  assert.equal(clubBrand({ _id: 'c1', name: 'X', verification: { status: 'pending' } }).verified, false);
  assert.equal(clubBrand({ _id: 'c1', name: 'X', logoVersion: 3 }).logoVersion, 3);
  assert.equal(clubBrand({ _id: 'c1', name: 'X' }).accent, 'orange');
  assert.equal(clubBrand({ _id: 'c1', name: 'X', accent: 'rojo' }).accent, 'orange');
});

test('vista pública del club: nunca el código ni los miembros', () => {
  const v = publicClubView({ _id: 'c1', name: 'Team Lima', accent: 'teal', code: 'ABC123', owner: 'u1', members: ['u1', 'u2'], description: 'Hola' });
  assert.deepEqual(v, { id: 'c1', name: 'Team Lima', accent: 'teal', logoVersion: 0, verified: false, description: 'Hola', membersCount: 2 });
});

test('búsqueda: mínimo 2 letras y sin metacaracteres', () => {
  assert.equal(searchRegex('a'), null);
  assert.equal(searchRegex(undefined), null);
  assert.ok(searchRegex('lima').test('Team LIMA Runners'));
  assert.ok(!searchRegex('.*').test('Team Lima'));
  assert.ok(searchRegex('a+b').test('club a+b'));
});

test('userView: sin club principal → club null; con club → su marca', () => {
  assert.equal(userView({ _id: 'u1' }).club, null);
  assert.deepEqual(userView({ _id: 'u1' }, { id: 'c1', name: 'T', accent: 'pink' }).club, { id: 'c1', name: 'T', accent: 'pink' });
});

const PNG = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(32)]);
const JPG = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.alloc(32)]);
const WEBP = Buffer.concat([Buffer.from('RIFF'), Buffer.alloc(4), Buffer.from('WEBP'), Buffer.alloc(32)]);

test('logo: el tipo sale de los bytes, no de lo que diga el cliente', () => {
  assert.equal(sniffImage(PNG), 'image/png');
  assert.equal(sniffImage(JPG), 'image/jpeg');
  assert.equal(sniffImage(WEBP), 'image/webp');
  assert.equal(sniffImage(Buffer.from('<svg onload=alert(1)></svg>')), null);
  assert.equal(sniffImage(Buffer.from('GIF89a..........')), null);
  assert.equal(sniffImage('texto'), null);
});

test('logo: acepta base64 (con o sin prefijo data:) y rechaza lo demás', () => {
  assert.equal(parseLogo(PNG.toString('base64')).contentType, 'image/png');
  const viaDataUrl = parseLogo(`data:image/jpeg;base64,${JPG.toString('base64')}`);
  assert.equal(viaDataUrl.contentType, 'image/jpeg');
  assert.ok(viaDataUrl.data.equals(JPG));
  for (const bad of [undefined, '', 5, Buffer.from('hola mundo, no soy imagen').toString('base64')]) {
    assert.throws(() => parseLogo(bad), (e) => e.status === 400);
  }
  const huge = Buffer.concat([PNG, Buffer.alloc(MAX_LOGO_BYTES)]);
  assert.throws(() => parseLogo(huge.toString('base64')), /pesa demasiado/);
});
