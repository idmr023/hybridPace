import 'dart:math' as math;
import 'dart:ui';

/// Geometría de la montaña de La Expedición (lógica pura, sin widgets): dónde cae cada
/// altura dentro del dibujo y cómo se reparten los escaladores para que no se
/// tapen. Test: `test/summit_layout_test.dart`.
class SummitLayout {
  final Size size;

  /// Tamaño de un avatar en el dibujo.
  final Size avatar;

  /// Aire arriba (bandera) y abajo (suelo).
  final double top;
  final double bottom;

  const SummitLayout({required this.size, this.avatar = const Size(30, 48), this.top = 66, this.bottom = 14});

  double get baseY => size.height - bottom;
  double get peakY => top;
  double get centerX => size.width / 2;

  /// Altura en pantalla de una fracción de la subida (0 = base, 1 = cumbre).
  double yOf(double frac) => baseY - frac.clamp(0.0, 1.0) * (baseY - peakY);

  /// Medio ancho de la montaña a esa altura.
  double halfWidthAt(double frac) {
    final f = frac.clamp(0.0, 1.0);
    return size.width * (0.48 * (1 - f) + 0.035 * f);
  }

  /// Punto del sendero (zigzag) a esa altura.
  Offset trail(double frac) {
    final f = frac.clamp(0.0, 1.0);
    return Offset(centerX + math.sin(f * math.pi * 4) * halfWidthAt(f) * 0.55, yOf(f));
  }

  /// Silueta de la montaña.
  Path outline() => Path()
    ..moveTo(centerX - halfWidthAt(0), baseY)
    ..lineTo(centerX - halfWidthAt(0.5) * 1.12, yOf(0.5))
    ..lineTo(centerX - halfWidthAt(0.56) * 0.86, yOf(0.56))
    ..lineTo(centerX, peakY)
    ..lineTo(centerX + halfWidthAt(0.62) * 0.9, yOf(0.62))
    ..lineTo(centerX + halfWidthAt(0.5) * 1.1, yOf(0.46))
    ..lineTo(centerX + halfWidthAt(0), baseY)
    ..close();

  /// Posición de los pies de cada escalador, en el mismo orden que [fracs].
  /// Cada uno va en el sendero a su altura; si ahí ya hay alguien, se corre a
  /// un lado (alrededor de la montaña) hasta encontrar sitio.
  List<Offset> place(List<double> fracs) {
    final order = List<int>.generate(fracs.length, (i) => i)..sort((a, b) => fracs[b].compareTo(fracs[a]));
    final placed = <Offset>[];
    final out = List<Offset>.filled(fracs.length, Offset.zero);
    final stepX = avatar.width * 0.9;
    final minX = avatar.width / 2;
    final maxX = size.width - avatar.width / 2;
    // `gap` = separación mínima entre dos que están a la misma altura.
    bool free(Offset p, double gap) =>
        placed.every((q) => (q.dx - p.dx).abs() >= gap - 0.01 || (q.dy - p.dy).abs() >= avatar.height * 0.55);

    for (final i in order) {
      final at = trail(fracs[i]);
      final home = Offset(at.dx.clamp(minX, maxX), at.dy);
      var spot = home;
      // Primero hacia el lado con más montaña; luego se alterna. Si la fila se
      // llena, se aprietan (medio avatar de separación) antes que taparse.
      final dir = home.dx <= centerX ? 1.0 : -1.0;
      search:
      for (final gap in [stepX, stepX / 2]) {
        for (var k = 0; k <= 60; k++) {
          final side = k.isOdd ? dir : -dir;
          final candidate = Offset(home.dx + side * ((k + 1) ~/ 2) * gap, home.dy);
          if (candidate.dx < minX || candidate.dx > maxX) continue;
          if (free(candidate, gap)) {
            spot = candidate;
            break search;
          }
        }
      }
      placed.add(spot);
      out[i] = spot;
    }
    return out;
  }
}
