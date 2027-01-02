// Lee el JSON que responde una IA aunque venga con errores: comillas sueltas
// dentro de un texto (1'30"), comillas tipográficas, comas que faltan o sobran,
// comentarios, varios bloques o la respuesta cortada a la mitad.
const { jsonrepair } = require('jsonrepair');

const isObject = (v) => !!v && typeof v === 'object' && !Array.isArray(v);

/** ¿El texto es (o quiso ser) JSON? Entonces nunca es una tabla ni una lista. */
function looksLikeJson(text) {
  const t = String(text || '');
  return /^\s*(?:```\w*\s*)?[{[]\s*(?:["“”'{[]|\w+\s*:|$)/.test(t) || /["“”'](?:plan|sessions|gym|exercises|runs|steps|nutrition|date)["“”']\s*:/i.test(t);
}

/**
 * Recorre el texto escapando las comillas que están DENTRO de un texto y mira
 * si quedó algo abierto. Una comilla cierra solo si después viene lo que toca
 * (fin, `}`, `]`, `:` o la siguiente clave). → { text, open }
 */
function escapeInner(src) {
  const stack = [];
  let out = '';
  let inString = false;
  for (let i = 0; i < src.length; i++) {
    const ch = src[i];
    if (!inString) {
      if (ch === '"') inString = true;
      else if (ch === '{' || ch === '[') stack.push(ch);
      else if (ch === '}' || ch === ']') stack.pop();
      out += ch;
      continue;
    }
    if (ch === '\\') { out += ch + (src[++i] ?? ''); continue; }
    if (ch !== '"') { out += ch; continue; }
    const rest = src.slice(i + 1, i + 121);
    const inArray = stack[stack.length - 1] === '[';
    const closes = /^\s*(?:[}\]:]|$)/.test(rest)
      || (inArray ? /^\s*,/.test(rest) : /^\s*,\s*(?:"[^"\n]{1,40}"\s*:|[A-Za-z_]\w*\s*:|[}\]]|\/\/|$)/.test(rest))
      || /^\s*\n\s*(?:"[^"\n]{1,40}"\s*:|\/\/)/.test(rest); // falta la coma
    if (closes) { inString = false; out += ch; } else out += '\\"';
  }
  return { text: out, open: inString || stack.length > 0 };
}

const straight = (t) => t.replace(/[“”]/g, '"');

/** Un trozo de texto → valor, o undefined. Primero tal cual; si no, reparado (`fix`). */
function parseOne(t, fix) {
  for (const make of [
    () => JSON.parse(t),
    () => JSON.parse(straight(t).replace(/,\s*([}\]])/g, '$1')),
    ...(!fix ? [] : [
      () => JSON.parse(jsonrepair(escapeInner(t).text)),
      () => JSON.parse(jsonrepair(t)),
      () => JSON.parse(jsonrepair(escapeInner(straight(t)).text)),
    ]),
  ]) {
    try {
      const v = make();
      if (v && typeof v === 'object') return v;
    } catch (_) { /* siguiente intento */ }
  }
  return undefined;
}

/** Une dos respuestas: las listas se suman y los objetos se completan. */
function merge(a, b) {
  if (Array.isArray(a) && Array.isArray(b)) return [...a, ...b];
  if (!isObject(a) || !isObject(b)) return b ?? a;
  const out = { ...a };
  for (const [k, v] of Object.entries(b)) out[k] = k in out && out[k] != null ? merge(out[k], v) : v;
  return out;
}

/** Lista suelta → objeto con sus partes (días, rutinas de gimnasio o varios trozos). */
function asObject(v) {
  if (isObject(v)) return v;
  const list = (v || []).filter(isObject);
  if (!list.length) return null;
  if (list.every((x) => x.date ?? x.fecha)) return { plan: { sessions: list } };
  if (list.every((x) => x.exercises ?? x.ejercicios)) return { gym: list };
  return list.reduce(merge, {});
}

/**
 * → { json: objeto | null, cut: bool }. `cut` = la respuesta llegó cortada: se
 * lee hasta lo último completo.
 */
function readJson(text) {
  const src = String(text || '').trim();
  const parts = src.split(/```(?:json5?|javascript|js)?/i);
  // Con bloques de código, lo de afuera es charla. El último puede no cerrar.
  const blocks = parts.length > 1 ? parts.filter((p, i) => i % 2 === 1 && /[{[]/.test(p)) : [];
  if (blocks.length > 1) {
    const each = blocks.map((b) => { try { return asObject(JSON.parse(b)); } catch (_) { return null; } });
    if (each.every(Boolean)) return { json: each.reduce(merge), cut: false };
  }
  // Dos partes pegadas seguidas (se cortó y siguió): se leen como una sola.
  const joined = blocks.join('');
  const body = /^\s*[{[]/.test(joined) ? joined : parts.join('');
  const fix = looksLikeJson(src); // una tabla con {llaves} no se toca
  const starts = [body.indexOf('{'), body.indexOf('[')].filter((i) => i >= 0);
  const end = Math.max(body.lastIndexOf('}'), body.lastIndexOf(']'));
  for (const from of starts.sort((a, b) => a - b)) {
    if (end <= from) continue;
    const t = body.slice(from, end + 1);
    const json = asObject(parseOne(t, fix));
    if (json && Object.keys(json).length) return { json, cut: escapeInner(straight(t)).open };
  }
  return { json: null, cut: false };
}

module.exports = { readJson, looksLikeJson, escapeInner };
