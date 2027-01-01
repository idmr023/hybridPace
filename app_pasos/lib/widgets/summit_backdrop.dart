import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/summit_place.dart';

/// El paisaje detrás de la montaña: cielo en franjas planas, sol, nubes y
/// cordillera del lugar. [horizon] es la línea del suelo en la pantalla: baja
/// cuando la cámara sube, y el cielo se pone más profundo.
class SummitBackdropPainter extends CustomPainter {
  final SummitPlace place;
  final double horizon;
  final double yaw;

  /// Píxeles por metro de paisaje (más de cerca, más grande).
  final double scale;
  const SummitBackdropPainter({required this.place, required this.horizon, required this.yaw, this.scale = 1});

  /// Número fijo entre 0 y 1 para el elemento [i]: el paisaje no cambia al girar.
  static double _hash(int i, [int salt = 0]) {
    final v = math.sin(i * 127.1 + salt * 311.7 + 3.3) * 43758.5453;
    return v - v.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    _sky(canvas, size);
    // Desde muy arriba la cordillera se sigue viendo, abajo del todo.
    final low = size.height * 0.62;
    final ground = horizon <= low ? horizon : low + size.height * 0.24 * (1 - math.exp(-(horizon - low) / size.height));
    if (place.stars) _stars(canvas, size);
    final sunR = size.width * 0.075;
    canvas.drawCircle(Offset(size.width * (0.8 - 0.06 * math.sin(yaw)), size.height * 0.2), sunR.clamp(22, 46), Paint()..color = place.sun);
    _clouds(canvas, size);
    _ridge(canvas, size, ground, place.farRidge, speed: 0.10, height: 120 * scale, width: 150 * scale, salt: 1);
    if (place.ridge == RidgeStyle.rounded) _mist(canvas, size, ground);
    _ridge(canvas, size, ground, place.nearRidge, speed: 0.2, height: 72 * scale, width: 110 * scale, salt: 2);
    canvas.drawRect(Rect.fromLTRB(0, ground, size.width, size.height), Paint()..color = place.ground);
  }

  /// Lo que se corre el paisaje al girar: menos que la montaña, está lejos.
  double _shift(double speed) => yaw * speed * 1000;

  void _sky(Canvas canvas, Size size) {
    const steps = 7;
    final band = 62.0 * math.max(1, size.height / 620);
    canvas.drawRect(Offset.zero & size, Paint()..color = place.sky.last);
    for (var i = steps - 1; i >= 0; i--) {
      final t = i / (steps - 1) * (place.sky.length - 1);
      final k = t.floor().clamp(0, place.sky.length - 2);
      final color = Color.lerp(place.sky[k], place.sky[k + 1], t - k)!;
      final top = horizon - band * (i + 1);
      if (i == steps - 1) {
        canvas.drawRect(Offset.zero & size, Paint()..color = color);
      } else if (top < size.height) {
        canvas.drawRect(Rect.fromLTRB(0, top, size.width, size.height), Paint()..color = color);
      }
    }
  }

  void _stars(Canvas canvas, Size size) {
    final paint = Paint()..color = place.sun.withValues(alpha: 0.85);
    for (var i = 0; i < 46; i++) {
      final x = (_hash(i) * size.width - _shift(0.03)) % size.width;
      final y = horizon - 130 - _hash(i, 1) * (size.height * 1.1);
      if (y > 0) canvas.drawCircle(Offset(x, y), i % 4 == 0 ? 1.8 : 1.1, paint);
    }
  }

