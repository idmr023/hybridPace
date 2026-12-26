import 'package:app_pasos/screens/arena/arena_create_screen.dart';
import 'package:app_pasos/screens/arena/arena_detail_screen.dart';
import 'package:app_pasos/screens/arena/arena_screen.dart';
import 'package:app_pasos/screens/arena/skill_test_screen.dart';
import 'package:app_pasos/services/arena_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _pushups = {'key': 'pushups', 'label': 'Flexiones', 'unit': 'flexiones', 'emoji': '💪', 'mode': 'add', 'quick': [10, 20, 50]};
const _steps = {'key': 'steps', 'label': 'Pasos', 'unit': 'pasos', 'emoji': '👟', 'mode': 'daily', 'quick': []};
const _test = {
  'key': 'pushups_1min', 'label': 'Flexiones en 1 minuto', 'unit': 'flexiones', 'emoji': '💪', 'kind': 'reps60',
  'thresholds': [15, 25, 35, 45, 60], 'done': false, 'tier': {'index': 0, 'name': 'Bronce', 'color': '#CD7F32'},
};

class _Fake extends ArenaApi {
  final calls = <String>[];
  num today = 0;
  Map<String, dynamic> type = Map<String, dynamic>.from(_pushups);

  @override
  Future<Map<String, dynamic>> list() async => {
        'enabled': true,
        'invites': [
          {'id': 'i1', 'title': 'Sentadillas del grupo', 'emoji': '🦵', 'mode': 'group', 'from': {'name': 'Beto'}},
        ],
        'active': [
          {'id': 'c1', 'title': 'Flexiones oficina', 'emoji': '💪', 'mode': 'group', 'participants': 3, 'capacity': 20, 'myRank': 2, 'myTotal': 40, 'unit': 'flexiones', 'leader': {'name': 'Ana'}, 'status': 'active', 'endDate': DateTime.now().add(const Duration(days: 3)).toIso8601String()},
        ],
        'finished': <Map>[],
      };
  @override
  Future<Map<String, dynamic>> skills() async => {'tests': [_test], 'overall': null};
  @override
  Future<Map<String, dynamic>> types() async => {'types': [_steps, _pushups], 'durations': [1, 3, 7, 14, 30]};
  @override
  Future<Map<String, dynamic>> friends() async => {
        'friends': [
          {'id': 'f1', 'user': {'_id': 'u1', 'username': 'beto99', 'name': 'Beto'}},
        ],
      };
  @override
  Future<Map<String, dynamic>> create({required String type, required String mode, required int durationDays, String title = '', List<String> invite = const []}) async {
    calls.add('create:$type:$mode:$durationDays:${invite.join(',')}');
    return {'id': 'new1', 'code': 'ABCDEFG'};
  }

  @override
  Future<Map<String, dynamic>> detail(String id) async => {
        'challenge': {
          'id': id, 'code': 'ABCDEFG', 'title': 'Flexiones oficina', 'mode': 'group', 'durationDays': 7, 'status': 'active', 'canLog': true,
          'endDate': DateTime.now().add(const Duration(days: 3)).toIso8601String(),
          'type': type, 'myToday': today,
          'myTodayLogs': [if (today > 0) {'id': 'l1', 'amount': today}],
          'leaderboard': [
            {'_id': 'u0', 'name': 'Ana', 'total': 60, 'rank': 1},
            {'_id': 'me', 'name': 'Yo', 'total': 40 + today, 'rank': 2, 'isMe': true},
          ],
          'invited': <Map>[], 'recent': <Map>[], 'winners': <String>[],
        },
      };
  @override
  Future<Map<String, dynamic>> log(String id, num amount) async {
    calls.add('log:$amount');
    today += amount;
    return {'amount': amount, 'trimmed': false};
  }

  @override
  Future<Map<String, dynamic>> skillHistory(String test) async => {'attempts': <Map>[]};
  @override
  Future<Map<String, dynamic>> saveAttempt(String test, int value) async {
    calls.add('attempt:$test:$value');
    return {'value': value, 'best': value, 'isRecord': true, 'levelUp': true, 'tier': {'index': 1, 'name': 'Plata', 'color': '#C0C8D4'}, 'next': {'name': 'Oro'}, 'toNext': 25 - value, 'pct': 50};
  }
}

void main() {
  testWidgets('retos: invitaciones, en curso y pruebas personales', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ArenaScreen(api: _Fake())));
    await tester.pumpAndSettle();
    expect(find.text('Sentadillas del grupo'), findsOneWidget);
    expect(find.text('Flexiones oficina'), findsOneWidget);
    expect(find.textContaining('vas 2º con 40 flexiones'), findsOneWidget);
    await tester.tap(find.text('Personales'));
    await tester.pumpAndSettle();
    expect(find.text('Flexiones en 1 minuto'), findsOneWidget);
    expect(find.text('Aún no la haces. Toca para empezar.'), findsOneWidget);
  });

  testWidgets('crear: tipo, grupo e invitar a un amigo', (tester) async {
    final api = _Fake();
    await tester.pumpWidget(MaterialApp(home: ArenaCreateScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('arenaType_pushups')));
    await tester.tap(find.text('Grupo (hasta 20)'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('arenaInvite_u1')), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('arenaInvite_u1')));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('arenaCreate')), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('arenaCreate')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('create:pushups:group:7:u1'));
    expect(find.byKey(const ValueKey('arenaCreatedCode')), findsOneWidget);
  });

  testWidgets('detalle: +20 rápido y escribir una cantidad', (tester) async {
    final api = _Fake();
    await tester.pumpWidget(MaterialApp(home: ArenaDetailScreen(id: 'c1', api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Hoy llevas 0 flexiones'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('arenaQuick_20')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('log:20'));
    expect(find.text('Hoy llevas 20 flexiones'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('arenaAmount')), '15');
    await tester.tap(find.byKey(const ValueKey('arenaLog')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('log:15'));
    expect(find.text('Hoy llevas 35 flexiones'), findsOneWidget);
  });

  testWidgets('detalle de pasos: propone lo del podómetro', (tester) async {
    final api = _Fake()..type = Map<String, dynamic>.from(_steps);
    await tester.pumpWidget(MaterialApp(home: ArenaDetailScreen(id: 'c2', api: api, pedometerSteps: () => 8421)));
    await tester.pumpAndSettle();
    expect(find.text('8421'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('arenaLog')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('log:8421'));
  });

  testWidgets('prueba de 1 minuto: 3-2-1, contar toques y guardar', (tester) async {
    final api = _Fake();
    await tester.pumpWidget(MaterialApp(home: SkillTestScreen(test: Map<String, dynamic>.from(_test), api: api, seconds: 3)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('skillStart')));
    await tester.pump();
    expect(find.byKey(const ValueKey('skillReady')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('skillTap')), findsOneWidget);
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.byKey(const ValueKey('skillTap')));
    }
    await tester.pump();
    expect(find.text('12'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('skillValue')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('skillSave')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('attempt:pushups_1min:12'));
    expect(find.textContaining('Subiste a Plata'), findsOneWidget);
  });
}
