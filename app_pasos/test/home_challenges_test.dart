import 'package:app_pasos/models/routine.dart';
import 'package:app_pasos/services/arena_api.dart';
import 'package:app_pasos/utils/routine_order.dart';
import 'package:app_pasos/widgets/home_challenges.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends ArenaApi {
  final List<Map<String, dynamic>> active;
  const _Api(this.active);
  @override
  Future<Map<String, dynamic>> list() async => {'active': active, 'invites': [], 'finished': []};
  @override
  Future<Map<String, dynamic>> types() async => {
        'types': [
          {'key': 'pushups', 'label': 'Flexiones', 'emoji': '💪'},
          {'key': 'km', 'label': 'Kilómetros', 'emoji': '🏃'},
        ],
        'durations': [1, 3, 7],
      };
}

Routine _r(String name, {bool warmup = false}) => Routine(id: name, name: name, exercises: const [], isWarmup: warmup);

void main() {
  testWidgets('Retos: tus retos activos de cualquier tipo y los que puedes elegir', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          HomeChallenges(api: const _Api([
            {'id': 'a1', 'emoji': '💪', 'title': 'Flexiones · 7 días', 'myRank': 1, 'participants': 3, 'myTotal': 120, 'unit': 'flexiones'},
          ])),
        ]),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('RETOS'), findsOneWidget);
    expect(find.text('RETOS DE PASOS'), findsNothing);
    expect(find.text('💪 Flexiones · 7 días'), findsOneWidget);
    expect(find.text('Vas 1.º de 3 · 120 flexiones'), findsOneWidget);
    expect(find.text('Kilómetros'), findsOneWidget);
    expect(find.text('Pasos con apuesta'), findsOneWidget);
    expect(find.text('Pruebas personales'), findsOneWidget);
  });

  testWidgets('sin retos invita a elegir uno', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: HomeChallenges(api: _Api([])))));
    await t.pumpAndSettle();
    expect(find.text('Elige un reto y reta a tus amigos'), findsOneWidget);
    expect(find.text('Flexiones'), findsOneWidget);
  });

  test('rutinas en el orden de la semana y la de hoy', () {
    final list = [_r('Día 3 - Viernes - Pierna'), _r('Calentamiento', warmup: true), _r('Día 1 - Lunes - Empuje'), _r('Abdomen'), _r('Día 2 - Miércoles - Tirón')];
    expect(orderRoutines(list).map((r) => r.name).toList(), [
      'Día 1 - Lunes - Empuje', 'Día 2 - Miércoles - Tirón', 'Día 3 - Viernes - Pierna', 'Abdomen', 'Calentamiento',
    ]);
    expect(routineForToday(list, DateTime(2026, 12, 23))?.name, 'Día 2 - Miércoles - Tirón'); // miércoles
    expect(routineForToday(list, DateTime(2026, 12, 26)), isNull); // sábado
    expect(routineWeekday('Pierna (sábado)'), 6);
  });
}
