/// Historias del Rewind («Tu Rewind 2026»): arma la lista de historias a
/// partir de `GET /api/rewind`. Lógica pura (sin widgets) para poder
/// probarla; la pantalla está en `lib/screens/rewind/rewind_screen.dart`.
///
/// Solo salen las historias con datos: quien no corrió no ve la de carreras.
library;

enum RewindSlideKind {
  poster,
  intro,
  days,
  distance,
  sports,
  runs,
  months,
  when,
  streak,
  gym,
  steps,
  records,
  cheers,
  persona,
  summary,
}

class RewindSlide {
  final RewindSlideKind kind;

  /// Texto pequeño de arriba (en mono).
  final String kicker;

  /// Dato grande (se anima contando desde 0 si es número).
  final num? value;

  /// Decimales con que se muestra [value].
  final int decimals;

  /// Unidad junto al dato grande.
  final String unit;

  /// Frase principal.
  final String title;

  /// Líneas de detalle.
  final List<String> lines;

  /// Barras (meses o deportes): etiqueta → valor.
  final List<(String, double)> bars;

  /// Cuántas veces la duración normal dura esta historia (el póster, más).
  final int length;

  const RewindSlide({
    required this.kind,
    required this.kicker,
    this.value,
    this.decimals = 0,
    this.unit = '',
    this.title = '',
    this.lines = const [],
    this.bars = const [],
    this.length = 1,
  });
}

/// Una salida del año en el póster animado (`timeline` del Rewind).
class RewindOuting {
  /// Día del año: 0 = 1 de enero.
  final int day;
  final String kind;
  final double km;
  final int seconds;
  final int elevation;

  /// Forma del recorrido en el círculo de radio 1 (norte arriba = y positiva),
  /// o vacía si no tiene GPS.
  final List<(double, double)> shape;

  const RewindOuting({
    required this.day,
    required this.kind,
    required this.km,
    required this.seconds,
    required this.elevation,
    this.shape = const [],
  });
}

/// Datos del póster «año en movimiento»: las salidas en orden y los totales
/// acumulados salida a salida (los contadores suben mientras se dibuja).
class RewindTimeline {
  final int year;
  final String name;
  final String place;
  final List<RewindOuting> outings;

  /// Totales hasta la salida i incluida.
  final List<double> kmUpTo;
  final List<int> secondsUpTo;
  final List<int> elevationUpTo;

  /// Mejor marca del año para la cabecera: («MEJOR 5K», «21:40»), o null.
  final (String, String)? best;

  /// Resumen de un mes (1–12) en vez del año (`period` de
  /// `GET /api/rewind/summary`); null = el año entero.
  final int? month;

  /// Días del período: el anillo del póster da una vuelta en ellos y
  /// [RewindOuting.day] se cuenta desde su primer día.
  final int days;

  RewindTimeline._(
    this.year,
    this.name,
    this.place,
    this.outings,
    this.best, {
    this.month,
    int? days,
  }) : days =
           days ?? DateTime.utc(year + 1).difference(DateTime.utc(year)).inDays,
       kmUpTo = _cumulative(outings.map((o) => o.km)),
       secondsUpTo =
           _cumulative(
             outings.map((o) => o.seconds.toDouble()),
           ).map((v) => v.round()).toList(),
       elevationUpTo =
           _cumulative(
             outings.map((o) => o.elevation.toDouble()),
           ).map((v) => v.round()).toList();

  static List<double> _cumulative(Iterable<double> values) {
    var sum = 0.0;
    return [for (final v in values) sum += v];
  }

