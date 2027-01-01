import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/app_palette.dart';

/// Paisaje de un tema (formas planas, sin degradados ni imágenes): va detrás
/// del saludo de Inicio y en la muestra de cada tema. El clásico no tiene.
class ThemeScene extends StatelessWidget {
  final AppPalette palette;
  const ThemeScene({super.key, required this.palette});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(painter: _ScenePainter(palette), size: Size.infinite));
}

class _ScenePainter extends CustomPainter {
  final AppPalette p;
  _ScenePainter(this.p);

  @override
  void paint(Canvas canvas, Size size) {
    if (p.scene.isEmpty) return;
    canvas.clipRect(Offset.zero & size);
    switch (p.key) {
      case 'nevado':
        _sun(canvas, size, 0.8, 0.3, 0.13);
        _ridge(canvas, size, p.scene[1], const [0, .62, .2, .42, .38, .6, .58, .3, .78, .58, 1, .4]);
        _ridge(canvas, size, p.scene[2], const [0, .8, .16, .58, .34, .78, .66, .34, .86, .7, 1, .6], snow: p.scene[4]);
        _ridge(canvas, size, p.scene[3], const [0, .92, .22, .76, .46, .92, .74, .74, 1, .9]);
      case 'desierto':
        _sun(canvas, size, 0.78, 0.34, 0.16);
        _dune(canvas, size, p.scene[1], .58, .16, .2);
        _dune(canvas, size, p.scene[2], .74, .14, 2.4);
        _dune(canvas, size, p.scene[3], .88, .09, 4.3);
      case 'volcan':
        _ridge(canvas, size, p.scene[1], const [0, .7, .2, .55, .42, .72, 1, .6]);
        _volcano(canvas, size);
        _ridge(canvas, size, p.scene[2], const [0, .9, .3, .8, .55, .93, .8, .82, 1, .9]);
      case 'selva':
        _sun(canvas, size, 0.62, 0.28, 0.1);
        _peaks(canvas, size, p.scene[1], .5, const [.2, .46, .74, .95], .2);
        _mist(canvas, size, .62);
        _peaks(canvas, size, p.scene[2], .62, const [.06, .34, .62, .86], .17);
        _mist(canvas, size, .8);
        _peaks(canvas, size, p.scene[3], .84, const [.16, .5, .8, 1.02], .14);
      case 'arcoiris':
        _sun(canvas, size, 0.86, 0.26, 0.1);
        _ridge(canvas, size, p.scene[1], const [0, .6, .24, .42, .5, .62, 1, .44]);
        _rainbow(canvas, size);
      case 'noche':
        _stars(canvas, size);
        _sun(canvas, size, 0.82, 0.28, 0.11);
        _ridge(canvas, size, p.scene[1], const [0, .64, .18, .5, .4, .68, .7, .5, 1, .66]);
        _ridge(canvas, size, p.scene[2], const [0, .84, .3, .66, .48, .8, .68, .36, .88, .74, 1, .66], snow: p.scene[4]);
        _ridge(canvas, size, p.scene[3], const [0, .94, .26, .82, .6, .94, 1, .84]);
    }
  }

  void _sun(Canvas c, Size s, double x, double y, double r) =>
      c.drawCircle(Offset(s.width * x, s.height * y), s.height * r, Paint()..color = p.scene[0]);

  /// Cordillera: pares x, y (fracción) unidos por rectas. Con [snow], cada cima
  /// alta lleva nieve.
  void _ridge(Canvas c, Size s, Color color, List<double> pts, {Color? snow}) {
    final v = [for (var i = 0; i < pts.length; i += 2) Offset(pts[i] * s.width, pts[i + 1] * s.height)];
    final path = Path()..moveTo(0, s.height);
    for (final o in v) {
      path.lineTo(o.dx, o.dy);
    }
    c.drawPath(path..lineTo(s.width, s.height)..close(), Paint()..color = color);
    if (snow == null) return;
    for (var i = 1; i < v.length - 1; i++) {
      final peak = v[i];
      if (peak.dy >= v[i - 1].dy || peak.dy >= v[i + 1].dy) continue;
      final left = Offset.lerp(peak, v[i - 1], .34)!, right = Offset.lerp(peak, v[i + 1], .34)!;
      final cap = Path()
        ..moveTo(peak.dx, peak.dy)
        ..lineTo(right.dx, right.dy)
        ..lineTo(peak.dx + (right.dx - peak.dx) * .45, peak.dy + (right.dy - peak.dy) * .78)
        ..lineTo(peak.dx, peak.dy + (left.dy - peak.dy) * 1.15)
        ..lineTo(peak.dx + (left.dx - peak.dx) * .5, peak.dy + (left.dy - peak.dy) * .72)
        ..lineTo(left.dx, left.dy)
        ..close();
      c.drawPath(cap, Paint()..color = snow);
    }
  }

