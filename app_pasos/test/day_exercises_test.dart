// El día de técnica: los ejercicios se ven en la tarjeta de hoy (un botón) y en
// la ficha del día, todos y numerados.
import 'package:app_pasos/config/theme.dart';
import 'package:app_pasos/screens/run_features/plan_session_sheet.dart';
import 'package:app_pasos/utils/day_exercises.dart';
import 'package:app_pasos/utils/run_workout_format.dart';
import 'package:app_pasos/widgets/day_exercises.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const names = ['Skipping A', 'Skipping B', 'Talones al glúteo', 'Carioca', 'Multisaltos', 'Zancadas caminando', 'Saltos al cajón', 'Plancha'];
final routine = {
  'id': 'r1',
  'name': 'Técnica jueves',
  'drills': names.length,
  'items': [
    {'title': 'Calentamiento', 'detail': '10 min', 'kind': 'warmup'},
    for (final n in names) {'title': n, 'detail': '3 × 30 m', 'kind': 'drill'},
  ],
};

Future<void> open(WidgetTester tester, void Function(BuildContext) onTap, {double text = 1, Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.themeData,
    builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
    home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => onTap(c), child: const Text('abrir')))),
  ));
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

void main() {
  test('cuántos son y qué dice el botón', () {
    expect(drillsWords([routine]), '8 ejercicios de técnica');
    expect(exercisesButton([routine]), 'Ver los 8 ejercicios');
    expect(exercisesButton([{'name': 'x', 'drills': 1, 'items': []}]), 'Ver el ejercicio');
    expect(exercisesButton([{'name': '6x800', 'drills': 0, 'items': []}]), 'Ver paso a paso');
    expect(routinesIn(null), isEmpty);
    expect(routinesIn([{'name': 'vacía', 'items': []}]), isEmpty);
  });

  test('el detalle no repite el nombre de la rutina ni la lista', () {
    expect(dayNotes('Suave al final · Rutina: Técnica jueves', [routine]), 'Suave al final');
    expect(dayNotes('Rutina: Técnica jueves', [routine]), '');
    expect(dayNotes('Skipping A 3x30 m, skipping B 3x30 m, talones al glúteo 3x30 m, carioca 2x20 m · Rutina: Técnica jueves', [routine]), '');
    expect(dayNotes('Cuida el skipping A', [routine]), 'Cuida el skipping A');
    expect(dayNotes('Rutina: Técnica jueves', const []), 'Rutina: Técnica jueves');
  });

  test('cada sesión del plan encuentra sus rutinas', () {
    final plan = {'runRoutines': [routine, {'id': 'r2', 'name': 'Otra', 'items': []}]};
    expect((withExercises({'runRoutineIds': ['r1']}, plan)['runRoutines'] as List).single, routine);
    expect(withExercises({'title': 'Fondo'}, plan).containsKey('runRoutines'), isFalse);
  });

  test('en la rutina, un ejercicio se ve con su nombre', () {
    final step = RunStep(kind: 'drill', distanceKm: 0.09, note: 'Skipping A · 3 × 30 m (rec 30 s)');
    expect(drillParts(step), ('Skipping A', '3 × 30 m (rec 30 s)'));
    expect(summarizeRunSteps([RunStep(kind: 'warmup', durationMin: 10), step]), '10 min calentamiento · Skipping A');
    expect(drillParts(step, sport: 'swim'), isNull);
    expect(stepKindsFor('run'), contains('drill'));
  });

  testWidgets('la ficha del día muestra los ocho ejercicios', (tester) async {
    final s = {'date': '2027-01-07', 'type': 'technique', 'title': 'Técnica de carrera', 'description': 'Rutina: Técnica jueves', 'distanceKm': 2.1, 'kmEstimated': true, 'runRoutines': [routine]};
    await open(tester, (c) => showPlanSessionSheet(c, s, today: '2027-01-07', icon: '🎯'));
    for (final n in names) {
      expect(find.text(n), findsOneWidget, reason: n);
    }
    expect(find.text('8 EJERCICIOS DE TÉCNICA'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.textContaining('Rutina: Técnica jueves'), findsNothing);
    expect(find.text('Abrir la rutina'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la lista entra en un teléfono angosto con letra grande', (tester) async {
    await open(tester, (c) => showDayExercises(c, [routine, {...routine, 'id': 'r2', 'name': 'Técnica · Día 3 - Viernes'}]), text: 2, size: const Size(320, 640));
    expect(find.text('16 ejercicios de técnica'), findsOneWidget);
    expect(find.text('Técnica jueves'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Abrir Técnica · Día 3 - Viernes'), 300, scrollable: find.byType(Scrollable).last);
    expect(tester.takeException(), isNull);
  });
}
