import 'dart:async';
import 'dart:math' as math;

import 'package:app_pasos/config/theme.dart';
import 'package:app_pasos/models/summit.dart';
import 'package:app_pasos/screens/summit/summit_stop_screen.dart';
import 'package:app_pasos/services/app_places.dart';
import 'package:app_pasos/services/poster_log.dart';
import 'package:app_pasos/services/summit_api.dart';
import 'package:app_pasos/services/summit_live.dart';
import 'package:app_pasos/utils/move_detector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _g = 9.81;

/// Señales como las de un celular: una lectura cada 20 ms. [weight] es cuánto
/// «pesa» en g en cada momento (en segundos).
void _feed(MoveCounter c, double seconds, double Function(double t) weight, {int from = 0}) {
  for (var ms = 0; ms < seconds * 1000; ms += 20) {
    final w = weight(ms / 1000) * _g;
    c.add(w * 0.3, w * 0.9, w * math.sqrt(1 - 0.09 - 0.81), from + ms);
  }
}

/// Un salto por segundo: impulso, vuelo de [flight] s, golpe al caer y quieto.
double Function(double) _jumps({double flight = 0.28, double land = 2.6}) => (t) {
      final s = t % 1;
      if (s < 0.2) return 1;
      if (s < 0.35) return 1.6; // impulso
      if (s < 0.35 + flight) return 0.15;
      if (s < 0.35 + flight + 0.1) return land;
      return 1;
    };

/// Marcha: [hz] pasos por segundo con un vaivén de [swing] g.
double Function(double) _march({double hz = 2, double swing = 0.35}) => (t) => 1 + swing * math.sin(2 * math.pi * hz * t);

Map<String, dynamic> _task({String id = 'food', String place = 'nutrition', int need = 2, int done = 1}) =>
    {'id': id, 'title': 'Anota dos comidas', 'text': 'Registra lo que comiste hoy.', 'place': place, 'need': need, 'done': done};

SummitState _state({String game = 'jump', int goal = 3, Map<String, dynamic>? task, int altitude = 4900, bool gate = true}) => SummitState.fromJson({
      'mountain': {'key': 'huascaran', 'name': 'Huascarán', 'kind': 'nevado', 'baseM': 3050, 'summitM': 6768},
      'me': {
        'id': 'me', 'isMe': true, 'frac': 0.498, 'altitudeM': altitude,
        if (gate) 'stop': {'index': 1, 'title': 'La grieta', 'text': 'El hielo se abrió.', 'waitingM': 320, 'game': game, 'goal': goal, 'task': task},
      },
    });

class _Api extends SummitApi {
  SummitState now;
  bool down = false;
  final passed = <(int, String)>[];
  _Api(this.now);
  @override
  Future<SummitState> current() async => now;
  @override
  Future<SummitState> passStop(int stop, String how) async {
    if (down) throw Exception('Sin internet');
    passed.add((stop, how));
    return _state(gate: false, altitude: 5220);
  }
}

