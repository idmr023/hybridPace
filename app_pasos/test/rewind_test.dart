import 'package:app_pasos/screens/rewind/rewind_poster.dart';
import 'package:app_pasos/screens/rewind/rewind_screen.dart';
import 'package:app_pasos/utils/rewind_slides.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Como el que devuelve el servidor para una cuenta real (dic. 2026).
Map<String, dynamic> _full() => {
  'year': 2026,
  'name': 'Ivan Manrique',
  'totals': {
    'activities': 3,
    'activeDays': 3,
    'km': 37.7,
    'footKm': 37.7,
    'hours': 7.5,
    'elevationM': 0,
    'longestStreak': 1,
  },
  'trip': null,
  'sports': [
    {'sport': 'gym', 'name': 'Gimnasio', 'count': 2, 'km': 0},
    {'sport': 'run', 'name': 'Correr', 'count': 1, 'km': 37.7},
  ],
  'months': [
    for (var i = 1; i <= 12; i++)
      {
        'month': i,
        'name': 'mes$i',
        'count': i == 12 ? 3 : 0,
        'km': i == 12 ? 37.7 : 0,
      },
  ],
  'bestMonth': {'month': 12, 'name': 'diciembre', 'count': 3, 'km': 37.7},
  'when': {'weekday': 'domingo', 'moment': 'noche', 'earliest': null},
  'runs': {
    'count': 1,
    'longest': {'km': 37.7, 'date': '2026-12-06', 'code': '9SMMPH'},
    'fastestPace': 11.4,
  },
  'gym': {
    'workouts': 2,
    'volumeKg': 5640,
    'cars': 4.7,
    'topExercise': {'name': 'Jalón al pecho', 'sessions': 2},
    'heaviest': {'name': 'Jalón al pecho', 'kg': 21.5},
  },
  'steps': {
    'total': 45971,
    'bestDay': {'date': '2026-07-11', 'steps': 24000},
  },
  'records': [
    {'distance': 5000, 'seconds': 1440, 'achievedAt': '2026-03-08'},
  ],
  'cheers': {'total': 8, 'fans': 2},
  'clubs': [],
  'persona': {
    'id': 'starter',
    'title': 'En marcha',
    'text': 'Este año arrancaste.',
  },
};

/// [_full] con salidas en la línea de tiempo (abre con el póster animado).
Map<String, dynamic> _withTimeline() => {
  ..._full(),
  'place': 'Lima, Perú',
  'timeline': [
    {
      'day': 0,
      'kind': 'run',
      'km': 5.0,
      'sec': 1800,
      'elevation': 20,
      'shape': [
        [0, 0],
        [1, 0],
        [1, 1],
      ],
    },
    {
      'day': 59,
      'kind': 'ride',
      'km': 20.0,
      'sec': 3600,
      'elevation': 100,
      'shape': null,
    },
    {
      'day': 339,
      'kind': 'run',
      'km': 37.7,
      'sec': 25740,
      'elevation': 511,
      'shape': [
        [-1, 0],
        [0, 1],
        [1, 0],
        [0, -1],
      ],
    },
  ],
};

