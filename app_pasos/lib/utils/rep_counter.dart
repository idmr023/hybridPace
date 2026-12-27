// Conteo de repeticiones a partir de la postura (puntos del cuerpo que da el
// detector de la cámara). Lógica pura, sin cámara ni plugins: se prueba con
// cuadros sintéticos (test/rep_counter_test.dart).
//
// Cada ejercicio mide un ángulo (o una apertura) y cuenta una repetición
// cuando se completa el recorrido: sale de la posición inicial, llega al final
// y vuelve. Hay histéresis (dos umbrales) y un mínimo de tiempo entre
// repeticiones para no contar temblores del detector.

import 'dart:math' as math;

/// Puntos del cuerpo que se usan (los mismos nombres que el detector).
enum Joint {
  leftShoulder, rightShoulder, leftElbow, rightElbow, leftWrist, rightWrist,
  leftHip, rightHip, leftKnee, rightKnee, leftAnkle, rightAnkle,
}

class JointPoint {
  final double x;
  final double y; // hacia abajo, como en la imagen
  final double likelihood;
  const JointPoint(this.x, this.y, [this.likelihood = 1]);
}

typedef PoseFrame = Map<Joint, JointPoint>;

/// Ángulo en grados en [b] entre los segmentos b→a y b→c.
double jointAngle(JointPoint a, JointPoint b, JointPoint c) {
  final v1x = a.x - b.x, v1y = a.y - b.y, v2x = c.x - b.x, v2y = c.y - b.y;
  final dot = v1x * v2x + v1y * v2y;
  final n = math.sqrt(v1x * v1x + v1y * v1y) * math.sqrt(v2x * v2x + v2y * v2y);
  if (n == 0) return 180;
  return math.acos((dot / n).clamp(-1.0, 1.0)) * 180 / math.pi;
}

/// Ejercicios que se pueden verificar con la cámara.
enum CamExercise { pushups, squats, situps, jumpingJacks }

extension CamExerciseInfo on CamExercise {
  String get key => const {
        CamExercise.pushups: 'pushups',
        CamExercise.squats: 'squats',
        CamExercise.situps: 'situps',
        CamExercise.jumpingJacks: 'jumping_jacks',
      }[this]!;
  String get label => const {
        CamExercise.pushups: 'Flexiones',
        CamExercise.squats: 'Sentadillas',
        CamExercise.situps: 'Abdominales',
        CamExercise.jumpingJacks: 'Saltos de tijera',
      }[this]!;
  String get emoji => const {
        CamExercise.pushups: '💪',
        CamExercise.squats: '🦵',
        CamExercise.situps: '🔥',
        CamExercise.jumpingJacks: '⭐',
      }[this]!;

  /// Cómo poner el teléfono para que te vea bien.
  String get setup => const {
        CamExercise.pushups: 'Pon el teléfono en el suelo, de lado, a 1-2 m: que se vea todo tu cuerpo.',
        CamExercise.squats: 'Pon el teléfono de frente o de lado, a la altura de la cadera, a 2 m.',
        CamExercise.situps: 'Pon el teléfono en el suelo, de lado, a 1-2 m.',
        CamExercise.jumpingJacks: 'Pon el teléfono de frente a 2-3 m: que se vean manos y pies.',
      }[this]!;

  static CamExercise? fromKey(String? k) {
    for (final e in CamExercise.values) {
      if (e.key == k) return e;
    }
    return null;
  }
}

/// Lado del cuerpo que mejor se ve (el detector ve mejor uno si estás de lado).
List<Joint> _side(PoseFrame f, List<Joint> left, List<Joint> right) {
  double score(List<Joint> js) => js.fold(0.0, (s, j) => s + (f[j]?.likelihood ?? 0));
  return score(left) >= score(right) ? left : right;
}

const _minLikelihood = 0.5;

bool _visible(PoseFrame f, List<Joint> js) => js.every((j) => (f[j]?.likelihood ?? 0) >= _minLikelihood);

