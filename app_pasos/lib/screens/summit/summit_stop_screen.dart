import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../config/theme.dart';
import '../../models/climber_look.dart';
import '../../models/summit.dart';
import '../../services/app_places.dart';
import '../../services/poster_log.dart';
import '../../services/summit_api.dart';
import '../../services/summit_live.dart';
import '../../utils/move_detector.dart';
import '../../utils/summit_place.dart';
import '../../widgets/summit_3d_view.dart';
import '../../widgets/summit_backdrop.dart';
import '../../utils/summit_text.dart';
import '../main_shell.dart';
import '../run_features/rf_common.dart';

/// Lectura del acelerómetro: x, y, z en m/s² y el momento en milisegundos.
typedef MotionSample = (double, double, double, int);

Stream<MotionSample> _phoneMotion() {
  final watch = Stopwatch()..start();
  return accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).map((e) => (e.x, e.y, e.z, watch.elapsedMilliseconds));
}

/// Una parada de La Expedición. Se pasa moviéndose de verdad (el celular cuenta
/// los saltos, los pasos o los segundos quieto) o con una tarea de la app.
/// Devuelve la montaña al día si se pasó. Ver docs/EXPEDICION.md.
class SummitStopScreen extends StatefulWidget {
  final SummitState data;
  final SummitApi api;

  /// De dónde sale el movimiento (se cambia en los tests).
  final Stream<MotionSample> Function() motion;
  const SummitStopScreen({super.key, required this.data, this.api = const SummitApi(), this.motion = _phoneMotion});

  @override
  State<SummitStopScreen> createState() => _SummitStopScreenState();
}

enum _Step { choose, ready, play, passed }

class _SummitStopScreenState extends State<SummitStopScreen> with TickerProviderStateMixin {
  late SummitState _data = widget.data;
  late final SummitGate _gate = widget.data.gate!;
  late final SummitPlace _place = SummitPlace.of(_data.mountain.key, _data.mountain.kind);
  late MoveCounter _counter = MoveCounter.of(_gate.game, _gate.goal);

  _Step _step = _Step.choose;
  int _countdown = 3;
  bool _touch = false;
  bool _sensed = false; // ya llegó alguna lectura
  bool _busy = false;
  String? _error;
  SummitState? _after;

  StreamSubscription<MotionSample>? _sub;
  Timer? _timer, _hold;
  final _watch = Stopwatch();