void main() {
  group('saltos', () {
    test('cuenta cada salto una vez', () {
      final c = JumpCounter(8);
      _feed(c, 5, _jumps());
      expect(c.count, 5);
      _feed(c, 9, _jumps(), from: 5000);
      expect(c.count, 8); // no pasa de la meta
      expect(c.done, isTrue);
    });

    test('saltos bajitos también valen', () {
      final c = JumpCounter(8);
      _feed(c, 4, _jumps(flight: 0.14, land: 1.7));
      expect(c.count, 4);
    });

    test('estar de pie, caminar o sacudir la mano rápido no es saltar', () {
      for (final quiet in [(double _) => 1.0, _march(hz: 2, swing: 0.3), _march(hz: 9, swing: 1.4)]) {
        final c = JumpCounter(8);
        _feed(c, 6, quiet);
        expect(c.count, 0);
      }
    });

    test('dejar caer el celular sin golpe de vuelta no cuenta', () {
      final c = JumpCounter(8);
      _feed(c, 3, (t) => t > 1 && t < 2.5 ? 0.1 : 1);
      expect(c.count, 0);
    });
  });

  group('pasos en el sitio', () {
    test('uno por pisada, a cualquier ritmo normal', () {
      for (final hz in [1.5, 2.0, 2.8]) {
        final c = StepInPlaceCounter(40);
        _feed(c, 10, _march(hz: hz));
        expect(c.count, closeTo(hz * 10, 2), reason: '$hz por segundo');
      }
    });

    test('quieto no suma y agitar el celular no corre más rápido que marchar', () {
      final still = StepInPlaceCounter(40);
      _feed(still, 5, (_) => 1.02);
      expect(still.count, 0);
      final shake = StepInPlaceCounter(400);
      _feed(shake, 10, _march(hz: 8, swing: 0.8));
      expect(shake.count, lessThanOrEqualTo(42));
    });
  });

  group('equilibrio', () {
    test('suma el tiempo quieto; el temblor de la mano no lo corta', () {
      final c = StillCounter(20);
      _feed(c, 10, (t) => 1 + 0.02 * math.sin(40 * t));
      expect(c.progress, closeTo(10, 0.5));
    });

    test('moverse detiene la cuenta pero no la borra', () {
      final c = StillCounter(20);
      _feed(c, 5, (_) => 1);
      final before = c.progress;
      _feed(c, 3, _march(hz: 2, swing: 0.6), from: 5000);
      expect(c.progress - before, lessThan(0.6));
      _feed(c, 5, (_) => 1, from: 8000);
      expect(c.progress - before, greaterThan(3.5));
    });

    test('si el sensor se apaga un rato, ese rato no cuenta', () {
      final c = StillCounter(20)
        ..add(0, 0, _g, 0)
        ..add(0, 0, _g, 20)
        ..add(0, 0, _g, 9000);
      expect(c.progress, lessThan(0.1));
    });
  });

  group('la pantalla de la parada', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      SummitLive.instance.state.value = null;
    });

    Future<StreamController<MotionSample>> open(WidgetTester t, _Api api, {double scale = 1, Size size = const Size(390, 800)}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final motion = StreamController<MotionSample>.broadcast(sync: true);
      addTearDown(motion.close);
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.themeData,
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        home: SummitStopScreen(data: api.now, api: api, motion: () => motion.stream),
      ));
      await t.pumpAndSettle();
      return motion;
    }

    Finder key(String k) => find.byKey(ValueKey(k));
    String text(String k) => (key(k).evaluate().single.widget as Text).data!;

    /// Toca «Saltar…» y deja pasar la cuenta atrás.
    Future<void> start(WidgetTester t) async {
      await t.tap(key('stop-game'));
      await t.pump();
      expect(text('stop-count'), '3');
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(seconds: 1));
      }
    }

    void jump(StreamController<MotionSample> m, int at) {
      for (final (ms, g) in const [(0, 1.0), (40, 0.1), (100, 0.1), (200, 0.1), (240, 2.5), (300, 1.0)]) {
        m.add((0, 0, g * _g, at + ms));
      }
    }

    testWidgets('se pasa saltando: cuenta con el celular y avisa al servidor', (t) async {
      final api = _Api(_state());
      final m = await open(t, api);
      expect(find.textContaining('320 m'), findsOneWidget);
      await start(t);
      expect(text('stop-count'), '0');
      jump(m, 1000);
      await t.pump();
      expect(text('stop-count'), '1');
      await t.pump(const Duration(seconds: 2)); // con sensor no pasa a modo dedo
      expect(key('stop-touch'), findsOneWidget);
      jump(m, 4000);
      jump(m, 6000);
      await t.pumpAndSettle();
      expect(api.passed, [(1, 'game')]);
      expect(text('stop-done'), '¡Camino libre!');
      expect(find.textContaining('Subes 320 m de golpe.'), findsOneWidget);
      expect(SummitLive.instance.state.value!.gate, isNull);
    });

    testWidgets('sin sensor se juega tocando o con la barra espaciadora', (t) async {
      final api = _Api(_state());
      await open(t, api);
      await start(t);
      await t.pump(const Duration(milliseconds: 1600));
      expect(text('stop-hint'), 'Toca la pantalla por cada salto');
      await t.tap(key('stop-play'));
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      expect(text('stop-count'), '2');
      await t.tap(key('stop-play'));
      await t.pumpAndSettle();
      expect(api.passed, [(1, 'game')]);
    });

    testWidgets('equilibrio con el dedo: cuenta mientras lo apoya', (t) async {
      final api = _Api(_state(game: 'balance', goal: 2));
      await open(t, api);
      await start(t);
      await t.pump(const Duration(milliseconds: 1600));
      final finger = await t.startGesture(const Offset(200, 500));
      await t.pump(const Duration(milliseconds: 1250));
      expect(text('stop-count'), '1');
      await finger.up();
      await t.pump(const Duration(seconds: 3));
      expect(api.passed, isEmpty);
      final again = await t.startGesture(const Offset(200, 500));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await again.up();
      await t.pumpAndSettle();
      expect(api.passed, [(1, 'game')]);
    });

    testWidgets('sin internet no se pierde lo hecho: se guarda otra vez', (t) async {
      final api = _Api(_state(goal: 1))..down = true;
      final m = await open(t, api);
      await start(t);
      jump(m, 1000);
      await t.pumpAndSettle();
      expect(find.text('Lo hiciste, pero no se pudo guardar'), findsOneWidget);
      api.down = false;
      await t.tap(key('stop-retry'));
      await t.pumpAndSettle();
      expect(api.passed, [(1, 'game')]);
      expect(key('stop-done'), findsOneWidget);
    });

    testWidgets('la tarea de la app: dice cuánto falta y, hecha, deja pasar', (t) async {
      final api = _Api(_state(task: _task()));
      await open(t, api);
      expect(find.textContaining('Llevas 1 de 2.'), findsOneWidget);
      expect(key('stop-task-go'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      api.now = _state(task: _task(done: 2));
      await open(t, api);
      expect(key('stop-task-go'), findsNothing);
      await t.ensureVisible(key('stop-task-pass'));
      await t.pumpAndSettle();
      await t.tap(key('stop-task-pass'));
      await t.pumpAndSettle();
      expect(api.passed, [(1, 'food')]);
    });

    testWidgets('un afiche compartido esta semana en este celular vale como tarea', (t) async {
      final api = _Api(_state(task: _task(id: 'poster', place: 'posters', need: 1, done: 0)));
      await open(t, api);
      expect(key('stop-task-go'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await PosterLog.made();
      await open(t, api);
      expect(key('stop-task-pass'), findsOneWidget);
    });

    test('cada tarea del servidor abre un lugar que existe', () {
      // backend/utils/summit.js → TASKS
      for (final place in ['posters', 'nutrition', 'tests', 'coach', 'summit', 'duels']) {
        expect(AppPlaces.byId(place).title, isNotEmpty);
      }
    });

    testWidgets('cabe en 320 px con letra al doble', (t) async {
      for (final game in ['jump', 'march', 'balance']) {
        await t.pumpWidget(const SizedBox());
        final m = await open(t, _Api(_state(game: game, task: _task())), scale: 2, size: const Size(320, 568));
        expect(t.takeException(), isNull, reason: game);
        await t.ensureVisible(key('stop-game'));
        await t.pumpAndSettle();
        await start(t);
        m.add((0, 0, _g, 0));
        await t.pump(const Duration(seconds: 2));
        expect(t.takeException(), isNull, reason: '$game jugando');
      }
    });
  });
}