  void _clouds(Canvas canvas, Size size) {
    final paint = Paint()..color = place.cloud.withValues(alpha: place.stars ? 0.35 : 0.8);
    const count = 7;
    final span = size.width + 320;
    for (var i = 0; i < count; i++) {
      final w = 90 + _hash(i, 5) * 80;
      final x = (i / count * span + _hash(i, 6) * 60 - _shift(0.14)) % span - 200;
      final y = horizon - 150 - _hash(i, 7) * size.height * 0.95;
      if (y < -40) continue;
      canvas
        ..drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, 13), const Radius.circular(8)), paint)
        ..drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + w * 0.22, y - 11, w * 0.5, 15), const Radius.circular(8)), paint);
    }
  }

  void _mist(Canvas canvas, Size size, double horizon) {
    final paint = Paint()..color = place.cloud.withValues(alpha: 0.5);
    final span = size.width + 260;
    for (var i = 0; i < 5; i++) {
      final x = (i / 5 * span - _shift(0.15)) % span - 180;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, horizon - (40 + 26 * _hash(i, 8)) * scale, 170, 14), const Radius.circular(8)), paint);
    }
  }

  /// Cordillera sin fin: cada montaña sale de su número, así al girar no se
  /// repite ni salta.
  void _ridge(Canvas canvas, Size size, double horizon, Color color, {required double speed, required double height, required double width, required int salt}) {
    if (horizon < -2) return;
    final shift = _shift(speed);
    final first = (shift / width).floor() - 2;
    final last = ((shift + size.width) / width).ceil() + 2;
    double x(double i) => i * width - shift;
    double top(int i) => horizon - height * (0.5 + 0.5 * _hash(i, salt));
    double dip(int i) => horizon - height * (0.12 + 0.2 * _hash(i, salt + 20));
    final paint = Paint()..color = color;
    final path = Path()..moveTo(x(first - 0.5), horizon + 1);
    switch (place.ridge) {
      case RidgeStyle.dunes:
        for (var i = first; i <= last; i++) {
          // Sube lento y cae de golpe, como una duna con viento.
          final crest = Offset(x(i + 0.2), horizon - height * (0.3 + 0.3 * _hash(i, salt)));
          path
            ..quadraticBezierTo(x(i - 0.2), crest.dy + height * 0.06, crest.dx, crest.dy)
            ..quadraticBezierTo(x(i + 0.28), horizon - height * 0.14, x(i + 0.5), horizon - height * 0.1);
        }
      case RidgeStyle.rounded:
        for (var i = first; i <= last; i++) {
          final t = top(i), d = dip(i);
          path
            ..cubicTo(x(i - 0.3), d, x(i - 0.22), t, x(i.toDouble()), t)
            ..cubicTo(x(i + 0.22), t, x(i + 0.3), d, x(i + 0.5), d);
        }
      case RidgeStyle.volcano:
        for (var i = first; i <= last; i++) {
          final big = i % 3 == 0;
          final t = big ? horizon - height : horizon - height * (0.2 + 0.2 * _hash(i, salt));
          path
            ..lineTo(x(i - 0.5), horizon - height * 0.12)
            ..lineTo(x(i - (big ? 0.07 : 0.0)), t)
            ..lineTo(x(i + (big ? 0.07 : 0.0)), t);
        }
      case RidgeStyle.peaks || RidgeStyle.stripes:
        for (var i = first; i <= last; i++) {
          path
            ..lineTo(x(i - 0.5), dip(i))
            ..lineTo(x(i - 0.16), horizon - (horizon - top(i)) * 0.72)
            ..lineTo(x(i.toDouble()), top(i))
            ..lineTo(x(i + 0.2), horizon - (horizon - top(i)) * 0.6);
        }
    }
    path
      ..lineTo(x(last + 1), horizon + 1)
      ..close();
    canvas.drawPath(path, paint);

    if (place.ridge == RidgeStyle.stripes && salt == 2) {
      // Vinicunca: franjas de colores en la ladera de enfrente.
      canvas
        ..save()
        ..clipPath(path);
      const tones = [Color(0xFFE0A24C), Color(0xFF4E9A86), Color(0xFFF0D9B5), Color(0xFF8B5A93)];
      for (var i = first * 4; i <= last * 4; i++) {
        final at = x(i / 4);
        canvas.drawPath(
          Path()..addPolygon([Offset(at, horizon), Offset(at + width * 0.11, horizon), Offset(at + width * 0.26, horizon - height), Offset(at + width * 0.15, horizon - height)], true),
          Paint()..color = tones[((i % 4) + 4) % 4],
        );
      }
      canvas.restore();
    }
    final snow = place.snow;
    if (snow == null || salt != 1) return;
    final white = Paint()..color = snow;
    for (var i = first; i <= last; i++) {
      if (place.ridge == RidgeStyle.volcano && i % 3 != 0) continue;
      final t = place.ridge == RidgeStyle.volcano ? horizon - height : top(i);
      final h = (horizon - t) * 0.2;
      if (horizon - t < height * 0.6) continue;
      final c = x(i.toDouble());
      final flat = place.ridge == RidgeStyle.volcano ? width * 0.07 : 0.0;
      // Las caras bajan con la misma pendiente que dibuja la cordillera.
      final left = place.ridge == RidgeStyle.volcano ? h / (height * 0.88) * width * 0.43 : width * 0.16 * (h / ((horizon - t) * 0.28));
      final right = place.ridge == RidgeStyle.volcano ? h / (height * 0.88) * width * 0.43 : width * 0.2 * (h / ((horizon - t) * 0.4));
      canvas.drawPath(
        Path()
          ..addPolygon([
            Offset(c - flat, t),
            Offset(c + flat, t),
            Offset(c + flat + right, t + h),
            Offset(c + right * 0.3, t + h * 0.72),
            Offset(c - left * 0.1, t + h * 1.15),
            Offset(c - left * 0.45, t + h * 0.75),
            Offset(c - flat - left, t + h),
          ], true),
        white,
      );
    }
  }

  @override
  bool shouldRepaint(SummitBackdropPainter old) => old.horizon != horizon || old.yaw != yaw || old.scale != scale || old.place != place;
}