  /// Del campo `rewind` de la API; null si no hay salidas con distancia.
  static RewindTimeline? from(Map<String, dynamic> r) {
    final raw = r['timeline'];
    if (raw is! List || raw.isEmpty) return null;
    final outings = <RewindOuting>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final shape = <(double, double)>[];
      final rawShape = item['shape'];
      if (rawShape is List) {
        for (final p in rawShape) {
          if (p is List && p.length >= 2 && p[0] is num && p[1] is num) {
            shape.add(((p[0] as num).toDouble(), (p[1] as num).toDouble()));
          }
        }
      }
      outings.add(
        RewindOuting(
          day: ((item['day'] as num?) ?? 0).toInt().clamp(0, 365),
          kind: (item['kind'] ?? 'run').toString(),
          km: ((item['km'] as num?) ?? 0).toDouble(),
          seconds: ((item['sec'] as num?) ?? 0).toInt(),
          elevation: ((item['elevation'] as num?) ?? 0).toInt(),
          shape: shape.length >= 2 ? shape : const [],
        ),
      );
    }
    if (outings.isEmpty) return null;
    final records = [
      for (final x in (r['records'] as List? ?? const []))
        if (x is Map) x,
    ];
    Map? record;
    for (final d in const [5000, 10000, 21097, 42195, 1000]) {
      record = records.where((x) => x['distance'] == d).firstOrNull;
      if (record != null) break;
    }
    final period = r['period'];
    final month =
        period is Map && period['kind'] == 'month'
            ? (period['month'] as num?)?.toInt()
            : null;
    final periodDays = period is Map ? (period['days'] as num?)?.toInt() : null;
    return RewindTimeline._(
      (r['year'] as num?)?.toInt() ?? DateTime.now().year,
      (r['name'] ?? '').toString().trim(),
      (r['place'] ?? '').toString().trim(),
      outings,
      record == null
          ? null
          : (
            'MEJOR ${(_recordNames[record['distance']] ?? '${record['distance']} m').toUpperCase()}',
            rewindTime(record['seconds'] as num),
          ),
      month: month != null && month >= 1 && month <= 12 ? month : null,
      days: periodDays != null && periodDays > 0 ? periodDays : null,
    );
  }

  /// Iniciales para el sello de la cabecera: «Ivan Manrique» → «IM».
  String get initials {
    final words =
        name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return 'HP';
    final letters =
        words.length == 1
            ? words.first.substring(0, words.first.length.clamp(1, 2))
            : '${words[0][0]}${words[1][0]}';
    return letters.toUpperCase();
  }

  double get maxKm => outings.fold(0, (m, o) => o.km > m ? o.km : m);

  /// Fecha de una salida («06.12»): [day] se cuenta desde el inicio del período.
  String dayLabel(int day) => rewindDayLabel(year, day, month: month ?? 1);

  /// «2026» o, en un resumen de mes, «DIC 2026».
  String get periodTag =>
      month == null ? '$year' : '${rewindMonthsShort[month! - 1]} $year';

  /// Texto junto al año grande del póster.
  String get periodTitle =>
      month == null
          ? 'AÑO EN\nMOVIMIENTO'
          : '${rewindMonthsLong[month! - 1]}\nEN MOVIMIENTO';
}

const rewindMonthsShort = [
  'ENE',
  'FEB',
  'MAR',
  'ABR',
  'MAY',
  'JUN',
  'JUL',
  'AGO',
  'SEP',
  'OCT',
  'NOV',
  'DIC',
];
const rewindMonthsLong = [
  'ENERO',
  'FEBRERO',
  'MARZO',
  'ABRIL',
  'MAYO',
  'JUNIO',
  'JULIO',
  'AGOSTO',
  'SEPTIEMBRE',
  'OCTUBRE',
  'NOVIEMBRE',
  'DICIEMBRE',
];

/// Deporte de una salida en la línea del póster.
String rewindSportTag(String kind) => switch (kind) {
  'trail' => 'TRAIL',
  'ride' => 'BICI',
  'swim' => 'NADO',
  'walk' => 'CAMINATA',
  'hike' => 'MONTAÑA',
  _ => 'CORRER',
};

/// Día del año [day] (0 = 1 de enero) de [year] → «10.03».
String rewindDayLabel(int year, int day, {int month = 1}) {
  final d = DateTime.utc(year, month, 1).add(Duration(days: day));
  return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}';
}

/// Horas y minutos: 344460 s → «95 h 41 min».
String rewindHours(int seconds) =>
    '${rewindNumber(seconds ~/ 3600)} h ${((seconds % 3600) ~/ 60).toString().padLeft(2, '0')} min';

/// Número con separador de miles con punto (es-PE): 45971 → 45.971.
String rewindNumber(num n, {int decimals = 0}) {
  final fixed = n.toStringAsFixed(decimals);
  final parts = fixed.split('.');
  final intPart = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return parts.length > 1 ? '$intPart,${parts[1]}' : intPart;
}

/// Ritmo en min/km → «5:24».
String rewindPace(num minPerKm) {
  var min = minPerKm.floor();
  var sec = ((minPerKm - min) * 60).round();
  if (sec == 60) {
    min += 1;
    sec = 0;
  }
  return '$min:${sec.toString().padLeft(2, '0')}';
}

