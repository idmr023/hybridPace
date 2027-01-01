import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../services/pose_source.dart';
import '../../utils/rep_counter.dart';

/// Resultado de una serie: lo que contó la cámara y cuándo fue cada repetición.
class RepSetResult {
  final int reps;
  final List<int> repTimes; // ms desde el inicio de la serie
  const RepSetResult(this.reps, this.repTimes);
  Map<String, dynamic> toJson() => {'verified': true, 'reps': reps, 'repTimes': repTimes};
}

/// Serie de [seconds] segundos con la cámara: cuenta atrás, conteo en vivo y
/// resultado. Sin [startAt], empieza cuando la persona toca «Empezar»; con
/// [startAt] (duelo en vivo, hora del servidor ya pasada a la hora local)
/// arranca sola a esa hora. Devuelve [RepSetResult] o null si se cancela.
class RepSessionScreen extends StatefulWidget {
  final CamExercise exercise;
  final PoseSource? source;
  final DateTime? startAt;
  final int seconds;
  final String? target; // «Marca a batir: 25»
  const RepSessionScreen({super.key, required this.exercise, this.source, this.startAt, this.seconds = 60, this.target});

  @override
  State<RepSessionScreen> createState() => _RepSessionScreenState();
}

enum _Phase { opening, ready, countdown, counting, finished, failed }

class _RepSessionScreenState extends State<RepSessionScreen> with AlwaysDark {
  late final PoseSource _source = widget.source ?? CameraPoseSource();
  late final RepCounter _counter = RepCounter(widget.exercise);
  final _times = <int>[];
  StreamSubscription<PoseFrame>? _sub;
  Timer? _tick;
  _Phase _phase = _Phase.opening;
  String? _error;
  DateTime? _start;
  int _left = 0;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      await _source.open();
      if (!mounted) return;
      _sub = _source.frames.listen(_onFrame);
      setState(() => _phase = _Phase.ready);
      if (widget.startAt != null) _countdownTo(widget.startAt!);
    } catch (e) {
      if (mounted) {
        setState(() {
          _phase = _Phase.failed;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _countdownTo(DateTime at) {
    _start = at;
    setState(() => _phase = _Phase.countdown);
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) => _onTick());
    _onTick();
  }

  void _begin() => _countdownTo(clock.now().add(const Duration(seconds: 3)));

  void _onTick() {
    if (!mounted || _start == null) return;
    final now = clock.now();
    if (_phase == _Phase.countdown) {
      final ms = _start!.difference(now).inMilliseconds;
      if (ms <= 0) {
        setState(() => _phase = _Phase.counting);
      } else {
        setState(() => _left = (ms / 1000).ceil());
      }
    }
    if (_phase == _Phase.counting) {
      final ms = now.difference(_start!).inMilliseconds;
      final left = widget.seconds - (ms / 1000).floor();
      if (ms >= widget.seconds * 1000) {
        _tick?.cancel();
        setState(() => _phase = _Phase.finished);
      } else if (left != _left) {
        setState(() => _left = left);
      }
    }
  }

  void _onFrame(PoseFrame f) {
    if (!mounted) return;
    if (_phase != _Phase.counting && _phase != _Phase.countdown && _phase != _Phase.ready) return;
    final t = _start == null ? Duration.zero : clock.now().difference(_start!);
    // Antes de empezar solo se usa para ver si te encuadra bien.
    if (_phase != _Phase.counting) {
      setState(() => _counter.visible = measure(widget.exercise, f) != null);
      return;
    }
    final before = _counter.count;
    _counter.add(f, t);
    if (_counter.count > before) _times.add(t.inMilliseconds);
    setState(() {});
  }

  @override
  void dispose() {
    _tick?.cancel();
    _sub?.cancel();
    _source.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ex = widget.exercise;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('${ex.emoji} ${ex.label} · ${widget.seconds} s'),
        leading: IconButton(icon: const Icon(Icons.close), tooltip: 'Salir', onPressed: () => Navigator.pop(context)),
      ),
      body: _phase == _Phase.failed
          ? _failed()
          : Stack(
              fit: StackFit.expand,
              children: [
                if (_phase != _Phase.opening) _source.preview(),
                if (_phase == _Phase.opening) const Center(child: CircularProgressIndicator()),
                Positioned(left: 16, right: 16, top: 12, child: _topBanner()),
                Positioned(left: 16, right: 16, bottom: 24, child: _bottom()),
                if (_phase == _Phase.countdown) Center(child: _big('$_left', key: const ValueKey('repCountdown'))),
                if (_phase == _Phase.counting || _phase == _Phase.finished)
                  Center(child: _big('${_counter.count}', key: const ValueKey('repCount'))),
              ],
            ),
    );
  }

  Widget _big(String text, {Key? key}) => Text(
        text,
        key: key,
        style: const TextStyle(fontSize: 120, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(blurRadius: 12, color: Colors.black)]),
      );

  Widget _pill(String text, {Color color = Colors.black54, Key? key}) => Container(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: color, borderRadius: AppTheme.corners),
        child: Text(text, textAlign: TextAlign.center, style: AppTheme.bodyMedium.copyWith(color: Colors.white)),
      );

  Widget _topBanner() {
    final notSeen = _phase != _Phase.opening && !_counter.visible;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_phase == _Phase.ready || _phase == _Phase.countdown) _pill(widget.exercise.setup),
        if (widget.target != null) ...[const SizedBox(height: 8), _pill(widget.target!, color: AppTheme.primary.withValues(alpha: 0.85))],
        if (notSeen) ...[
          const SizedBox(height: 8),
          _pill('No te veo completo: aléjate un poco', color: AppTheme.error.withValues(alpha: 0.85), key: const ValueKey('repNotSeen')),
        ],
        if (_phase == _Phase.counting) ...[const SizedBox(height: 8), _pill('Quedan $_left s', key: const ValueKey('repLeft'))],
      ],
    );
  }

  Widget _bottom() {
    switch (_phase) {
      case _Phase.ready:
        return FilledButton.icon(
          key: const ValueKey('repStart'),
          onPressed: _begin,
          icon: const Icon(Icons.play_arrow),
          label: const Text('Empezar'),
        );
      case _Phase.finished:
        return FilledButton.icon(
          key: const ValueKey('repDone'),
          onPressed: () => Navigator.pop(context, RepSetResult(_counter.count, List.of(_times))),
          icon: const Icon(Icons.check),
          label: Text('Enviar ${_counter.count} ${widget.exercise.label.toLowerCase()}'),
        );
      default:
        return _pill('Solo cuentan las repeticiones completas que ve la cámara. No se graba video.');
    }
  }

  Widget _failed() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.videocam_off_outlined, color: AppTheme.grey, size: 48),
              const SizedBox(height: 12),
              Text(_error ?? 'No se pudo abrir la cámara', key: const ValueKey('repError'), textAlign: TextAlign.center, style: AppTheme.bodyLarge.copyWith(color: Colors.white)),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Volver')),
            ],
          ),
        ),
      );
}