void main() {
  test('formatos: miles con punto, ritmo, tiempo y fecha', () {
    expect(rewindNumber(45971), '45.971');
    expect(rewindNumber(37.7, decimals: 1), '37,7');
    expect(rewindNumber(1234567.25, decimals: 1), '1.234.567,3');
    expect(rewindPace(11.4), '11:24');
    expect(rewindPace(4.999), '5:00');
    expect(rewindTime(1440), '24:00');
    expect(rewindTime(6330), '1:45:30');
    expect(rewindDate('2026-12-06'), '6 de diciembre');
    expect(rewindDate(null), '');
  });

  test(
    'historias: todas las que tienen datos, en orden, y terminan en el resumen',
    () {
      final s = rewindSlides(_full());
      expect(s.map((x) => x.kind), [
        RewindSlideKind.intro,
        RewindSlideKind.days,
        RewindSlideKind.distance,
        RewindSlideKind.sports,
        RewindSlideKind.runs,
        RewindSlideKind.months,
        RewindSlideKind.when,
        RewindSlideKind.gym,
        RewindSlideKind.steps,
        RewindSlideKind.records,
        RewindSlideKind.cheers,
        RewindSlideKind.persona,
        RewindSlideKind.summary,
      ]);
      expect(s.first.title, 'Ivan, así fue tu año');
      final gym = s.firstWhere((x) => x.kind == RewindSlideKind.gym);
      expect((gym.value, gym.unit), (5.64, 'toneladas'));
      expect(gym.title, 'Levantaste el peso de 4,7 autos.');
      expect(s.firstWhere((x) => x.kind == RewindSlideKind.runs).lines, [
        '1 carrera en el año.',
        'Tu mejor ritmo: 11:24 min/km.',
      ]);
      expect(s.firstWhere((x) => x.kind == RewindSlideKind.records).lines, [
        '5K · 24:00',
      ]);
      expect(
        s.firstWhere((x) => x.kind == RewindSlideKind.months).title,
        'Diciembre',
      );
    },
  );

  test('solo pasos: sin historias de km, carreras ni gimnasio', () {
    final s = rewindSlides({
      'year': 2026,
      'name': 'Ana',
      'totals': {
        'activities': 0,
        'activeDays': 0,
        'km': 0,
        'hours': 0,
        'longestStreak': 0,
      },
      'sports': [],
      'months': [],
      'bestMonth': null,
      'when': {'weekday': null},
      'steps': {'total': 35028, 'bestDay': null},
      'records': [],
      'persona': {'title': 'En marcha', 'text': '…'},
    });
    expect(s.map((x) => x.kind), [
      RewindSlideKind.intro,
      RewindSlideKind.steps,
      RewindSlideKind.persona,
      RewindSlideKind.summary,
    ]);
  });

  // El avance automático nunca «se asienta»: se espera un tiempo fijo, no pumpAndSettle.
  testWidgets(
    'pantalla: tocar avanza, la izquierda vuelve y termina en la tarjeta para compartir',
    (tester) async {
      await tester.pumpWidget(MaterialApp(home: RewindScreen(rewind: _full())));
      expect(find.text('HYBRIDPACE REWIND'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);

      final size = tester.getSize(find.byType(Scaffold));
      await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('DÍAS EN MOVIMIENTO'), findsOneWidget);

      await tester.tapAt(Offset(size.width * 0.1, size.height / 2));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('HYBRIDPACE REWIND'), findsOneWidget);

      for (var i = 0; i < 12; i++) {
        await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('Compartir'), findsOneWidget);
      expect(find.byType(RewindShareCard), findsOneWidget);
      expect(find.text('En marcha'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('pantalla: avanza sola', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RewindScreen(
          rewind: _full(),
          slideDuration: const Duration(seconds: 2),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('DÍAS EN MOVIMIENTO'), findsOneWidget);
  });

  testWidgets(
    'pantalla chica (320 px, letra grande): ninguna historia desborda',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.3),
          ),
          child: MaterialApp(home: RewindScreen(rewind: _full())),
        ),
      );
      for (var i = 0; i < 13; i++) {
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'historia $i');
        await tester.tapAt(const Offset(300, 320));
      }
    },
  );

  test(
    'línea de tiempo: totales acumulados, mejor marca, iniciales y etiquetas',
    () {
      final t = RewindTimeline.from(_withTimeline())!;
      expect(t.outings.length, 3);
      expect(t.outings[1].shape, isEmpty);
      expect(t.kmUpTo, [5.0, 25.0, 62.7]);
      expect(t.secondsUpTo.last, 31140);
      expect(t.elevationUpTo.last, 631);
      expect(t.best, ('MEJOR 5K', '24:00'));
      expect(t.initials, 'IM');
      expect(t.maxKm, 37.7);
      expect(rewindDayLabel(2026, 59), '01.03');
      expect(rewindDayLabel(2026, 339), '06.12');
      expect(rewindSportTag('ride'), 'BICI');
      expect(rewindHours(344460), '95 h 41 min');
      expect(RewindTimeline.from(_full()), isNull);
    },
  );

  test('póster: primera historia (4 veces más larga) solo si hay salidas', () {
    final slides = rewindSlides(_withTimeline());
    expect(slides.first.kind, RewindSlideKind.poster);
    expect(slides.first.length, 4);
    expect(slides.any((s) => s.kind == RewindSlideKind.intro), isFalse);
    expect(rewindSlides(_full()).first.kind, RewindSlideKind.intro);
  });

  test('póster: fases de la animación', () {
    expect(RewindPosterPhase.at(0).shownCount(3), 0);
    expect(RewindPosterPhase.at(0.37).shownCount(3), 2);
    expect(RewindPosterPhase.at(0.72).shownCount(3), 3);
    expect(RewindPosterPhase.at(0.78).lit, 1);
    expect(RewindPosterPhase.at(0.5).card, 0);
    expect(RewindPosterPhase.at(1).card, 1);
    expect(RewindPosterPhase.still.shownCount(3), 3);
  });

  test('póster: varias rutas se trazan a la vez y los totales suben sin saltos', () {
    // Con muchas salidas, a mitad del armado hay varias dibujándose a la vez.
    const n = 120;
    final mid = RewindPosterPhase.at(0.3);
    final drawing = [for (var i = 0; i < n; i++) mid.drawn(i, n)].where((f) => f > 0 && f < 1).length;
    expect(drawing, greaterThanOrEqualTo(4));
    // El trazo avanza continuo, no de golpe.
    final a = RewindPosterPhase.at(0.300).drawn(40, n);
    final b = RewindPosterPhase.at(0.302).drawn(40, n);
    expect(b, greaterThanOrEqualTo(a));
    expect(b - a, lessThan(0.2));

    final t = RewindTimeline.from(_withTimeline())!;
    var last = -1.0;
    for (var p = 0.0; p <= 0.72; p += 0.01) {
      final km = RewindPosterPhase.at(p).totals(t).km;
      expect(km, greaterThanOrEqualTo(last));
      last = km;
    }
    expect(RewindPosterPhase.at(0.75).totals(t).km, closeTo(62.7, 1e-9));
    expect(RewindPosterPhase.still.totals(t).seconds, 31140);
  });

  testWidgets(
    'pantalla con salidas: abre con el póster, cuenta y comparte el póster terminado',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: RewindScreen(rewind: _withTimeline())),
      );
      expect(find.byType(RewindPoster), findsOneWidget);
      expect(find.text('AÑO EN\nMOVIMIENTO'), findsOneWidget);
      // A mitad del póster ya salieron salidas y los contadores subieron
      // (suben a la par que se dibuja cada ruta).
      await tester.pump(const Duration(seconds: 9));
      final km = RewindPosterPhase.at(9 / 24).totals(RewindTimeline.from(_withTimeline())!).km;
      expect(km, greaterThan(5));
      expect(km, lessThan(62.7));
      expect(find.text('${rewindNumber(km, decimals: 1)} KM'), findsOneWidget);
      // Al final, la cifra de kilómetros.
      await tester.pump(const Duration(seconds: 14));
      expect(find.text('KILÓMETROS'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final size = tester.getSize(find.byType(Scaffold));
      for (var i = 0; i < 14; i++) {
        await tester.tapAt(Offset(size.width * 0.8, size.height / 2));
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('Compartir'), findsOneWidget);
      expect(find.byType(RewindShareCard), findsNothing);
      expect(find.byType(RewindPoster), findsOneWidget);
      expect(find.text('62,7 KM'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // En el teléfono se ofrece compartir el video, además de la imagen.
      await tester.tap(find.text('Compartir'));
      await tester.pumpAndSettle();
      expect(find.text('Compartir video'), findsOneWidget);
      expect(find.text('Guardar video en la galería'), findsOneWidget);
      expect(find.text('Compartir imagen'), findsOneWidget);
    },
  );

  testWidgets('póster en pantalla chica con letra grande: no desborda', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 568),
          textScaler: TextScaler.linear(1.3),
        ),
        child: MaterialApp(home: RewindScreen(rewind: _withTimeline())),
      ),
    );
    for (final s in [1, 8, 10, 4]) {
      await tester.pump(Duration(seconds: s));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('entrada: fuera de temporada o sin actividad no se muestra', (
    tester,
  ) async {
    for (final d in [
      {'available': false, 'year': null, 'rewind': null},
      {'available': true, 'year': 2026, 'rewind': null},
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RewindEntry(key: UniqueKey(), load: () async => d),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Rewind'), findsNothing);
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RewindEntry(
            load:
                () async => {
                  'available': true,
                  'year': 2026,
                  'rewind': _full(),
                },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tu Rewind 2026'), findsOneWidget);
    await tester.tap(find.text('Tu Rewind 2026'));
    await tester.pumpAndSettle();
    expect(find.byType(RewindScreen), findsOneWidget);
  });
}