  void _dune(Canvas c, Size s, Color color, double base, double amp, double phase) {
    final path = Path()..moveTo(0, s.height);
    for (var i = 0; i <= 48; i++) {
      final x = i / 48;
      // Cresta afilada: sube lento y cae rápido, como una duna con viento.
      final wave = math.sin(x * 5.2 + phase);
      path.lineTo(x * s.width, s.height * (base - amp * (1 - math.pow(1 - (wave + 1) / 2, .7))));
    }
    c.drawPath(path..lineTo(s.width, s.height)..close(), Paint()..color = color);
  }

  void _volcano(Canvas c, Size s) {
    Offset at(double x, double y) => Offset(x * s.width, y * s.height);
    for (final (x, y, r) in const [(.7, .2, .07), (.755, .13, .09), (.83, .09, .07)]) {
      c.drawCircle(at(x, y), s.height * r, Paint()..color = p.scene[0]);
    }
    final cone = Path()
      ..moveTo(.36 * s.width, s.height)
      ..lineTo(.64 * s.width, .36 * s.height)
      ..lineTo(.72 * s.width, .36 * s.height)
      ..lineTo(s.width * 1.02, s.height)
      ..close();
    c.drawPath(cone, Paint()..color = p.scene[3]);
    final lava = Path()
      ..moveTo(.64 * s.width, .36 * s.height)
      ..lineTo(.72 * s.width, .36 * s.height)
      ..lineTo(.735 * s.width, .5 * s.height)
      ..lineTo(.705 * s.width, .47 * s.height)
      ..lineTo(.695 * s.width, .68 * s.height)
      ..lineTo(.67 * s.width, .48 * s.height)
      ..lineTo(.645 * s.width, .54 * s.height)
      ..close();
    c.drawPath(lava, Paint()..color = p.scene[4]);
  }

  /// Montañas redondas y empinadas de ceja de selva.
  void _peaks(Canvas c, Size s, Color color, double base, List<double> xs, double w) {
    final path = Path()..addRect(Rect.fromLTRB(0, base * s.height, s.width, s.height));
    for (var i = 0; i < xs.length; i++) {
      final h = (i.isEven ? .42 : .3) * s.height, x = xs[i] * s.width, half = w * s.width / 2;
      path.addPath(
        Path()
          ..moveTo(x - half, base * s.height + 1)
          ..cubicTo(x - half * .5, base * s.height - h * .5, x - half * .45, base * s.height - h, x, base * s.height - h)
          ..cubicTo(x + half * .45, base * s.height - h, x + half * .5, base * s.height - h * .5, x + half, base * s.height + 1)
          ..close(),
        Offset.zero,
      );
    }
    c.drawPath(path, Paint()..color = color);
  }

  void _mist(Canvas c, Size s, double y) {
    final paint = Paint()..color = p.scene[4].withValues(alpha: .35);
    for (final (x, w) in const [(.02, .3), (.42, .26), (.74, .3)]) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x * s.width, y * s.height, w * s.width, s.height * .05), Radius.circular(s.height)), paint);
    }
  }

  /// Vinicunca: una ladera con franjas.
  void _rainbow(Canvas c, Size s) {
    final hill = Path()
      ..moveTo(.1 * s.width, s.height)
      ..lineTo(.56 * s.width, .34 * s.height)
      ..lineTo(.68 * s.width, .36 * s.height)
      ..lineTo(1.06 * s.width, s.height)
      ..close();
    c.save();
    c.clipPath(hill);
    const from = [0.0, .2, .36, .52, .68, .84];
    for (var i = 0; i < from.length; i++) {
      final top = Offset((.53 + from[i] * .17) * s.width, .3 * s.height);
      final bottom = Offset((.06 + from[i] * 1.02) * s.width, s.height);
      c.drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..lineTo(s.width * 1.1, top.dy)
          ..lineTo(s.width * 1.1, s.height)
          ..lineTo(bottom.dx, bottom.dy)
          ..close(),
        Paint()..color = p.scene[2 + i % 4],
      );
    }
    c.restore();
  }

  void _stars(Canvas c, Size s) {
    final paint = Paint()..color = p.scene[0].withValues(alpha: .75);
    for (var i = 0; i < 26; i++) {
      final x = (i * 0.381966 + .05) % 1, y = (i * 0.2360679 + .04) % .5;
      c.drawCircle(Offset(x * s.width, y * s.height), i % 4 == 0 ? 1.3 : .8, paint);
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.p.key != p.key;
}