/// Segundos → «24:00» o «1:45:30».
String rewindTime(num seconds) {
  final s = seconds.round();
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final ss = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

const _recordNames = {
  1000: '1K',
  5000: '5K',
  10000: '10K',
  21097: 'Media maratón',
  42195: 'Maratón',
};

String _plural(num n, String one, String many) =>
    n == 1 ? '1 $one' : '${rewindNumber(n)} $many';

/// Fecha «2026-12-06» → «6 de diciembre».
String rewindDate(String? iso) {
  const months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  final d = iso == null ? null : DateTime.tryParse(iso);
  return d == null ? '' : '${d.day} de ${months[d.month - 1]}';
}

/// Historias del Rewind [r] (el campo `rewind` de la respuesta).
List<RewindSlide> rewindSlides(Map<String, dynamic> r) {
  final year = r['year'];
  final name = (r['name'] ?? '').toString().trim().split(RegExp(r'\s+')).first;
  final t = Map<String, dynamic>.from(r['totals'] as Map? ?? const {});
  final activities = (t['activities'] as num?) ?? 0;
  final activeDays = (t['activeDays'] as num?) ?? 0;
  final km = (t['km'] as num?) ?? 0;
  final hours = (t['hours'] as num?) ?? 0;
  final elevation = (t['elevationM'] as num?) ?? 0;
  final streak = (t['longestStreak'] as num?) ?? 0;
  // Con salidas, el Rewind abre con el póster animado; si no, con el año.
  final poster = RewindTimeline.from(r) != null;
  final slides = <RewindSlide>[
    if (poster)
      RewindSlide(
        kind: RewindSlideKind.poster,
        kicker: 'REWIND $year',
        length: 4,
      )
    else
      RewindSlide(
        kind: RewindSlideKind.intro,
        kicker: 'HYBRIDPACE REWIND',
        value: year as num?,
        title: name.isEmpty ? 'Así fue tu año' : '$name, así fue tu año',
        lines: const ['Toca para avanzar'],
      ),
  ];

  if (activities > 0) {
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.days,
        kicker: 'DÍAS EN MOVIMIENTO',
        value: activeDays,
        unit: activeDays == 1 ? 'día' : 'días',
        title: 'Saliste a moverte ${_plural(activities, 'vez', 'veces')}.',
        lines: [
          if (hours > 0)
            '${rewindNumber(hours, decimals: hours < 10 ? 1 : 0)} horas entrenando en total.',
        ],
      ),
    );
  }

  if (km > 0) {
    final trip = r['trip'] as Map?;
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.distance,
        kicker: 'KILÓMETROS',
        value: km,
        decimals: km < 100 ? 1 : 0,
        unit: 'km',
        title:
            trip == null
                ? 'Cada uno de ellos cuenta.'
                : (trip['times'] as num) >= 2
                ? 'Es como ir de ${trip['label']} ${rewindNumber(trip['times'] as num, decimals: 1)} veces.'
                : 'Es como ir de ${trip['label']}.',
        lines: [
          if (elevation > 0)
            '${rewindNumber(elevation)} m de subida acumulada.',
        ],
      ),
    );
  }

  final sports = [
    for (final s in (r['sports'] as List? ?? const []))
      Map<String, dynamic>.from(s as Map),
  ];
  if (sports.length > 1) {
    final top = sports.first;
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.sports,
        kicker: 'TUS DEPORTES',
        value: sports.length,
        unit: 'deportes',
        title:
            '${top['name']} fue lo tuyo: ${_plural(top['count'] as num, 'sesión', 'sesiones')}.',
        bars: [
          for (final s in sports.take(5))
            (s['name'].toString(), (s['count'] as num).toDouble()),
        ],
      ),
    );
  }

  final runs = r['runs'] as Map?;
  if (runs != null) {
    final longest = runs['longest'] as Map?;
    final pace = runs['fastestPace'] as num?;
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.runs,
        kicker: 'TU CARRERA MÁS LARGA',
        value: (longest?['km'] as num?) ?? 0,
        decimals: 1,
        unit: 'km',
        title:
            longest == null
                ? ''
                : 'El ${rewindDate(longest['date']?.toString())}.',
        lines: [
          '${_plural(runs['count'] as num, 'carrera', 'carreras')} en el año.',
          if (pace != null) 'Tu mejor ritmo: ${rewindPace(pace)} min/km.',
        ],
      ),
    );
  }

  final months = [
    for (final m in (r['months'] as List? ?? const []))
      Map<String, dynamic>.from(m as Map),
  ];
  final best = r['bestMonth'] as Map?;
  if (best != null && months.length == 12) {
    const short = ['E', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.months,
        kicker: 'TU MEJOR MES',
        title:
            '${best['name'].toString()[0].toUpperCase()}${best['name'].toString().substring(1)}',
        lines: [
          '${_plural(best['count'] as num, 'actividad', 'actividades')}${(best['km'] as num) > 0 ? ' y ${rewindNumber(best['km'] as num, decimals: 1)} km' : ''}.',
        ],
        bars: [
          for (var i = 0; i < 12; i++)
            (short[i], (months[i]['count'] as num).toDouble()),
        ],
      ),
    );
  }

  final when = r['when'] as Map?;
  if (when?['weekday'] != null) {
    final moment = when!['moment']?.toString() ?? '';
    final earliest = when['earliest']?.toString();
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.when,
        kicker: 'CUÁNDO ENTRENAS',
        title: 'Los ${when['weekday']}s por la $moment.',
        lines: [
          if (earliest != null) 'Tu salida más temprana: $earliest.',
          switch (moment) {
            'mañana' => 'El día empieza contigo.',
            'tarde' => 'Las tardes son tuyas.',
            _ => 'La noche también se entrena.',
          },
        ],
      ),
    );
  }

  if (streak >= 2) {
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.streak,
        kicker: 'TU MEJOR RACHA',
        value: streak,
        unit: 'días seguidos',
        title: 'Sin parar.',
        lines: const ['La constancia le gana al talento.'],
      ),
    );
  }

  final gym = r['gym'] as Map?;
  if (gym != null) {
    final volume = (gym['volumeKg'] as num?) ?? 0;
    final cars = (gym['cars'] as num?) ?? 0;
    final top = gym['topExercise'] as Map?;
    final heaviest = gym['heaviest'] as Map?;
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.gym,
        kicker: 'GIMNASIO',
        value: volume >= 1000 ? volume / 1000 : volume,
        decimals: volume >= 1000 ? 1 : 0,
        unit: volume >= 1000 ? 'toneladas' : 'kg',
        title:
            cars >= 1
                ? 'Levantaste el peso de ${rewindNumber(cars, decimals: cars < 10 ? 1 : 0)} autos.'
                : 'Levantados en ${_plural(gym['workouts'] as num, 'entreno', 'entrenos')}.',
        lines: [
          if (cars >= 1)
            '${_plural(gym['workouts'] as num, 'entreno', 'entrenos')}.',
          if (top != null) 'Tu ejercicio del año: ${top['name']}.',
          if (heaviest != null)
            'Lo más pesado: ${rewindNumber(heaviest['kg'] as num, decimals: (heaviest['kg'] as num) % 1 == 0 ? 0 : 1)} kg en ${heaviest['name']}.',
        ],
      ),
    );
  }

  final steps = r['steps'] as Map?;
  if (steps != null) {
    final bestDay = steps['bestDay'] as Map?;
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.steps,
        kicker: 'PASOS',
        value: steps['total'] as num,
        unit: 'pasos',
        title: 'Paso a paso.',
        lines: [
          if (bestDay != null)
            'Tu mejor día: ${rewindNumber(bestDay['steps'] as num)} pasos el ${rewindDate(bestDay['date']?.toString())}.',
        ],
      ),
    );
  }

  final records = [
    for (final x in (r['records'] as List? ?? const []))
      Map<String, dynamic>.from(x as Map),
  ];
  if (records.isNotEmpty) {
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.records,
        kicker: 'RÉCORDS DEL AÑO',
        value: records.length,
        unit: records.length == 1 ? 'récord' : 'récords',
        title: 'Más rápido que nunca.',
        lines: [
          for (final x in records)
            '${_recordNames[x['distance']] ?? '${x['distance']} m'} · ${rewindTime(x['seconds'] as num)}',
        ],
      ),
    );
  }

  final cheers = r['cheers'] as Map?;
  if (cheers != null) {
    final fans = (cheers['fans'] as num?) ?? 0;
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.cheers,
        kicker: 'TU PÚBLICO',
        value: cheers['total'] as num,
        unit: 'ánimos',
        title: 'Nunca corriste solo.',
        lines: [
          if (fans > 0)
            '${_plural(fans, 'persona te siguió', 'personas te siguieron')} en vivo.',
        ],
      ),
    );
  }

  final persona = r['persona'] as Map?;
  if (persona != null) {
    slides.add(
      RewindSlide(
        kind: RewindSlideKind.persona,
        kicker: 'TU TIPO DE ATLETA',
        title: persona['title'].toString(),
        lines: [persona['text'].toString()],
      ),
    );
  }

  slides.add(
    RewindSlide(
      kind: RewindSlideKind.summary,
      kicker: 'REWIND $year',
      title: 'Gracias por moverte con HybridPace.',
    ),
  );
  return slides;
}
