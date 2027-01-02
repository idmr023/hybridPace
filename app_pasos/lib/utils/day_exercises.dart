/// Los ejercicios de técnica (o las series) de un día, tal como los mandan
/// `GET /coach/today`, `/coach/calendar` y `/plan` en `runRoutines`:
/// `[{id, name, drills, items: [{title, detail, kind}]}]`. Funciones puras.
/// Ver docs/PANEL.md (Técnica de carrera).
library;

List<Map> routinesIn(dynamic v) => (v as List? ?? const []).whereType<Map>().where((r) => itemsIn(r).isNotEmpty).toList();
List<Map> itemsIn(Map routine) => (routine['items'] as List? ?? const []).whereType<Map>().toList();

/// Cuántos son ejercicios de técnica (sin contar el calentamiento ni el trote).
int drillCount(List<Map> routines) => routines.fold(0, (a, r) => a + ((r['drills'] as num?)?.toInt() ?? 0));

/// «8 ejercicios de técnica», «1 ejercicio de técnica» o vacío.
String drillsWords(List<Map> routines) => switch (drillCount(routines)) { 0 => '', 1 => '1 ejercicio de técnica', final n => '$n ejercicios de técnica' };

/// Lo que dice el botón que abre la lista.
String exercisesButton(List<Map> routines) => switch (drillCount(routines)) { 0 => 'Ver paso a paso', 1 => 'Ver el ejercicio', final n => 'Ver los $n ejercicios' };

/// El detalle del día sin lo que ya se ve en la lista: «Rutina: Técnica A» y,
/// si los ejercicios venían escritos de corrido, esa misma enumeración.
String dayNotes(String? description, List<Map> routines) {
  var text = (description ?? '').trim();
  if (text.isEmpty || routines.isEmpty) return text;
  for (final r in routines) {
    text = text.replaceAll(RegExp('(?:\\s*[·+]\\s*)?Rutina: ${RegExp.escape('${r['name']}')}', caseSensitive: false), '');
  }
  text = text.replaceFirst(RegExp(r'^[\s·+]+'), '').trim();
  final plain = text.toLowerCase();
  final drills = [for (final r in routines) ...itemsIn(r).where((x) => x['kind'] == 'drill')];
  final said = drills.where((x) => plain.contains('${x['title']}'.toLowerCase())).length;
  return said >= 2 && said * 2 >= drills.length ? '' : text;
}

/// [session] del plan con sus ejercicios: la lista de rutinas viene una sola
/// vez en [plan] y cada sesión dice cuáles usa (`runRoutineIds`).
Map withExercises(Map session, Map plan) {
  final ids = (session['runRoutineIds'] as List? ?? const []).map((e) => '$e').toList();
  if (ids.isEmpty) return session;
  final all = (plan['runRoutines'] as List? ?? const []).whereType<Map>();
  return {...session, 'runRoutines': [for (final id in ids) ...all.where((r) => '${r['id']}' == id)]};
}
