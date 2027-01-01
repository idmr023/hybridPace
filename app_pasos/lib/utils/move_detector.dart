/// Reconoce movimientos con el acelerómetro del celular en la mano: saltos,
/// pasos en el sitio y quedarse quieto. Puro y con pruebas (señales simuladas en
/// test/summit_stop_test.dart); quien lee el sensor es SummitStopScreen.
library;

import 'dart:math' as math;

const _g = 9.81;

/// Reto que se cuenta con el cuerpo. [progress] va de 0 a [goal].
abstract class MoveCounter {
  final int goal;
  MoveCounter(this.goal);

  factory MoveCounter.of(String game, int goal) => switch (game) {
        'march' => StepInPlaceCounter(goal),
        'balance' => StillCounter(goal),
        _ => JumpCounter(goal),
      };

  double get progress;
  int get count => progress.floor();
  bool get done => progress >= goal;

  /// Lectura del sensor en m/s² (con gravedad) y su momento en milisegundos.
  void add(double x, double y, double z, int ms);

  /// Sin sensor (computadora) o jugando con el dedo: un toque = un movimiento.
  void tap();
}

/// Un salto: el celular casi no pesa (va por el aire) y después llega el golpe de
/// la caída. Agitar la mano no alcanza: el vuelo tiene que durar.
class JumpCounter extends MoveCounter {
  JumpCounter(super.goal);

  static const flightG = 0.62; // en el aire pesa menos que esto
  static const landG = 1.45; // y al caer, más que esto
  static const minFlightMs = 90;
  static const maxFlightMs = 900;
  static const landWithinMs = 300;
  static const restMs = 250; // rebotes

  int _n = 0;
  int? _up, _down;
  int _last = -restMs * 10;

  @override
  double get progress => _n.toDouble();

  @override
  void add(double x, double y, double z, int ms) {
    final g = math.sqrt(x * x + y * y + z * z) / _g;
    if (g < flightG) {
      _up ??= ms;
      _down = null;
      return;
    }
    final up = _up;
    if (up == null) return;
    _down ??= ms;
    final flight = _down! - up;
    if (flight < minFlightMs || flight > maxFlightMs || ms - _down! > landWithinMs) {
      _up = _down = null;
      return;
    }
    if (g > landG) {
      if (ms - _last > restMs && !done) _n++;
      _last = ms;
      _up = _down = null;
    }
  }

  @override
  void tap() {
    if (!done) _n++;
  }
}

/// Pasos en el sitio: cada pisada es un pico de peso, con una bajada en medio.
class StepInPlaceCounter extends MoveCounter {
  StepInPlaceCounter(super.goal);

  static const highG = 1.13;
  static const lowG = 1.0;
  static const minGapMs = 240; // más rápido que esto es agitar el celular

  int _n = 0;
  bool _ready = true;
  int _last = -1000;

  @override
  double get progress => _n.toDouble();

  @override
  void add(double x, double y, double z, int ms) {
    final g = math.sqrt(x * x + y * y + z * z) / _g;
    if (g < lowG) _ready = true;
    if (_ready && g > highG && ms - _last >= minGapMs && !done) {
      _n++;
      _last = ms;
      _ready = false;
    }
  }

  @override
  void tap() {
    if (!done) _n++;
  }
}

/// Quedarse quieto [goal] segundos: suma mientras no hay sacudidas. Moverse
/// detiene la cuenta, no la borra.
class StillCounter extends MoveCounter {
  StillCounter(super.goal);

  static const shakeG = 0.09; // cambio que ya es moverse
  static const calmMs = 350; // hay que volver a estar quieto este rato
  static const _maxGapMs = 400; // si el sensor se corta, ese rato no cuenta

  double _ms = 0;
  int? _at;
  int _shaken = 0;
  (double, double, double)? _slow; // dirección de la gravedad, suavizada
  double _wobble = 0;

  /// 0 = firme, 1 = a punto de caerse: inclina al personaje.
  double get wobble => _wobble;
  bool still = false;

  @override
  double get progress => math.min(goal.toDouble(), _ms / 1000);

  @override
  void add(double x, double y, double z, int ms) {
    final v = (x / _g, y / _g, z / _g);
    final s = _slow ?? v;
    final d = math.sqrt(math.pow(v.$1 - s.$1, 2) + math.pow(v.$2 - s.$2, 2) + math.pow(v.$3 - s.$3, 2));
    _slow = (s.$1 + (v.$1 - s.$1) * 0.12, s.$2 + (v.$2 - s.$2) * 0.12, s.$3 + (v.$3 - s.$3) * 0.12);
    _wobble += ((d / 0.25).clamp(0.0, 1.0) - _wobble) * 0.25;
    final at = _at;
    _at = ms;
    if (d > shakeG) _shaken = ms;
    still = d <= shakeG && (_shaken == 0 || ms - _shaken >= calmMs);
    if (at != null && still && ms - at <= _maxGapMs) _ms += ms - at;
  }

  /// Con el dedo: mantenerlo apoyado llama esto cada décima de segundo.
  @override
  void tap() {
    still = true;
    _ms += 100;
  }
}
