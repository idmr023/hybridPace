// Ejercicios de técnica escritos "de corrido": una IA (o la hoja del coach) los
// manda muchas veces en una sola línea ("Skipping A 3x30 m, talones 3x20 m y
// carioca") o como lista dentro de otro paso. Aquí se separan en uno por
// ejercicio, para que ninguno se pierda. Funciones puras. Ver docs/PANEL.md.

const norm = (t) => String(t ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim();
const toNum = (s) => parseFloat(String(s).replace(',', '.'));

// Cosas que suenan a ejercicio de técnica o de circuito al aire libre.
const DRILLISH_RE = /\b(skip\w*|talon\w*|rodillas?|high knees|butt kicks?|carioca\w*|multisalt\w*|salt\w*|progresiv\w*|strides?|aceleracion\w*|sprints?|drills?|braceo|brazos|muslos?|zancad\w*|desplant\w*|lunges?|tobill\w*|puntas|puntillas|tijeras?|galop\w*|soldad\w*|patad\w*|burpees?|escaler\w*|escalon\w*|conos|vallas|gradas|caminata|plancha|planks?|sentadillas?|elevacion\w*|bounding|bounds|pogos?|hops?|[ab]-?skips?|lateral\w*|cruzad\w*)\b/;
// Sin medida, solo estas bastan para decir "esto es otro ejercicio": "rodilla
// alta" o "brazos sueltos" suelen ser indicaciones del anterior.
const STRONG_RE = /\b(skip\w*|talon\w*|rodillas (?:arriba|al pecho|altas)|high knees|butt kicks?|carioca\w*|multisalt\w*|saltos?|progresiv\w*|strides?|aceleracion\w*|sprints?|braceo|zancad\w*|desplant\w*|lunges?|tijeras?|galop\w*|burpees?|planchas?|sentadillas?|bounds?|bounding|pogos?|pasos al muslo)\b/;
const WARM_RE = /\b(calentamiento|calentar|movilidad|warm ?up)\b/;
const COOL_RE = /\b(enfriamiento|vuelta a la calma|estiramientos?|estirar|cool ?down)\b/;
const RUN_RE = /\b(trote|trotar|rodaje|correr|carrera continua|carrera suave|suave|easy run)\b/;
// Un nombre que no dice qué ejercicio es: la lista está en la nota.
const GENERIC_RE = /^(?:(?:bloque|ejercicios?|circuito|trabajo|parte|sesion|rutina)(?: de)? ?)?(?:tecnica(?: de (?:carrera|correr|running))?|drills?|principal|ejercicios?|circuito)?$/;

const UNIT = '(kms?|mts?|metros?|m|minutos?|mins?|segundos?|segs?|seg|s|pasos|repeticiones|reps?|rep|saltos|veces|["”″]|\'\'|[\'’′])';
const NUM = '(\\d+(?:[.,]\\d+)?)(?:\\s*(?:-|–|a)\\s*(\\d+(?:[.,]\\d+)?))?';
const END = '(?![\\wáéíóúñ])';
const SIDE = '(\\s*(?:por|x|c/|cada)\\s*(?:lado|pierna|brazo|pie)s?)?';
const SETS_RE = new RegExp(`(\\d{1,2})\\s*(?:x|×|\\*|(?:series|vueltas|rondas|veces|sets)\\s*(?:de|x|×))\\s*${NUM}\\s*(?:${UNIT}${END})?${SIDE}`, 'i');
const AMOUNT_RE = new RegExp(`(?<![\\wáéíóúñ])${NUM}\\s*${UNIT}${END}${SIDE}`, 'i');
const ONLY_SETS_RE = /(?<![\wáéíóúñ])(\d{1,2})\s*(?:series|sets|vueltas|rondas)\b/i;
const REST_RE = /\(?\b(?:rec|recup\w*|desc|descans\w*|pausas?|rest)\b\.?\s*:?\s*(?:de\s+)?(\d+(?:[.,]\d+)?)\s*(minutos?|mins?|segundos?|segs?|s|["”″]|''|['’′])?(?![\wáéíóúñ])\s*\)?/i;

/** Cantidad con unidad → campo del paso. */
function amountOf(a, b, unit, side) {
  const u = norm(unit || '');
  const mid = b == null ? toNum(a) : (toNum(a) + toNum(b)) / 2;
  if (/^kms?$/.test(u)) return { m: mid * 1000 };
  if (/^(m|mts?|metros?)$/.test(u)) return { m: mid };
  if (/^(min|mins|minutos?)$/.test(u) || /^['’′]$/.test(u)) return { min: mid };
  if (/^(s|segs?|segundos?)$/.test(u) || /^(["”″]|'')$/.test(u)) return { seconds: mid };
  const n = b == null ? String(a) : `${a}-${b}`;
  if (u === 'pasos') return { reps: `${n} pasos` };
  return { reps: `${n}${side ? ` ${side.trim().replace(/^(?:x|c\/|cada)\s*/i, 'por ')}` : ''}` };
}

const AMOUNTS = ['m', 'min', 'seconds', 'reps'];
const cap = (t) => t.charAt(0).toUpperCase() + t.slice(1);

/**
 * "Skipping A 3x30 m (rec 30 s)" → { name, sets?, m? | min? | seconds? | reps?,
 * restSec?, measured }. `name` queda vacío si solo había números.
 */
function parseDrill(text) {
  let t = String(text ?? '').replace(/^[\s•·*▪●\-–—>]+/, '').replace(/^\d{1,2}[.)]\s+/, '').trim();
  const out = {};
  const rest = REST_RE.exec(t);
  if (rest) {
    out.restSec = Math.round(toNum(rest[1]) * (/^(m|['’′]$)/i.test(rest[2] || '') ? 60 : 1));
    t = t.replace(rest[0], ' ');
  }
  const sets = SETS_RE.exec(t);
  if (sets) {
    out.sets = +sets[1];
    Object.assign(out, amountOf(sets[2], sets[3], sets[4], sets[5]));
    t = t.replace(sets[0], ' ');
  } else {
    const only = ONLY_SETS_RE.exec(t);
    if (only) { out.sets = +only[1]; t = t.replace(only[0], ' '); }
    const one = AMOUNT_RE.exec(t);
    if (one) { Object.assign(out, amountOf(one[1], one[2], one[3], one[4])); t = t.replace(one[0], ' '); }
  }
  const name = t.replace(/\(\s*\)/g, ' ').replace(/\s+/g, ' ')
    .replace(/^[\s:;,.\-–—·(]+|[\s:;,.\-–—·]+$/g, '').replace(/^(?:de|con)\s+|\s+(?:de|en|por|x)$/gi, '').trim();
  // "4 progresivos de 80 m": el número de delante son las series.
  const count = /^(\d{1,2})\s+(?=[a-záéíóúñ]{3})/i.exec(name);
  if (count && out.sets == null && AMOUNTS.some((k) => out[k] != null)) out.sets = +count[1];
  // "(alto" sin cerrar: el paréntesis quedó suelto al quitar la medida.
  const open = (name.match(/\(/g) || []).length > (name.match(/\)/g) || []).length;
  const label = (count && out.sets === +count[1] ? name.slice(count[0].length) : name).replace(open ? /\(/g : /$^/, '');
  return { name: cap(label), ...out, measured: AMOUNTS.some((k) => out[k] != null) };
}

/** Corta por comas, +, ;, saltos de línea, viñetas o numeración, sin entrar en paréntesis ni en decimales. */
function splitText(text) {
  const t = String(text ?? '').replace(/\r/g, '').replace(/(^|[\s,;])\d{1,2}[.)]\s+(?=[A-Za-zÁÉÍÓÚÑáéíóúñ])/g, '$1\n');
  const parts = [];
  let buf = '';
  let depth = 0;
  for (let i = 0; i < t.length; i++) {
    const c = t[i];
    if (c === '(' || c === '[') depth++;
    if (c === ')' || c === ']') depth = Math.max(0, depth - 1);
    const decimal = c === ',' && /\d/.test(t[i - 1] || '') && /\d/.test(t[i + 1] || '');
    const spaced = /\s/.test(t[i - 1] || ' ') && /\s/.test(t[i + 1] || ' ');
    const cut = c === '\n' || (depth === 0 && ((c === ',' && !decimal) || c === ';' || c === '•' || c === '|' || c === '+' || ((c === '·' || c === '/' || c === '→') && spaced)));
    if (cut) { parts.push(buf); buf = ''; if (c === '\n') depth = 0; } else buf += c;
  }
  parts.push(buf);
  return parts.map((p) => p.trim()).filter(Boolean);
}

/**
 * Lista de ejercicios escrita de corrido → [{ name, sets, m…, note? }] o null si
 * el texto habla de un solo ejercicio (o no es una lista).
 */
function listOf(text) {
  let t = String(text ?? '').trim();
  if (!t) return null;
  let sets = null;
  // "3 vueltas: skipping 30 m + talones 30 m" · "3 x (skipping + talones)".
  const round = /^(\d{1,2})\s*(?:x\s*\(|×\s*\(|(?:vueltas|rondas|series|veces)\s*(?:de|a)?\s*[:(])\s*([\s\S]+?)\)?$/i.exec(t);
  if (round) { sets = +round[1]; t = round[2]; }
  // "Técnica: skipping A, talones…" → lo que va después de los dos puntos.
  const head = /^([^:,;\n+]{1,40}):\s*([\s\S]+)$/.exec(t);
  if (head && GENERIC_RE.test(norm(head[1]))) t = head[2];
  const parts = splitText(t);
  // "…, talones y carioca": la última coma suele ser una "y".
  const last = /^(.+?)\s+(?:y|e|and)\s+(.+)$/i.exec(parts[parts.length - 1] || '');
  if (last && DRILLISH_RE.test(norm(last[1])) && DRILLISH_RE.test(norm(last[2]))) parts.splice(-1, 1, last[1], last[2]);
  if (parts.length < 2) return null;
  const items = [];
  const parsed = parts.map(parseDrill);
  const anyMeasured = parsed.some((d) => d.measured);
  const isOther = (name) => (anyMeasured ? STRONG_RE : DRILLISH_RE).test(norm(name)) || !!kindOfText(name);
  for (const d of parsed) {
    const prev = items[items.length - 1];
    if (!/[a-záéíóúñ]{3}/i.test(d.name)) {
      // Solo números ("60 m, 80 m, 100 m"): no es una lista de ejercicios.
      if (d.measured) return null;
      if (prev && d.restSec) prev.restSec = prev.restSec ?? d.restSec;
      continue;
    }
    if (!d.measured && !isOther(d.name)) {
      // "espalda recta": indicación del ejercicio anterior.
      if (prev) { prev.note = [prev.note, d.name.charAt(0).toLowerCase() + d.name.slice(1)].filter(Boolean).join(', '); continue; }
    }
    items.push(d);
  }
  const good = Math.max(items.filter((x) => x.measured).length, items.filter((x) => STRONG_RE.test(norm(x.name))).length);
  if (items.length < 2 || good < 2) return null;
  return items.map(({ measured, ...x }) => ({ ...x, ...(x.sets == null && sets ? { sets } : {}) }));
}

/** 'warmup' | 'cooldown' | 'run' si el texto lo dice, o null. */
function kindOfText(text) {
  const t = norm(text);
  if (WARM_RE.test(t)) return 'warmup';
  if (COOL_RE.test(t)) return 'cooldown';
  return RUN_RE.test(t) && !DRILLISH_RE.test(t) ? 'run' : null;
}

const isGeneric = (name) => GENERIC_RE.test(norm(name));
const isDrillish = (name) => DRILLISH_RE.test(norm(name));

module.exports = { listOf, parseDrill, kindOfText, isGeneric, isDrillish };
