/// Lo que La Expedición dice en una línea, y con quién se compite. Puro y con
/// pruebas: lo usan Hoy (SummitHero) y la pantalla de la montaña.
library;

import 'dart:math' as math;

import '../models/summit.dart';

/// "6768" → "6.768"
String summitMeters(int m) {
  final s = m.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return buf.toString();
}

/// Con quién se compite: con los amigos o con gente del mismo nivel.
enum Rivals { friends, level }

/// Los que elegí, o lo que haya: con menos de dos amigos salen los de mi nivel,
/// para que nadie suba en una montaña vacía.
Rivals rivalsShown(SummitState s, Rivals? chosen) {
  final friends = s.friends.length, level = s.level.length;
  if (chosen == Rivals.friends && friends > 1 || level < 2) return Rivals.friends;
  if (chosen == Rivals.level) return Rivals.level;
  return friends > 2 ? Rivals.friends : Rivals.level;
}

List<SummitClimber> crewOf(SummitState s, Rivals? chosen) => rivalsShown(s, chosen) == Rivals.friends ? s.friends : s.level;

/// Los que caben en la montaña sin taparse: yo, los tres primeros y los que
/// tengo más cerca.
List<SummitClimber> onMountain(List<SummitClimber> crew, {int max = 12}) {
  if (crew.length <= max) return crew;
  final me = math.max(0, crew.indexWhere((c) => c.isMe));
  final order = [for (var i = 0; i < crew.length; i++) i]..sort((a, b) {
      int far(int i) => i == me ? -2 : (i < 3 ? -1 : (i - me).abs());
      return far(a) != far(b) ? far(a).compareTo(far(b)) : a.compareTo(b);
    });
  final keep = order.take(max).toSet();
  return [for (final (i, c) in crew.indexed) if (keep.contains(i)) c];
}

/// «2.º de 6», o vacío si no hay con quién compararse.
String placeWords(List<SummitClimber> crew) {
  final i = crew.indexWhere((c) => c.isMe);
  return i < 0 || crew.length < 2 ? '' : '${i + 1}.º de ${crew.length}';
}

String daysLeftWords(int days) => days <= 1 ? 'Último día' : 'Quedan $days días';

/// Para volver a moverse después de unos días. Cambia cada día.
const _comeback = [
  'La montaña te espera. Un entreno hoy y vuelves a subir.',
  'Hoy es un buen día para volver. Cada paso te sube.',
  'Lo que ya subiste lo hiciste tú. ¿Vamos por un poco más?',
];

/// Lo más importante ahora mismo, en una o dos frases. [gained] son los metros
/// que subí desde la última vez que miré. **Siempre anima**: dice qué se gana y
/// qué hacer, nunca qué se pierde (eso se explica en «¿Cómo funciona?»).
String summitLine(SummitState? s, List<SummitClimber> crew, {int gained = 0}) {
  final me = s?.me;
  if (s == null || me == null) return 'Entrena y sube la montaña de la semana.';
  if (s.lastWeek != null) return 'Tienes un premio por cobrar de la semana pasada.';
  if (s.canClaim) return '¡Llegaste a la cima! Planta tu bandera.';
  final gate = s.gate;
  if (gate != null) {
    return gate.waitingM > 0
        ? 'Parada: ${gate.title}. Pásala y subes ${summitMeters(gate.waitingM)} m de golpe.'
        : 'Parada: ${gate.title}. Pásala para seguir subiendo.';
  }
  if (me.summited) return s.next == null ? 'Tu bandera está en la cima.' : 'Tu bandera está en la cima. El lunes: ${s.next!.expedition}.';
  final place = placeWords(crew);
  if (gained >= 10) return 'Subiste ${summitMeters(gained)} m.${place.isEmpty ? '' : ' Vas $place.'}';
  if (me.frac <= 0) return 'Tu aventura empieza hoy: con un entreno ya estás subiendo.';
  if (me.fatigued) {
    final camp = s.mountain.zones.any((z) => (z.from - me.frac).abs() < 0.001);
    return camp ? 'Tu campamento te guarda el sitio. Un entreno hoy y sigues subiendo.' : _comeback[s.daysLeft % _comeback.length];
  }
  if (me.suffering) {
    final gear = s.gear.where((g) => g.neededNow).firstOrNull;
    return 'Con ${gear?.name.toLowerCase() ?? 'tu equipo'} subes el doble en este tramo. Mira tu mochila.';
  }
  if (s.todayFilled >= 1) return '¡Gran día! Ya subiste todo lo de hoy. Mañana, otro tramo.';
  final i = crew.indexWhere((c) => c.isMe);
  if (i > 0) {
    final next = crew[i - 1];
    final name = next.name.split(' ').first;
    final gap = next.altitudeM - me.altitudeM;
    return gap > 0 ? 'Vas $place. Sube ${summitMeters(gap)} m y alcanzas a $name.' : 'Vas $place, al lado de $name. Un entreno y pasas al frente.';
  }
  final left = 'La cima está a ${summitMeters(s.mountain.summitM - me.altitudeM)} m.';
  return crew.length > 1 ? 'Vas primero. $left' : 'Ya subiste el ${(me.frac * 100).floor()} %. $left';
}

/// Cuánto sube lo que toca hoy, en puntos de la montaña (ver DAY_POINTS en
/// backend/utils/summit.js): los km, el gimnasio y cumplir el plan.
int plannedPoints(Map planned, {bool gymDone = false}) {
  final km = (planned['km'] as num?)?.toDouble() ?? 0;
  final gym = !gymDone && (planned['kind'] == 'gym' || '${planned['gym'] ?? ''}'.trim().isNotEmpty);
  final points = (planned['kind'] == 'run' ? km * 20 : 0) + (gym ? 50 : 0);
  return points <= 0 ? 0 : (points + 20).round();
}

/// «Hacerlo te sube unos 850 m», o null si hoy no mueve la montaña.
String? climbPromise(SummitState? s, Map planned, {bool gymDone = false}) {
  if (s == null || s.gate != null) return null;
  final m = s.gainFor(plannedPoints(planned, gymDone: gymDone));
  final round = m >= 100 ? (m / 50).round() * 50 : (m / 10).round() * 10;
  return round < 10 ? null : '${planned['kind'] != 'gym' && !gymDone && '${planned['gym'] ?? ''}'.trim().isNotEmpty ? 'Hacer los dos' : 'Hacerlo'} te sube unos ${summitMeters(round)} m.';
}
