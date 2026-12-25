import 'package:app_pasos/screens/rewind/activity_summary_screen.dart';
import 'package:app_pasos/screens/rewind/rewind_poster.dart';
import 'package:app_pasos/utils/rewind_slides.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Como GET /api/rewind/summary para un mes con dos salidas.
Map<String, dynamic> _summary(int year, int? month) => {
  'period': {
    'kind': month == null ? 'year' : 'month',
    'year': year,
    'month': month,
    'days': month == null ? 365 : 31,
    'label': month == null ? '$year' : 'mes $year',
  },
  'year': year,
  'name': 'Ana Torres',
  'place': 'Lima, Perú',
  'records': const [],
  'timeline': [
    {
      'day': 2,
      'kind': 'run',
      'km': 8.0,
      'sec': 2700,
      'elevation': 30,
      'shape': [
        [0, 0],
        [0.5, 0.5],
        [1, 0],
      ],
    },
    {'day': 30, 'kind': 'run', 'km': 12.5, 'sec': 4000, 'elevation': 60, 'shape': null},
  ],
};

void main() {
  test('línea de tiempo de un mes: días desde el 1 del mes y textos del mes', () {
    final t = RewindTimeline.from(_summary(2026, 3))!;
    expect(t.month, 3);
    expect(t.days, 31);
    expect(t.dayLabel(30), '31.03');
    expect(t.periodTag, 'MAR 2026');
    expect(t.periodTitle, 'MARZO\nEN MOVIMIENTO');
    final y = RewindTimeline.from(_summary(2026, null))!;
    expect(y.month, isNull);
    expect(y.periodTitle, 'AÑO EN\nMOVIMIENTO');
    expect(y.dayLabel(339), '06.12');
  });

  testWidgets('atleta: mes actual, navega entre meses, cambia a año y comparte con su coach', (tester) async {
    final calls = <String>[];
    bool? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: ActivitySummaryScreen(
          title: 'Resumen en video',
          now: DateTime(2026, 3, 15),
          duration: const Duration(seconds: 2),
          load: (kind, year, month) async {
            calls.add('$kind $year ${month ?? '-'}');
            return {'success': true, 'summary': month == 2 ? null : _summary(year, month), 'shareWithCoach': false};
          },
          setSharing: (v) async => saved = v,
        ),
      ),
    );
    await tester.pump();
    expect(calls, ['month 2026 3']);
    expect(find.text('marzo 2026'), findsOneWidget);
    expect(find.byType(RewindPoster), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('MARZO\nEN MOVIMIENTO'), findsOneWidget);
    expect(find.text('Compartir'), findsOneWidget);
    // No hay meses futuros.
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_right)).onPressed, isNull);

    // Febrero sin salidas.
    await tester.tap(find.byTooltip('Anterior'));
    await tester.pumpAndSettle();
    expect(calls.last, 'month 2026 2');
    expect(find.textContaining('Sin salidas con distancia en febrero 2026'), findsOneWidget);

    await tester.tap(find.text('Año'));
    await tester.pumpAndSettle();
    expect(calls.last, 'year 2026 -');
    expect(find.text('AÑO EN\nMOVIMIENTO'), findsOneWidget);
    // 2026 es el primer año: no se puede ir atrás.
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_left)).onPressed, isNull);

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(saved, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('coach: sin permiso ve el aviso; con permiso, el póster sin botón de compartir', (tester) async {
    var shared = false;
    Widget screen() => MaterialApp(
      home: ActivitySummaryScreen(
        title: 'Resumen de Ana',
        forCoach: true,
        athleteName: 'Ana Torres',
        now: DateTime(2026, 3, 15),
        duration: const Duration(seconds: 2),
        load: (kind, year, month) async => shared
            ? {'shared': true, 'summary': _summary(year, month)}
            : {'shared': false, 'summary': null},
      ),
    );
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.text('Ana no comparte su resumen en video.'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);

    shared = true;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.byType(RewindPoster), findsOneWidget);
    expect(find.text('Ver de nuevo'), findsOneWidget);
    expect(find.text('Compartir'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
