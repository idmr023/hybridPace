import 'dart:math' as math;

import 'package:app_pasos/utils/rep_counter.dart';
import 'package:flutter_test/flutter_test.dart';

/// Brazo de lado con el codo en [deg] grados (hombro, codo, muñeca).
PoseFrame arm(double deg, {double likelihood = 0.9}) {
  const s = JointPoint(0, 0);
  const e = JointPoint(1, 0);
  final r = deg * math.pi / 180;
  final w = JointPoint(1 - math.cos(r), math.sin(r));
  return {
    Joint.leftShoulder: JointPoint(s.x, s.y, likelihood),
    Joint.leftElbow: JointPoint(e.x, e.y, likelihood),
    Joint.leftWrist: JointPoint(w.x, w.y, likelihood),
  };
}

void main() {
  test('ángulo de una articulación', () {
    expect(jointAngle(const JointPoint(0, 0), const JointPoint(1, 0), const JointPoint(2, 0)), closeTo(180, 0.01));
    expect(jointAngle(const JointPoint(0, 0), const JointPoint(1, 0), const JointPoint(1, 1)), closeTo(90, 0.01));
  });

  test('flexiones: cuenta solo recorridos completos', () {
    final c = RepCounter(CamExercise.pushups);
    var t = Duration.zero;
    void feed(List<double> degs) {
      for (final d in degs) {
        c.add(arm(d), t);
        t += const Duration(milliseconds: 250);
      }
    }

    feed([170, 150, 120, 90, 80, 100, 140, 165]); // 1 completa
    expect(c.count, 1);
    feed([160, 120, 110, 130, 165]); // no bajó lo suficiente
    expect(c.count, 1);
    feed([165, 85, 170, 80, 170]); // 2 más
    expect(c.count, 3);
  });

  test('no cuenta si empieza abajo ni si el cuerpo no se ve', () {
    final c = RepCounter(CamExercise.pushups);
    c.add(arm(80), Duration.zero);
    c.add(arm(170), const Duration(milliseconds: 500));
    expect(c.count, 0); // recién partió de la posición inicial
    c.add(arm(80, likelihood: 0.2), const Duration(seconds: 1));
    expect(c.visible, isFalse);
    expect(c.missed, 1);
    c.add(arm(170), const Duration(seconds: 2));
    expect(c.count, 0); // la bajada no se vio: no cuenta
  });

  test('temblores rápidos no suman de más', () {
    final c = RepCounter(CamExercise.pushups, minRep: const Duration(milliseconds: 400));
    c.add(arm(170), Duration.zero);
    c.add(arm(80), const Duration(milliseconds: 100));
    c.add(arm(170), const Duration(milliseconds: 200));
    c.add(arm(80), const Duration(milliseconds: 300));
    c.add(arm(170), const Duration(milliseconds: 400));
    expect(c.count, 1);
  });

  test('saltos de tijera: cerrado → abierto → cerrado', () {
    PoseFrame jj(bool open) => {
          Joint.leftShoulder: const JointPoint(-1, 0),
          Joint.rightShoulder: const JointPoint(1, 0),
          Joint.leftWrist: JointPoint(open ? -1.5 : -1.1, open ? -1 : 1.5),
          Joint.rightWrist: JointPoint(open ? 1.5 : 1.1, open ? -1 : 1.5),
          Joint.leftAnkle: JointPoint(open ? -1.6 : -0.5, 4),
          Joint.rightAnkle: JointPoint(open ? 1.6 : 0.5, 4),
        };
    final c = RepCounter(CamExercise.jumpingJacks);
    var t = Duration.zero;
    for (final open in [false, true, false, true, false]) {
      c.add(jj(open), t);
      t += const Duration(milliseconds: 500);
    }
    expect(c.count, 2);
  });
}