  /// Avance que se ve: persigue al contador con un movimiento corto.
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 420))..addListener(() => setState(() {}));
  double _from = 0, _to = 0;
  double get _shown => _from + (_to - _from) * Curves.easeInOut.transform(_move.value);

  bool _posterMade = false;

  @override
  void initState() {
    super.initState();
    _checkPoster();
  }

  @override
  void dispose() {
    _stop();
    _move.dispose();
    super.dispose();
  }

  void _stop() {
    _sub?.cancel();
    _sub = null;
    _timer?.cancel();
    _hold?.cancel();
    _watch.stop();
  }

  // ───── Reto con el cuerpo ─────

  void _prepare() {
    _stop();
    setState(() {
      _counter = MoveCounter.of(_gate.game, _gate.goal);
      _from = _to = 0;
      _move.value = 1;
      _countdown = 3;
      _touch = false;
      _sensed = false;
      _error = null;
      _step = _Step.ready;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_countdown > 1) {
        HapticFeedback.selectionClick();
        setState(() => _countdown--);
      } else {
        _play();
      }
    });
  }

  void _play() {
    _timer?.cancel();
    HapticFeedback.mediumImpact();
    _watch
      ..reset()
      ..start();
    setState(() => _step = _Step.play);
    try {
      _sub = widget.motion().listen(
        (s) {
          _sensed = true;
          if (_touch) return;
          _counter.add(s.$1, s.$2, s.$3, s.$4);
          _sync();
        },
        onError: (_) => _useTouch(),
        cancelOnError: true,
      );
    } catch (_) {
      _useTouch();
    }
    // Una computadora no siente el movimiento: se juega tocando.
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (!_sensed) _useTouch();
    });
  }

  void _useTouch() {
    if (mounted && !_touch) setState(() => _touch = true);
  }

  void _tap() {
    if (_step != _Step.play || !_touch || _gate.game == 'balance') return;
    _counter.tap();
    _sync();
  }

  /// Equilibrio con el dedo: cuenta mientras lo mantiene apoyado.
  void _holding(bool on) {
    if (_step != _Step.play || !_touch || _gate.game != 'balance') return;
    _hold?.cancel();
    if (on) {
      _hold = Timer.periodic(const Duration(milliseconds: 100), (_) {
        _counter.tap();
        _sync();
      });
    }
  }

  void _sync() {
    if (!mounted || _step != _Step.play) return;
    if (_gate.game == 'balance') {
      if (_counter.count > _to.floor()) HapticFeedback.selectionClick();
      setState(() => _from = _to = _counter.progress);
    } else if (_counter.count > _to) {
      HapticFeedback.lightImpact();
      _from = _shown;
      _to = _counter.count.toDouble();
      if (MediaQuery.disableAnimationsOf(context)) {
        setState(() => _move.value = 1);
      } else {
        _move.forward(from: 0);
      }
    }
    if (_counter.done) {
      _stop();
      HapticFeedback.heavyImpact();
      _pass('game');
    }
  }

  Future<void> _pass(String how) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _step = _Step.passed;
    });
    try {
      final after = await widget.api.passStop(_gate.index, how);
      SummitLive.instance.update(after);
      if (mounted) setState(() => _after = after);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = rfError(e);
          if (how != 'game') _step = _Step.choose;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ───── Tarea de la app ─────

  SummitTask? get _task => _data.gate?.task ?? _gate.task;
  bool get _taskReady => _task != null && (_task!.id == 'poster' ? _posterMade : _task!.ready);

  Future<void> _checkPoster() async {
    if (_gate.task?.id != 'poster') return;
    final monday = DateTime.now().subtract(Duration(days: DateTime.now().weekday - 1));
    final made = await PosterLog.since(DateTime(monday.year, monday.month, monday.day));
    if (mounted && made != _posterMade) setState(() => _posterMade = made);
  }

  Future<void> _goTask() async {
    final task = _task!;
    // Animar se hace en la montaña; contarle al coach, en Hoy.
    if (task.place == 'summit') return Navigator.pop(context);
    final place = AppPlaces.byId(task.place);
    if (place.tab != null) {
      MainShell.request.value = MainShell.tabHome;
      return Navigator.popUntil(context, (r) => r.isFirst);
    }
    await place.open(context);
    _checkPoster();
    try {
      final d = await widget.api.current();
      if (mounted && d.gate?.index == _gate.index) setState(() => _data = d);
    } catch (_) {
      // Sin internet: se queda con lo que ya sabía.
    }
  }

  // ───── Textos ─────

  String get _action => switch (_gate.game) {
        'march' => 'Marchar ${_gate.goal} pasos',
        'balance' => 'Aguantar ${_gate.goal} segundos',
        _ => 'Saltar ${_gate.goal} veces',
      };
  String get _how => switch (_gate.game) {
        'march' => 'Marcha en tu sitio levantando las rodillas.',
        'balance' => 'Párate en un pie, cerca de una pared por si acaso, y no te muevas.',
        _ => 'Salta con los dos pies. No hace falta que sea alto.',
      };
  String get _unit => switch (_gate.game) { 'march' => 'pasos', 'balance' => 'segundos', _ => 'saltos' };
  String get _touchHint => switch (_gate.game) {
        'march' => 'Toca la pantalla por cada paso',
        'balance' => 'Deja el dedo apoyado en la pantalla',
        _ => 'Toca la pantalla por cada salto',
      };

  // ───── Pantalla ─────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: Text(_step == _Step.choose ? 'Parada' : _gate.title)),
      body: SafeArea(
        top: false,
        child: switch (_step) {
          _Step.choose => _choose(),
          _Step.passed => _passed(),
          _ => _game(),
        },
      ),
    );
  }

  Widget _scene({double? height}) {
    final counter = _counter;
    final me = _data.me;
    return SizedBox(
      height: height,
      child: _StopScene(
        place: _place,
        game: _gate.game,
        progress: _shown,
        jump: _gate.game == 'jump' && _move.isAnimating ? math.sin(_move.value * math.pi) : 0,
        goal: _gate.goal,
        wobble: counter is StillCounter && !_touch ? counter.wobble : 0,
        look: me?.look ?? const ClimberLook(),
        stage: me?.stage ?? 2,
      ),
    );
  }

  Widget _choose() {
    final task = _task;
    final body = AppTheme.bodyLarge.copyWith(fontSize: 17);
    return ListView(children: [
      _scene(height: (MediaQuery.sizeOf(context).height * 0.28).clamp(150.0, 260.0)),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(header: true, child: Text(_gate.title, key: const ValueKey('stop-title'), style: AppTheme.headlineLarge)),
          const SizedBox(height: 6),
          Text(_gate.text, style: body),
          if (_gate.waitingM > 0) ...[
            const SizedBox(height: 8),
            Text('Al pasar subes de golpe los ${summitMeters(_gate.waitingM)} m que ya tienes guardados.', key: const ValueKey('stop-waiting'), style: body.copyWith(color: AppTheme.white, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 18),
          FilledButton(
            key: const ValueKey('stop-game'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), textStyle: const TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 18, fontWeight: FontWeight.w700)),
            onPressed: _prepare,
            child: Text(_action),
          ),
          const SizedBox(height: 8),
          Text('Con el celular en la mano, en un lugar despejado. Si algo te duele, elige la otra opción.', style: AppTheme.bodyMedium.copyWith(color: AppTheme.grey)),
          if (task != null) ...[
            const SizedBox(height: 24),
            Text('O, a tu ritmo', style: AppTheme.titleLarge),
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('stop-task'),
              padding: const EdgeInsets.all(16),
              decoration: AppTheme.panel(borderColor: _taskReady ? AppTheme.tertiary : null),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(task.title, style: AppTheme.titleLarge),
                const SizedBox(height: 4),
                Text(_taskReady ? 'Hecho. Ya puedes pasar.' : '${task.text}${task.need > 1 ? ' Llevas ${task.done} de ${task.need}.' : ''}', style: AppTheme.bodyLarge),
                const SizedBox(height: 12),
                if (_taskReady)
                  FilledButton(key: const ValueKey('stop-task-pass'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: _busy ? null : () => _pass(task.id), child: const Text('Pasar la parada'))
                else
                  OutlinedButton(key: const ValueKey('stop-task-go'), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: _goTask, child: const Text('Ir a hacerlo')),
              ]),
            ),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: AppTheme.bodyLarge.copyWith(color: AppTheme.error))),
        ]),
      ),
    ]);
  }

  Widget _game() {
    final ready = _step == _Step.ready;
    final counter = _counter;
    final moving = counter is StillCounter && !_touch && _sensed && !counter.still;
    final hint = ready ? _how : (_touch ? _touchHint : (moving ? 'Te moviste. Quédate quieto y sigue.' : _how));
    final number = ready ? '$_countdown' : '${_counter.count}';
    return Focus(
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e.logicalKey != LogicalKeyboardKey.space) return KeyEventResult.ignored;
        if (e is KeyDownEvent) {
          _tap();
          _holding(true);
        } else if (e is KeyUpEvent) {
          _holding(false);
        }
        return KeyEventResult.handled;
      },
      child: Semantics(
        button: _touch,
        label: _touch && !ready ? _touchHint : null,
        onTap: _touch && !ready ? () => _gate.game == 'balance' ? _holding(!(_hold?.isActive ?? false)) : _tap() : null,
        child: GestureDetector(
          key: const ValueKey('stop-play'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) {
            _tap();
            _holding(true);
          },
          onTapUp: (_) => _holding(false),
          onTapCancel: () => _holding(false),
          child: Stack(children: [
            Positioned.fill(child: _scene()),
            Positioned(
              left: 16,
              right: 16,
              top: 12,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                decoration: AppTheme.panel(),
                child: Column(children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      number,
                      key: const ValueKey('stop-count'),
                      style: AppTheme.displayLarge.copyWith(fontSize: 76, height: 1.05, color: ready ? AppTheme.primary : AppTheme.white),
                      textScaler: TextScaler.noScaling,
                    ),
                  ),
                  if (!ready) Text('de ${_gate.goal} $_unit', style: AppTheme.bodyLarge),
                  const SizedBox(height: 8),
                  Text(hint, key: const ValueKey('stop-hint'), textAlign: TextAlign.center, style: AppTheme.titleLarge),
                ]),
              ),
            ),
            if (!ready && !_touch)
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: Center(
                  child: FilledButton.tonal(
                    key: const ValueKey('stop-touch'),
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.surface, foregroundColor: AppTheme.white, minimumSize: const Size(0, 48)),
                    onPressed: _useTouch,
                    child: const Text('Jugar con el dedo'),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _passed() {
    final after = _after;
    final up = after?.me == null || _data.me == null ? 0 : after!.me!.altitudeM - _data.me!.altitudeM;
    final seconds = _watch.elapsed.inSeconds;
    return ListView(children: [
      _scene(height: (MediaQuery.sizeOf(context).height * 0.34).clamp(160.0, 320.0)),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_error != null) ...[
            Text('Lo hiciste, pero no se pudo guardar', style: AppTheme.headlineLarge),
            const SizedBox(height: 6),
            Text(_error!, style: AppTheme.bodyLarge),
            const SizedBox(height: 20),
            FilledButton(key: const ValueKey('stop-retry'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)), onPressed: _busy ? null : () => _pass('game'), child: const Text('Guardar otra vez')),
          ] else if (after == null) ...[
            const SizedBox(height: 12),
            const Center(child: CircularProgressIndicator()),
          ] else ...[
            Semantics(liveRegion: true, child: Text('¡Camino libre!', key: const ValueKey('stop-done'), style: AppTheme.displayMedium)),
            const SizedBox(height: 8),
            Text(
              [
                if (seconds > 0) 'Lo hiciste en $seconds segundos.',
                up > 10 ? 'Subes ${summitMeters(up)} m de golpe.' : 'Todo lo que entrenes desde ahora te sube.',
              ].join(' '),
              style: AppTheme.bodyLarge.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 22),
            FilledButton(
              key: const ValueKey('stop-continue'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), textStyle: const TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 18, fontWeight: FontWeight.w700)),
              onPressed: () => Navigator.pop(context, after),
              child: const Text('Seguir subiendo'),
            ),
          ],
        ]),
      ),
    ]);
  }
}

