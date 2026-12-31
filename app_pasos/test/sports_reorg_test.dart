import 'package:app_pasos/models/user.dart';
import 'package:app_pasos/screens/run_features/plan_session_sheet.dart';
import 'package:app_pasos/services/sport_choice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

User _user(List<String>? features) => User.fromJson({'_id': 'u1', 'username': 'ana', 'displayName': 'Ana', if (features != null) 'features': features});

void main() {
  test('En vivo: todos los deportes menos nadar', () {
    expect(SportChoice.live(_user(null)), ['run', 'trail', 'ride']);
    expect(SportChoice.live(_user(['swim', 'gym'])), isEmpty);
    expect(SportChoice.live(_user(['ride', 'swim'])), ['ride']);
  });

  test('el deporte elegido se comparte y se recuerda', () async {
    SharedPreferences.setMockInitialValues({});
    await SportChoice.instance.set('trail');
    expect(SportChoice.instance.value, 'trail');
    expect((await SharedPreferences.getInstance()).getString('sports_hub_sport'), 'trail');
  });

  testWidgets('tocar un día del plan muestra qué toca y deja marcarlo', (tester) async {
    Map? toggled;
    final session = {
      'date': '2026-12-20',
      'type': 'intervals',
      'title': 'Intervalos',
      'distanceKm': 8,
      'pace': '4:50/km',
      'description': '8 km en total: calienta 15 min, 6×400 m rápidos con 90 s trotando, enfría 10 min.',
      'gymRoutine': 'Pierna',
      'done': false,
    };
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showPlanSessionSheet(context, session, today: '2026-12-20', icon: '🔴', onToggle: (s, [km]) async => toggled = s),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.textContaining('6×400 m rápidos'), findsOneWidget);
    expect(find.text('4:50/km'), findsOneWidget);
    expect(find.textContaining('gimnasio: Pierna'), findsOneWidget);
    expect(find.textContaining('Hoy'), findsOneWidget);
    await tester.ensureVisible(find.text('Marcar como hecha'));
    await tester.tap(find.text('Marcar como hecha'));
    await tester.pumpAndSettle();
    expect(toggled, same(session));
  });

  testWidgets('un día futuro no se puede marcar como hecho', (tester) async {
    final session = {'date': '2026-12-28', 'type': 'long', 'title': 'Fondo', 'distanceKm': 16, 'done': false};
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showPlanSessionSheet(context, session, today: '2026-12-20', icon: '🔵', onToggle: (_, [km]) async {}),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Fondo'), findsOneWidget);
    expect(find.text('Marcar como hecha'), findsNothing);
  });
}
