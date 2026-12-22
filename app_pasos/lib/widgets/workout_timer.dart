import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import '../config/theme.dart';

/// Cuenta atrás basada en la hora real: sigue bien con la pantalla bloqueada,
/// al pausar y reanudar, y si la app se reabre (con [endsAt] o
/// [pausedRemaining] guardados por la pantalla que la usa).
class WorkoutTimer extends StatefulWidget {
  final int totalSeconds;
  final VoidCallback? onComplete;
  final bool autoStart;
  final bool running;
  /// Fin de una cuenta atrás que ya estaba corriendo (al restaurar).
  final DateTime? endsAt;
  /// Segundos que faltaban si quedó en pausa (al restaurar).
  final int? pausedRemaining;
  /// Avisa cada vez que arranca, se pausa o se reanuda: (fin, segundos que
  /// faltan). `fin` es null en pausa. No llamar a setState dentro: puede
  /// llegar durante el build.
  final void Function(DateTime? endsAt, int remaining)? onStateChanged;
  final String skipLabel;
  final String startLabel;

  const WorkoutTimer({
    super.key,
    required this.totalSeconds,
    this.onComplete,
    this.autoStart = true,
    this.running = true,
    this.endsAt,
    this.pausedRemaining,
    this.onStateChanged,
    this.skipLabel = 'SALTAR',
    this.startLabel = 'INICIAR',
  });

  @override
  State<WorkoutTimer> createState() => _WorkoutTimerState();
}

class _WorkoutTimerState extends State<WorkoutTimer> {
  Timer? _timer;
  /// Hora en que termina mientras corre; null en pausa.
  DateTime? _endsAt;
  /// Milisegundos que faltan cuando está en pausa.
  int _pausedMs = 0;
  late int _remaining;
  bool _completed = false;
  bool _running = false;
  final AudioPlayer _player = AudioPlayer();

  @override
  void initState() {
    super.initState();
    // El pitido baja la música un momento en vez de pausarla (por defecto
    // audioplayers pide el foco de audio completo y la detiene).
    _player.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        contentType: AndroidContentType.sonification,
        usageType: AndroidUsageType.assistanceSonification,
        audioFocus: AndroidAudioFocus.gainTransientMayDuck,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playback,
        options: const {AVAudioSessionOptions.mixWithOthers, AVAudioSessionOptions.duckOthers},
      ),
    )).catchError((_) {});
    _init();
  }

  void _init() {
    _completed = false;
    if (widget.endsAt != null) {
      _endsAt = widget.endsAt;
      _running = true;
      _remaining = _secondsLeft();
      _startTicker();
    } else if (widget.pausedRemaining != null) {
      _pausedMs = widget.pausedRemaining!.clamp(0, widget.totalSeconds) * 1000;
      _remaining = _pausedMs ~/ 1000;
      _running = false;
    } else {
      _pausedMs = widget.totalSeconds * 1000;
      _remaining = widget.totalSeconds;
      _running = false;
      if (widget.running && widget.autoStart) _start();
    }
  }

  int _secondsLeft() {
    final ms = _endsAt == null ? _pausedMs : _endsAt!.difference(DateTime.now()).inMilliseconds;
    return max(0, (ms / 1000).ceil());
  }

  void _notify() => widget.onStateChanged?.call(_endsAt, _secondsLeft());

  void _start() {
    _endsAt = DateTime.now().add(Duration(milliseconds: _pausedMs));
    _running = true;
    _notify();
    _startTicker();
  }

  @override
  void didUpdateWidget(WorkoutTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.totalSeconds != oldWidget.totalSeconds) {
      _timer?.cancel();
      _endsAt = null;
      _init();
      return;
    }
    if (widget.running != oldWidget.running) {
      if (widget.running && !_running && !_completed) {
        _start();
      } else if (!widget.running && _running) {
        _pauseInternal();
      }
    }
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted || !_running) return;
      final remaining = _secondsLeft();
      if (remaining != _remaining) setState(() => _remaining = remaining);
      if (remaining <= 0 && !_completed) {
        _completed = true;
        _running = false;
        _timer?.cancel();
        HapticFeedback.heavyImpact();
        _player.play(UrlSource('https://actions.google.com/sounds/v1/alarms/beep_short.ogg')).catchError((_) {});
        widget.onComplete?.call();
      }
    });
  }

  void _pauseInternal() {
    _pausedMs = _endsAt == null ? _pausedMs : max(0, _endsAt!.difference(DateTime.now()).inMilliseconds);
    _endsAt = null;
    _running = false;
    _timer?.cancel();
    _notify();
  }

  void pause() {
    if (!_running) return;
    setState(_pauseInternal);
  }

  void resume() {
    if (_running || _completed) return;
    setState(_start);
  }

  void skip() {
    _timer?.cancel();
    setState(() {
      _remaining = 0;
      _completed = true;
      _running = false;
    });
    widget.onComplete?.call();
  }

  void reset() {
    _timer?.cancel();
    setState(() {
      _endsAt = null;
      _pausedMs = widget.totalSeconds * 1000;
      _remaining = widget.totalSeconds;
      _completed = false;
      _running = false;
      if (widget.autoStart) _start();
    });
    if (!widget.autoStart) _notify();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final minutes = (_remaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_remaining % 60).toString().padLeft(2, '0');
    final progress = widget.totalSeconds > 0
        ? _remaining / widget.totalSeconds
        : 0.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 160,
          height: 160,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 160,
                height: 160,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 6,
                  backgroundColor: Colors.white.withValues(alpha: 0.06),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    _remaining <= 5 ? AppTheme.error : AppTheme.primary,
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$minutes:$seconds',
                    style: AppTheme.displayMedium.copyWith(
                      fontSize: 42,
                      color: _remaining <= 5 ? AppTheme.error : Colors.white,
                    ),
                  ),
                  Text(
                    _completed ? 'TERMINADO' : _running ? '' : _remaining >= widget.totalSeconds ? 'LISTO' : 'PAUSADO',
                    style: TextStyle(
                      color: _completed
                          ? AppTheme.secondary
                          : _running
                              ? AppTheme.darkGrey
                              : AppTheme.primary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (!_completed) ...[
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              if (_running)
                GestureDetector(
                  onTap: pause,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.pause, color: AppTheme.primary, size: 18),
                        SizedBox(width: 4),
                        Text('PAUSAR', style: TextStyle(color: AppTheme.primary, fontSize: 11, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                )
              else
                GestureDetector(
                  onTap: resume,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.secondary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: AppTheme.secondary.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.play_arrow, color: AppTheme.secondary, size: 18),
                        const SizedBox(width: 4),
                        Text(_remaining >= widget.totalSeconds ? widget.startLabel : 'REANUDAR',
                            style: const TextStyle(color: AppTheme.secondary, fontSize: 11, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              GestureDetector(
                onTap: skip,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.skip_next, color: AppTheme.darkGrey, size: 18),
                      const SizedBox(width: 4),
                      Text(widget.skipLabel, style: TextStyle(color: AppTheme.darkGrey, fontSize: 11, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}