/// Medida del ejercicio en este cuadro, o null si no se ve bien el cuerpo.
/// Para flexiones, sentadillas y abdominales es un ángulo (grados); para los
/// saltos de tijera, 1 = abierto y 0 = cerrado.
double? measure(CamExercise ex, PoseFrame f) {
  switch (ex) {
    case CamExercise.pushups:
      final s = _side(f, const [Joint.leftShoulder, Joint.leftElbow, Joint.leftWrist], const [Joint.rightShoulder, Joint.rightElbow, Joint.rightWrist]);
      if (!_visible(f, s)) return null;
      return jointAngle(f[s[0]]!, f[s[1]]!, f[s[2]]!);
    case CamExercise.squats:
      final s = _side(f, const [Joint.leftHip, Joint.leftKnee, Joint.leftAnkle], const [Joint.rightHip, Joint.rightKnee, Joint.rightAnkle]);
      if (!_visible(f, s)) return null;
      return jointAngle(f[s[0]]!, f[s[1]]!, f[s[2]]!);
    case CamExercise.situps:
      final s = _side(f, const [Joint.leftShoulder, Joint.leftHip, Joint.leftKnee], const [Joint.rightShoulder, Joint.rightHip, Joint.rightKnee]);
      if (!_visible(f, s)) return null;
      return jointAngle(f[s[0]]!, f[s[1]]!, f[s[2]]!);
    case CamExercise.jumpingJacks:
      const all = [Joint.leftShoulder, Joint.rightShoulder, Joint.leftWrist, Joint.rightWrist, Joint.leftAnkle, Joint.rightAnkle];
      if (!_visible(f, all)) return null;
      final shoulderY = (f[Joint.leftShoulder]!.y + f[Joint.rightShoulder]!.y) / 2;
      final shoulderW = (f[Joint.leftShoulder]!.x - f[Joint.rightShoulder]!.x).abs();
      final handsUp = f[Joint.leftWrist]!.y < shoulderY && f[Joint.rightWrist]!.y < shoulderY;
      final feetW = (f[Joint.leftAnkle]!.x - f[Joint.rightAnkle]!.x).abs();
      final handsDown = f[Joint.leftWrist]!.y > shoulderY && f[Joint.rightWrist]!.y > shoulderY;
      if (handsUp && feetW > shoulderW * 1.4) return 1;
      if (handsDown && feetW < shoulderW * 1.2) return 0;
      return 0.5; // a medio camino
  }
}

/// Umbrales: [start] es la posición de partida (brazos estirados, de pie…) y
/// [end] la otra punta del recorrido. Si [endBelow], el final es un ángulo
/// menor que el inicio (bajar); si no, mayor (abrir).
class _Range {
  final double start;
  final double end;
  final bool endBelow;
  const _Range(this.start, this.end, this.endBelow);
}

const _ranges = {
  CamExercise.pushups: _Range(150, 95, true), // codo: estirado > 150°, abajo < 95°
  CamExercise.squats: _Range(160, 105, true), // rodilla: de pie > 160°, abajo < 105°
  CamExercise.situps: _Range(115, 70, true), // cadera: echado > 115°, arriba < 70°
  CamExercise.jumpingJacks: _Range(0.2, 0.8, false), // cerrado → abierto
};

class RepCounter {
  final CamExercise exercise;

  /// Tiempo mínimo entre repeticiones.
  final Duration minRep;

  RepCounter(this.exercise, {this.minRep = const Duration(milliseconds: 400)});

  int count = 0;

  /// true cuando está en la otra punta del recorrido (abajo, abierto…).
  bool atEnd = false;

  /// El cuerpo se ve bien en el último cuadro.
  bool visible = false;

  /// Última medida (para mostrarla en pantalla).
  double? last;

  /// Cuadros seguidos sin ver el cuerpo (si son muchos, avisar).
  int missed = 0;

  bool _started = false;
  Duration? _lastRepAt;

  /// Procesa un cuadro en el instante [t]. Devuelve true si sumó una repetición.
  bool add(PoseFrame frame, Duration t) {
    final m = measure(exercise, frame);
    visible = m != null;
    if (m == null) {
      missed++;
      return false;
    }
    missed = 0;
    last = m;
    final r = _ranges[exercise]!;
    final isStart = r.endBelow ? m >= r.start : m <= r.start;
    final isEnd = r.endBelow ? m <= r.end : m >= r.end;
    // Hay que partir de la posición inicial antes de contar.
    if (!_started) {
      if (isStart) _started = true;
      return false;
    }
    if (!atEnd && isEnd) {
      atEnd = true;
    } else if (atEnd && isStart) {
      atEnd = false;
      if (_lastRepAt == null || t - _lastRepAt! >= minRep) {
        count++;
        _lastRepAt = t;
        return true;
      }
    }
    return false;
  }
}
