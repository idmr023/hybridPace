import 'package:app_pasos/screens/posters/posters_screen.dart';
import 'package:app_pasos/widgets/cover_run_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

Map<String, dynamic> _run(int i, {String status = 'ended', num km = 5}) =>
    {'code': 'RUN$i', 'title': 'Carrera $i', 'status': status, 'totalDistance': km, 'startedAt': '2026-12-10T12:00:00Z'};

void main() {
  testWidgets('Crear afiches filtra fotos y videos', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PostersScreen(showRewind: false)));
    expect(find.text('Portada de una carrera'), findsOneWidget);
    expect(find.text('Resumen del mes o del año'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('posters-video')));
    await tester.pump();
    expect(find.text('Portada de una carrera'), findsNothing);
    expect(find.text('Resumen del mes o del año'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('posters-photo')));
    await tester.pump();
    expect(find.text('Dibujo de una ruta'), findsOneWidget);
    expect(find.text('Resumen del mes o del año'), findsNothing);
  });

  testWidgets('portadas: lista carreras terminadas con distancia y despliega el resto', (tester) async {
    await tester.pumpWidget(_app(CoverRunPicker(
      load: () async => [for (var i = 1; i <= 7; i++) _run(i), _run(8, status: 'active'), _run(9, km: 0)],
    )));
    await tester.pumpAndSettle();
    expect(find.text('Carrera 5'), findsOneWidget);
    expect(find.text('Carrera 6'), findsNothing);
    await tester.tap(find.text('Ver las 7 carreras'));
    await tester.pump();
    expect(find.text('Carrera 7'), findsOneWidget);
    expect(find.text('Carrera 8'), findsNothing);
  });

  testWidgets('portadas: sin carreras invita a correr; con error deja reintentar', (tester) async {
    await tester.pumpWidget(_app(CoverRunPicker(load: () async => [])));
    await tester.pumpAndSettle();
    expect(find.text('Ir a correr'), findsOneWidget);

    var fail = true;
    await tester.pumpWidget(_app(CoverRunPicker(key: UniqueKey(), load: () async => fail ? throw Exception('x') : [_run(1)])));
    await tester.pumpAndSettle();
    fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Carrera 1'), findsOneWidget);
  });
}