/// El personaje frente al obstáculo, con el paisaje del lugar: grietas, rocas o
/// charcos que salta, escalones que sube o el filo donde se equilibra.
class _StopScene extends StatelessWidget {
  final SummitPlace place;
  final String game;
  final double progress;
  final double jump; // 0..1: qué tan alto va el salto
  final int goal;
  final double wobble;
  final ClimberLook look;
  final int stage;
  const _StopScene({required this.place, required this.game, required this.progress, required this.jump, required this.goal, required this.wobble, required this.look, required this.stage});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final size = box.biggest;
      final ground = size.height * 0.84;
      final tall = (size.height * 0.34).clamp(84.0, 190.0);
      final step = game == 'march' ? math.sin((progress - progress.floor()) * math.pi) * 10 : 0.0;
      return Stack(clipBehavior: Clip.hardEdge, children: [
        Positioned.fill(child: CustomPaint(painter: SummitBackdropPainter(place: place, horizon: size.height * 0.7, yaw: 1 + progress * (game == 'balance' ? 0 : 0.02), scale: size.height / 420))),
        Positioned.fill(child: CustomPaint(painter: _PathPainter(place: place, game: game, progress: progress, goal: goal, ground: ground, tall: tall))),
        Positioned(
          left: size.width * 0.5 - tall * 0.4,
          top: ground - tall * 0.985 - jump * tall * 0.55 - step,
          child: IgnorePointer(
            child: Transform.rotate(
              alignment: Alignment.bottomCenter,
              angle: wobble * 0.3,
              child: ClimberAvatar3D(look: look, stage: stage, height: tall, yaw: game == 'balance' ? math.pi / 2 - 0.3 : math.pi / 2 + 0.95),
            ),
          ),
        ),
      ]);
    });
  }
}

