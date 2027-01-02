/// Lo de hoy dicho en palabras que entiende cualquiera («Correr 8 km, suave»
/// en vez de «Rodaje suave · 8 km»). Funciones puras sobre lo que responde
/// `GET /api/coach/today`. Ver docs/INICIO.md.
library;

const _weekdays = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

String _num(num v) => (v % 1 == 0 ? '${v.toInt()}' : '${(v * 10).round() / 10}').replaceAll('.', ',');

/// «8 km», «unos 5,4 km» (si son aproximados) o vacío.
String kmWords(Map p) {
  final km = (p['km'] as num?) ?? 0;
  if (km <= 0) return '';
  return '${p['kmEstimated'] == true ? 'unos ' : ''}${_num(km)} km';
}

/// «Día 3 - Viernes - Pierna» → «Pierna»: la etiqueta del día ya no aporta.
String routineShortName(String name) {
  var n = name.replaceFirst(RegExp(r'^\s*gym:\s*', caseSensitive: false), '');
  n = n.replaceFirst(RegExp(r'^\s*(d[ií]a|rutina|d)\s*\d{1,2}\b', caseSensitive: false), '');
  n = n.replaceAll(RegExp(r'(?<![\p{L}])(lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)(?![\p{L}])', caseSensitive: false, unicode: true), '');
  n = n.replaceAll(RegExp(r'\(\s*[,y/\s]*\)'), '').replaceAll(RegExp(r'^[\s\-–—·:,|]+|[\s\-–—·:,|]+$'), '').replaceAll(RegExp(r'\s*[-–—·]\s*[-–—·]\s*'), ' · ');
  return n.trim();
}

/// Qué toca, en una frase corta y grande.
String todayHeadline(Map p) {
  final km = kmWords(p);
  final run = km.isEmpty ? 'Correr' : 'Correr $km';
  switch (p['kind']) {
    case 'gym':
      final name = routineShortName('${p['gym'] ?? p['title'] ?? ''}');
      return name.isEmpty || name.toLowerCase() == 'gym' || name.toLowerCase() == 'gimnasio' ? 'Ir al gimnasio' : 'Gimnasio: $name';
    case 'rest':
      return 'Descansar';
    case 'run':
      return switch (p['type']) {
        'easy' => '$run, suave',
        'recovery' => '$run, muy suave',
        'long' => '$run, sin apuro',
        'tempo' => '$run, a buen ritmo',
        'intervals' || 'quality' => 'Correr por series',
        'technique' => 'Técnica y trote suave',
        'race' => km.isEmpty ? '¡Hoy es tu carrera!' : '¡Hoy es tu carrera! $km',
        _ => run,
      };
    default:
      final t = '${p['title'] ?? ''}'.trim();
      return t.isEmpty ? 'Entrenar' : t;
  }
}

/// La rutina de gimnasio de un día en que **además** toca correr (u otro
/// deporte), lista para mostrar: «Gimnasio: Pierna». null si no hay.
String? alsoGym(Map p) {
  final gym = '${p['gym'] ?? ''}'.trim();
  return p['kind'] == 'gym' || gym.isEmpty ? null : todayHeadline({'kind': 'gym', 'gym': gym});
}

const _explain = {
  'easy': 'A un paso en el que puedas conversar.',
  'recovery': 'Muy tranquilo, solo para soltar las piernas.',
  'long': 'Despacio y parejo. Lleva agua.',
  'tempo': 'Fuerte pero parejo: podrías decir frases cortas.',
  'intervals': 'Ratos fuertes con descansos entre cada uno.',
  'quality': 'Ratos fuertes con descansos entre cada uno.',
  'technique': 'Ejercicios de técnica y después un trote suave.',
  'race': 'Confía en lo que entrenaste.',
};
const _structured = {'tempo', 'intervals', 'quality', 'technique'};

/// Cómo hacerlo: lo que dice el plan o, si no dice nada propio, una
/// explicación corta del tipo de sesión.
String todayDetail(Map p, {int? minutes}) {
  final parts = <String>[];
  if (minutes != null && minutes > 0) parts.add(durationWords(minutes));
  if (p['kind'] == 'run') {
    final type = '${p['type']}';
    final own = '${p['description'] ?? ''}'.trim();
    final title = '${p['title'] ?? ''}'.trim();
    // «8 km suaves: debes poder conversar» solo repite el titular.
    final repeats = !_structured.contains(type) && RegExp(r'^\d[\d.,]*\s*km\b').hasMatch(own);
    if (own.isNotEmpty && !repeats) {
      parts.add(_sentence(_structured.contains(type) && title.isNotEmpty && !own.toLowerCase().contains(title.toLowerCase()) ? '$title: $own' : own));
    } else {
      if (_structured.contains(type) && title.isNotEmpty) parts.add(_sentence(title));
      if (_explain[type] != null) parts.add(_explain[type]!);
    }
  }
  return parts.join(' ');
}

String _sentence(String s) => RegExp(r'[.!?…)]$').hasMatch(s) ? s : '$s.';

/// «Unos 50 minutos.», «Cerca de 2 horas.», «Cerca de 1 hora y 40 minutos.»
String durationWords(int minutes) {
  if (minutes < 60) return 'Unos $minutes minutos.';
  final h = minutes ~/ 60, m = minutes % 60;
  final hours = h == 1 ? '1 hora' : '$h horas';
  return m == 0 ? 'Cerca de $hours.' : 'Cerca de $hours y $m minutos.';
}

/// «Mañana toca: Correr 8 km, suave» / «El domingo toca: …», o null.
String? nextWords(Map? next, DateTime today) {
  final date = next == null ? null : DateTime.tryParse('${next['date']}');
  if (date == null) return null;
  final days = DateTime.utc(date.year, date.month, date.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  final when = days == 1 ? 'Mañana' : 'El ${_weekdays[date.weekday - 1]}';
  final what = next!['type'] == 'race' ? '¡tu carrera!' : _lowerFirst(todayHeadline(next));
  return '$when toca: $what${alsoGym(next) == null ? '' : ', y gimnasio'}';
}

String _lowerFirst(String s) => s.isEmpty ? s : '${s[0].toLowerCase()}${s.substring(1)}';

/// Qué muestra la tarjeta de hoy.
enum TodayView {
  /// Toca entrenar y aún no hay nada registrado.
  start,

  /// Ya hay algo hecho hoy: falta decir cómo te fue.
  how,
  done,
  skipped,
  rest,

  /// Semana en pausa por el check-in del domingo.
  recover,

  /// Sin plan ni semana tipo: elegir qué hacer.
  empty,
}

TodayView todayView(Map d) {
  final card = (d['card'] as Map?) ?? const {};
  final planned = d['planned'] as Map?;
  switch (d['stage']) {
    case 'answered':
      return switch (card['status']) { 'skipped' => TodayView.skipped, 'rest' => TodayView.rest, _ => TodayView.done };
    case 'recover':
      return TodayView.recover;
    case 'how':
      return TodayView.how;
    case 'rest':
      return TodayView.rest;
  }
  if (planned == null) return TodayView.empty;
  if (planned['kind'] == 'rest') return TodayView.rest;
  return planned['done'] == true ? TodayView.how : TodayView.start;
}
