import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../config/theme.dart';

/// Silueta de frente y espalda con cada zona coloreada según las series
/// duras (`sets` por clave de `utils/dashboard.js` MUSCLES). Dibujo propio y
/// simple: óvalos y rectángulos redondeados en un lienzo de 100 × 220.
class BodyMap extends StatelessWidget {
  final Map<String, num> sets;
  final double height;
  const BodyMap({super.key, required this.sets, this.height = 260});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        Expanded(child: _side('Frente', true)),
        Expanded(child: _side('Espalda', false)),
      ]),
    );
  }

  Widget _side(String label, bool front) => Column(children: [
        Expanded(
          child: AspectRatio(
            aspectRatio: 100 / 220,
            child: CustomPaint(painter: BodyMapPainter(sets: sets, front: front)),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.grey)),
      ]);
}

class BodyMapPainter extends CustomPainter {
  final Map<String, num> sets;
  final bool front;
  BodyMapPainter({required this.sets, required this.front});

  static const base = AppTheme.borderStrong;
  static const hot = AppTheme.brand; // un solo tono: más intenso = más series

  Color colorFor(String key) {
    final maxSets = sets.values.fold<num>(0, (a, b) => math.max(a, b));
    final v = sets[key] ?? 0;
    if (v <= 0 || maxSets <= 0) return base;
    final t = (v / maxSets).clamp(0.0, 1.0).toDouble();
    return Color.lerp(base, hot, 0.25 + 0.75 * t)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 220);
    final p = Paint()..style = PaintingStyle.fill;
    void oval(double cx, double cy, double w, double h, String? key) {
      p.color = key == null ? base : colorFor(key);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: w, height: h), p);
    }

    void rect(double x, double y, double w, double h, double r, String? key) {
      p.color = key == null ? base : colorFor(key);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), p);
    }

    // Simétrico: dibuja la izquierda y su espejo.
    void pair(void Function(double Function(double x) mx) draw) {
      draw((x) => x);
      draw((x) => 100 - x);
    }

    // Cabeza y cuello.
    oval(50, 14, 20, 24, null);
    rect(45, 24, 10, 8, 3, front ? null : 'upperBack');
    if (front) {
      pair((mx) => oval(mx(29), 38, 16, 14, 'shoulders'));
      pair((mx) => rect(math.min(mx(37), mx(49)), 32, 12, 18, 5, 'chest'));
      rect(42, 51, 16, 34, 5, 'abs');
      pair((mx) => rect(math.min(mx(35), mx(41)), 52, 6, 30, 3, 'obliques'));
      pair((mx) => oval(mx(23), 56, 10, 24, 'biceps'));
      pair((mx) => oval(mx(19), 84, 8, 26, 'forearms'));
      pair((mx) => oval(mx(16), 102, 7, 9, null)); // manos
      pair((mx) => rect(math.min(mx(35), mx(48)), 88, 13, 12, 5, 'glutes')); // cadera
      pair((mx) => oval(mx(40), 124, 15, 44, 'quads'));
      pair((mx) => oval(mx(47), 116, 5, 24, 'adductors'));
      pair((mx) => oval(mx(40), 172, 10, 38, null)); // tibias
    } else {
      pair((mx) => oval(mx(29), 38, 16, 14, 'shoulders'));
      rect(37, 31, 26, 20, 6, 'upperBack');
      pair((mx) => rect(math.min(mx(34), mx(44)), 46, 10, 26, 5, 'lats'));
      rect(42, 70, 16, 16, 4, 'lowerBack');
      pair((mx) => oval(mx(23), 56, 10, 24, 'triceps'));
      pair((mx) => oval(mx(19), 84, 8, 26, 'forearms'));
      pair((mx) => oval(mx(16), 102, 7, 9, null));
      pair((mx) => oval(mx(41), 98, 18, 20, 'glutes'));
      pair((mx) => oval(mx(40), 132, 15, 40, 'hamstrings'));
      pair((mx) => oval(mx(40), 172, 11, 36, 'calves'));
    }
    pair((mx) => oval(mx(40), 203, 10, 6, null)); // pies
    canvas.restore();
  }

  @override
  bool shouldRepaint(BodyMapPainter old) => old.sets != sets || old.front != front;
}
