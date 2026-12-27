import 'dart:async';
import 'dart:math' as math;

import 'package:app_pasos/screens/duels/duels_screen.dart';
import 'package:app_pasos/screens/duels/rep_session_screen.dart';
import 'package:app_pasos/services/duels_api.dart';
import 'package:app_pasos/services/pose_source.dart';
import 'package:app_pasos/utils/rep_counter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cámara simulada: emite el brazo con el ángulo que se le pida.
class FakeSource implements PoseSource {
  final _c = StreamController<PoseFrame>.broadcast();
  bool fail = false;
  @override
  bool get supported => true;
  @override
  Stream<PoseFrame> get frames => _c.stream;
  @override
  Future<void> open() async {
    if (fail) throw Exception('La cámara cuenta repeticiones en el teléfono (Android o iPhone).');
  }

  @override
  Widget preview() => const ColoredBox(color: Colors.black);
  @override
  Future<void> close() async {}

  void arm(double deg) {
    final r = deg * math.pi / 180;
    _c.add({
      Joint.leftShoulder: const JointPoint(0, 0, 0.9),
      Joint.leftElbow: const JointPoint(1, 0, 0.9),
      Joint.leftWrist: JointPoint(1 - math.cos(r), math.sin(r), 0.9),
    });
  }
}

class FakeApi extends DuelsApi {
  final calls = <String>[];
  Map<String, dynamic>? found;
  Map<String, dynamic> lastSet = {};

  @override
  Future<Map<String, dynamic>> home() async => {
        'setSeconds': 3,
        'level': 12,
        'tier': {'name': 'Plata', 'color': '#C0C8D4'},
        'stake': 650,
        'record': {'wins': 2, 'losses': 1, 'draws': 0},
        'waiting': 3,
        'active': [],
        'history': [
          {'id': 'h1', 'exercise': 'squats', 'status': 'done', 'winner': 'me', 'me': {'reps': 30, 'points': 650}, 'opponent': {'name': 'Lu', 'reps': 22}},
        ],
      };

  @override
  Future<Map<String, dynamic>> find(String exercise) async {
    calls.add('find:$exercise');
    return {'duel': found};
  }

  @override
  Future<Map<String, dynamic>> open(String exercise, Map<String, dynamic> set) async {
    calls.add('open:$exercise:${set['reps']}');
    lastSet = set;
    return {'duel': {'id': 'n1', 'status': 'open'}};
  }

  @override
  Future<Map<String, dynamic>> play(String id, Map<String, dynamic> set) async {
    calls.add('play:$id:${set['reps']}');
    return {
      'duel': {'id': id, 'status': 'done', 'winner': 'me', 'me': {'reps': set['reps'], 'points': 650}, 'opponent': {'name': 'Rafa', 'reps': 1}},
    };
  }
}

Future<void> doReps(WidgetTester tester, FakeSource cam, int n) async {
  await tester.tap(find.byKey(const ValueKey('repStart')));
  await tester.pump();
  expect(find.byKey(const ValueKey('repCountdown')), findsOneWidget);
  await tester.pump(const Duration(seconds: 3)); // cuenta atrás
  await tester.pump(const Duration(milliseconds: 250));
  expect(find.byKey(const ValueKey('repCount')), findsOneWidget);
  for (var i = 0; i < n; i++) {
    for (final d in [170.0, 80.0, 170.0]) {
      cam.arm(d);
      await tester.pump(const Duration(milliseconds: 160));
    }
  }
  await tester.pump(const Duration(seconds: 3)); // termina la serie
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pantalla de duelos: liga, puntos en juego, récord e historial', (tester) async {
    await tester.pumpWidget(MaterialApp(home: DuelsScreen(api: FakeApi())));
    await tester.pumpAndSettle();
    expect(find.text('Liga Plata · nivel 12'), findsOneWidget);
    expect(find.text('Cada duelo: ±650 puntos de rango'), findsOneWidget);
    expect(find.text('3 retos de tu liga esperan rival'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('30 vs 22'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('30 vs 22 · Lu · +650 puntos'), findsOneWidget);
  });

  testWidgets('sin rival: haces tu serie con la cámara y queda publicada', (tester) async {
    final api = FakeApi();
    final cam = FakeSource();
    await tester.pumpWidget(MaterialApp(home: DuelsScreen(api: api, sourceFactory: () => cam)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('duelEx-squats')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('duelFind')));
    await tester.pumpAndSettle();
    expect(api.calls, ['find:squats']);
    await tester.tap(find.byKey(const ValueKey('duelOpenConfirm')));
    await tester.pumpAndSettle();
    expect(find.byType(RepSessionScreen), findsOneWidget);
    // Sentadillas: la cámara simulada mueve el brazo, no las piernas → no cuenta.
    await doReps(tester, cam, 2);
    expect(find.text('0'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('repDone')));
    await tester.pumpAndSettle();
    expect(api.calls, ['find:squats']); // con 0 no se publica
    expect(find.textContaining('no contó repeticiones'), findsOneWidget);
  });

  testWidgets('con rival: ves su marca, haces tu serie y ves el resultado', (tester) async {
    final api = FakeApi()
      ..found = {
        'id': 'd1', 'exercise': 'pushups', 'status': 'accepted', 'role': 'rival',
        'opponent': {'name': 'Rafa', 'level': 11, 'reps': 1},
      };
    final cam = FakeSource();
    await tester.pumpWidget(MaterialApp(home: DuelsScreen(api: api, sourceFactory: () => cam)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('duelFind')));
    await tester.pumpAndSettle();
    expect(find.text('Rival: Rafa'), findsOneWidget);
    expect(find.textContaining('hizo 1 flexiones'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('duelPlayConfirm')));
    await tester.pumpAndSettle();
    expect(find.text('Marca a batir: 1'), findsOneWidget);
    await doReps(tester, cam, 3);
    expect(find.text('3'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('repDone')));
    await tester.pumpAndSettle();
    expect(api.calls, ['find:pushups', 'play:d1:3']);
    expect(find.byKey(const ValueKey('duelResult')), findsOneWidget);
    expect(find.text('¡Ganaste!'), findsOneWidget);
    expect(find.textContaining('+650 puntos de rango'), findsOneWidget);
  });

  testWidgets('sin cámara (web o escritorio) lo explica', (tester) async {
    final cam = FakeSource()..fail = true;
    await tester.pumpWidget(MaterialApp(home: RepSessionScreen(exercise: CamExercise.pushups, source: cam)));
    await tester.pumpAndSettle();
    expect(find.textContaining('en el teléfono'), findsOneWidget);
  });

  testWidgets('la serie envía el instante de cada repetición', (tester) async {
    final cam = FakeSource();
    RepSetResult? out;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => out = await Navigator.push<RepSetResult>(c, MaterialPageRoute(builder: (_) => RepSessionScreen(exercise: CamExercise.pushups, source: cam, seconds: 3))),
          child: const Text('ir'),
        ),
      ),
    ));
    await tester.tap(find.text('ir'));
    await tester.pumpAndSettle();
    await doReps(tester, cam, 2);
    await tester.tap(find.byKey(const ValueKey('repDone')));
    await tester.pumpAndSettle();
    expect(out!.reps, 2);
    expect(out!.repTimes.length, 2);
    expect(out!.toJson()['verified'], true);
    expect(out!.repTimes[1] - out!.repTimes[0], greaterThanOrEqualTo(450));
  });
}
