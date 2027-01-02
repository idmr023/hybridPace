// Qué ejercicios tocan un día: une el día del plan con su rutina de correr
// (técnica, series…) para que se vean ahí mismo y no haya que buscarlos en
// Entrenamiento. Funciones puras. Ver docs/PANEL.md (Técnica de carrera).

const { summarize } = require('./runWorkouts');
const { listOf } = require('./drillList');

const plain = (t) => String(t ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim();
const KIND_TITLE = { warmup: 'Calentamiento', run: 'Correr', interval: 'Series', cooldown: 'Enfriamiento', drill: 'Técnica' };

/** "Skipping A · 3 × 30 m (rec 30 s)" → { title, detail }. */
function drillItem(note, fallback) {
  const [title, ...rest] = String(note || '').split(' · ').map((x) => x.trim()).filter(Boolean);
  return { title: title || KIND_TITLE.drill, detail: rest.join(' · ') || (title ? '' : fallback) };
}

const amountText = (x) => {
  const each = x.m ? `${Math.round(x.m)} m` : x.min ? `${String(x.min).replace('.', ',')} min` : x.seconds ? `${Math.round(x.seconds)} s` : x.reps ? `${x.reps}${/[a-z]/i.test(x.reps) ? '' : ' reps'}` : '';
  return each ? `${x.sets > 1 ? `${x.sets} × ` : ''}${each}${x.restSec ? ` (rec ${x.restSec} s)` : ''}` : '';
};

/** Pasos guardados → [{ title, detail, kind }], uno por ejercicio. */
function itemsOf(steps = [], sport = 'run') {
  return steps.flatMap((s) => {
    const amount = summarize([{ ...s, note: '' }], sport);
    if (s.kind === 'drill') {
      // Importadas antes: varios ejercicios dentro de un solo paso.
      const many = listOf(s.note);
      if (many) return many.map((x) => ({ title: x.name, detail: [amountText(x), x.note].filter(Boolean).join(' · '), kind: 'drill' }));
      return [{ ...drillItem(s.note, amount), kind: 'drill' }];
    }
    const clean = s.kind === 'warmup' ? amount.replace(' calentamiento', '') : s.kind === 'cooldown' ? amount.replace(' enfriamiento', '') : amount;
    return [{ title: KIND_TITLE[s.kind] || 'Correr', detail: [clean, s.note].filter(Boolean).join(' · '), kind: s.kind }];
  });
}

/** Una rutina para mostrarla en el día. `drills` = cuántos son ejercicios de técnica. */
function routineView(w) {
  const items = itemsOf(w.steps, w.sport || 'run');
  return { id: w._id ? String(w._id) : null, name: w.name, items, drills: items.filter((x) => x.kind === 'drill').length };
}

/**
 * Rutinas de correr de un día, en orden y sin repetir. `day`:
 * { runRoutine?, description?, title?, type?, gym? }. Manda la que nombra el
 * plan (`runRoutine`, o «Rutina: X» en los planes importados antes); después la
 * técnica que se separó de su rutina de gimnasio («Técnica · X»); después la
 * que se llama igual que la sesión.
 */
function routinesOfDay(day, workouts = []) {
  if (!day || !workouts.length) return [];
  const byName = new Map(workouts.map((w) => [plain(w.name), w]));
  const out = [];
  const add = (w) => { if (w && !out.includes(w)) out.push(w); };
  const named = plain(day.runRoutine);
  if (named) {
    add(byName.get(named));
    if (!out.length) named.split(' + ').forEach((n) => add(byName.get(n.trim())));
  }
  // El nombre más largo primero: «Técnica A» no debe ganarle a «Técnica A larga».
  let text = plain(day.description);
  for (const w of [...workouts].sort((a, b) => b.name.length - a.name.length)) {
    const mark = `rutina: ${plain(w.name)}`;
    if (text.includes(mark)) { text = text.replace(mark, ' '); add(w); }
  }
  for (const g of plain(day.gym).split(' + ').filter(Boolean)) add(byName.get(`tecnica · ${g}`.slice(0, 60)));
  if (!out.length) add(byName.get(plain(day.title)));
  return out.map(routineView);
}

/** Igual, para lo que devuelve `plannedFor` (con la sesión del plan, si la hay). */
function routinesFor(planned, session, workouts) {
  if (!planned || planned.kind === 'rest') return [];
  return routinesOfDay({ ...planned, runRoutine: planned.kind === 'run' && planned.source === 'plan' ? session?.runRoutine : null }, workouts);
}

module.exports = { itemsOf, routineView, routinesOfDay, routinesFor };
