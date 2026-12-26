import '../models/routine.dart';

const _weekdays = ['lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', 'domingo'];

String _plain(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[áà]'), 'a')
    .replaceAll(RegExp('[éè]'), 'e')
    .replaceAll(RegExp('[íì]'), 'i')
    .replaceAll(RegExp('[óò]'), 'o')
    .replaceAll(RegExp('[úùü]'), 'u');

/// Día de la semana (1 = lunes … 7 = domingo) que dice el nombre de la rutina, o null.
int? routineWeekday(String name) {
  final n = _plain(name);
  for (var i = 0; i < 7; i++) {
    if (RegExp('\\b${_weekdays[i]}\\b').hasMatch(n)) return i + 1;
  }
  return null;
}

/// Número de «Día 3», «Rutina 2», «D1»… o null.
int? routineNumber(String name) {
  final m = RegExp(r'^\s*(?:d[ií]a|rutina|d)\s*(\d{1,2})\b', caseSensitive: false).firstMatch(name);
  return m == null ? null : int.parse(m.group(1)!);
}

/// Rutinas en el orden de la semana: primero por número de día o por día de
/// la semana; las demás, por nombre. Los calentamientos al final.
List<Routine> orderRoutines(Iterable<Routine> list) {
  int key(Routine r) => routineNumber(r.name) ?? routineWeekday(r.name) ?? 99;
  final out = [...list];
  out.sort((a, b) {
    if (a.isWarmup != b.isWarmup) return a.isWarmup ? 1 : -1;
    final k = key(a).compareTo(key(b));
    return k != 0 ? k : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return out;
}

/// La rutina que dice el día de hoy en su nombre («Día 1 - Lunes»).
Routine? routineForToday(Iterable<Routine> list, DateTime now) =>
    list.where((r) => !r.isWarmup && routineWeekday(r.name) == now.weekday).firstOrNull;