class _PathPainter extends CustomPainter {
  final SummitPlace place;
  final String game;
  final double progress;
  final int goal;
  final double ground;
  final double tall;
  const _PathPainter({required this.place, required this.game, required this.progress, required this.goal, required this.ground, required this.tall});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final cx = size.width / 2;
    final floor = Paint()..color = place.zone('base');
    final edge = Paint()..color = Color.lerp(place.zone('base'), const Color(0xFF000000), 0.28)!;
    if (game == 'march') {
      // Escalones: el personaje queda en el centro y la escalera baja.
      final w = tall * 0.42, h = tall * 0.14;
      final first = progress.floor() - (cx / w).ceil() - 1;
      for (var k = first; k <= progress + cx / w + 2; k++) {
        final left = cx + (k - progress - 0.5) * w;
        final top = ground - (k - progress) * h;
        canvas
          ..drawRect(Rect.fromLTRB(left, top, left + w + 0.5, size.height), floor)
          ..drawRect(Rect.fromLTRB(left, top, left + w + 0.5, top + 4), edge);
      }
      return;
    }
    if (game == 'balance') {
      final path = Path()..addPolygon([Offset(cx - tall * 0.13, ground), Offset(cx + tall * 0.13, ground), Offset(cx + tall * 0.5, size.height), Offset(cx - tall * 0.5, size.height)], true);
      canvas
        ..drawPath(path, floor)
        ..drawRect(Rect.fromLTRB(cx - tall * 0.13, ground, cx + tall * 0.13, ground + 4), edge);
      return;
    }
    canvas
      ..drawRect(Rect.fromLTRB(0, ground, size.width, size.height), floor)
      ..drawRect(Rect.fromLTRB(0, ground, size.width, ground + 4), edge);
    final gap = tall * 1.35;
    for (var k = 0; k < goal; k++) {
      final x = cx + (k + 0.5 - progress) * gap;
      if (x < -gap || x > size.width + gap) continue;
      _obstacle(canvas, size, x);
    }
  }

  void _obstacle(Canvas canvas, Size size, double x) {
    final r = tall * 0.17;
    switch (place.key) {
      case 'machu_picchu' || 'vinicunca': // agua
        canvas.drawRect(Rect.fromLTRB(x - r * 1.3, ground, x + r * 1.3, ground + r * 0.8), Paint()..color = const Color(0xFF3E8FB5));
        canvas.drawRect(Rect.fromLTRB(x - r * 0.8, ground + r * 0.22, x + r * 0.2, ground + r * 0.34), Paint()..color = const Color(0xFFBFE3F0));
      case 'misti': // roca
        canvas.drawPath(Path()..addPolygon([Offset(x - r, ground + 1), Offset(x - r * 0.6, ground - r), Offset(x + r * 0.3, ground - r * 1.25), Offset(x + r, ground + 1)], true), Paint()..color = const Color(0xFF4A3B36));
      case 'cerro_blanco': // cresta de arena
        canvas.drawPath(Path()..addPolygon([Offset(x - r * 1.6, ground + 1), Offset(x + r * 0.4, ground - r * 1.1), Offset(x + r * 0.9, ground + 1)], true), Paint()..color = Color.lerp(place.zone('base'), const Color(0xFFFFFFFF), 0.25)!);
      default: // grieta en el hielo
        canvas.drawPath(Path()..addPolygon([Offset(x - r * 1.1, ground), Offset(x + r * 1.1, ground), Offset(x + r * 0.5, size.height), Offset(x - r * 0.5, size.height)], true), Paint()..color = const Color(0xFF1B4E6B));
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) => old.progress != progress || old.ground != ground || old.place != place || old.game != game;
}
