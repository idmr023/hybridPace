import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../utils/rewind_slides.dart';

/// Póster «año en movimiento» del Rewind: un anillo con los meses y, dentro,
/// los recorridos del año uno encima de otro. Se arma salida a salida (la
/// nueva en el color de acento, las anteriores se apagan a gris) mientras los
/// contadores suben; al final todo se enciende y cierra con los kilómetros.
///
/// Se dibuja en un lienzo fijo de 360×640 escalado, para que el PNG que se
/// comparte salga igual en cualquier pantalla.
class RewindPoster extends StatelessWidget {
  final RewindTimeline timeline;

  /// Avance de la animación, de 0 a 1 (ver [RewindPosterPhase]).
  final double progress;

  /// true = póster terminado y quieto (la tarjeta para compartir).
  final bool still;

  const RewindPoster({
    super.key,
    required this.timeline,
    this.progress = 1,
    this.still = false,
  });

  @override
  Widget build(BuildContext context) {
    final phase =
        still ? RewindPosterPhase.still : RewindPosterPhase.at(progress);
    final n = timeline.outings.length;
    final shown = phase.shownCount(n);
    final last = shown - 1;
    final accent = AppTheme.primary;
    final current = last >= 0 ? timeline.outings[last] : null;
    // Cursor que parpadea dos veces por segundo (24 s de póster).
    final cursor = still || ((progress * 48).floor().isEven);
    final rows = <(String, String)>[
      ('SALIDAS', rewindNumber(shown)),
      (
        'DISTANCIA',
        '${rewindNumber(last >= 0 ? timeline.kmUpTo[last] : 0, decimals: 1)} KM',
      ),
      (
        'TIEMPO EN MOVIMIENTO',
        rewindHours(last >= 0 ? timeline.secondsUpTo[last] : 0).toUpperCase(),
      ),
      (
        'DESNIVEL',
        '${rewindNumber(last >= 0 ? timeline.elevationUpTo[last] : 0)} M',
      ),
    ];
    final label = AppTheme.mono(size: 8, color: AppTheme.darkGrey);
    final value = AppTheme.mono(
      size: 9,
      weight: FontWeight.w700,
      color: AppTheme.white,
    );

    final poster = Container(
      color: AppTheme.background,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cabecera: sello con iniciales, nombre y lugar; mejor marca.
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  border: Border.all(color: accent),
                  borderRadius: AppTheme.corners,
                ),
                child: Text(
                  timeline.initials,
                  style: AppTheme.mono(
                    size: 13,
                    weight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      timeline.name.isEmpty ? 'HybridPace' : timeline.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.mono(
                        size: 11,
                        weight: FontWeight.w700,
                        color: AppTheme.white,
                      ),
                    ),
                    if (timeline.place.isNotEmpty)
                      Text(
                        timeline.place.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: label,
                      ),
                  ],
                ),
              ),
              if (timeline.best != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(timeline.best!.$1, style: label),
                    Text(
                      timeline.best!.$2,
                      style: AppTheme.mono(
                        size: 11,
                        weight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          // Anillo de meses con las rutas.
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: Opacity(
                    opacity: 1 - phase.card * 0.75,
                    child: CustomPaint(
                      painter: _PosterPainter(
                        timeline: timeline,
                        phase: phase,
                        accent: accent,
                      ),
                    ),
                  ),
                ),
                if (phase.card > 0)
                  Opacity(
                    opacity: phase.card,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          rewindNumber(timeline.kmUpTo.last, decimals: 1),
                          style: AppTheme.mono(
                            size: 38,
                            weight: FontWeight.w700,
                            color: AppTheme.white,
                          ),
                        ),
                        Text(
                          'KILÓMETROS',
                          style: AppTheme.mono(
                            size: 12,
                            weight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '${rewindNumber(n)} ${n == 1 ? 'SALIDA' : 'SALIDAS'} · ${timeline.year}',
                          style: AppTheme.mono(
                            size: 9,
                            weight: FontWeight.w700,
                            color: AppTheme.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text('HYBRIDPACE', style: label),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Opacity(
            opacity: 1 - phase.card * 0.75,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Última salida dibujada.
                SizedBox(
                  height: 12,
                  child:
                      current == null
                          ? null
                          : Text(
                            '> ${rewindDayLabel(timeline.year, current.day)} ${rewindSportTag(current.kind)} ${rewindNumber(current.km, decimals: 1)} KM',
                            style: AppTheme.mono(size: 8, color: accent),
                          ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      '${timeline.year}',
                      style: AppTheme.mono(
                        size: 54,
                        weight: FontWeight.w700,
                        color: AppTheme.white,
                      ).copyWith(height: 1, letterSpacing: -2),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'AÑO EN\nMOVIMIENTO',
                        style: AppTheme.mono(
                          size: 15,
                          weight: FontWeight.w700,
                          color: accent,
                        ).copyWith(height: 1.05),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final (k, v) in rows)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppTheme.border, width: 0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Text(k, style: label)),
                        Text(v, style: value),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'SALIR/SUDAR/VOLVER/',
                        style: AppTheme.mono(
                          size: 13,
                          weight: FontWeight.w700,
                          color: AppTheme.white,
                        ),
                      ),
                      Text(
                        'OTRA VEZ',
                        style: AppTheme.mono(
                          size: 13,
                          weight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Container(
                        width: 7,
                        height: 13,
                        color: cursor ? accent : Colors.transparent,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return FittedBox(
      child: SizedBox(
        width: 360,
        height: 640,
        // Material: estilo de texto propio también fuera de un Scaffold.
        // Sin escalado de texto: el lienzo es fijo y se escala entero.
        child: MediaQuery.withNoTextScaling(
          child: Material(
            type: MaterialType.transparency,
            child: Opacity(opacity: phase.fade, child: poster),
          ),
        ),
      ),
    );
  }
}

/// En qué parte de la animación va el póster para un avance de 0 a 1:
/// se arma (0–0,72), se enciende (–0,80), se apaga a gris (–0,86) y aparece
/// la cifra de kilómetros (–1).
class RewindPosterPhase {
  /// Cuánto de la lista de salidas se dibujó (0–1).
  final double build;

  /// Todas las rutas en el acento (0–1).
  final double lit;

  /// Las rutas vuelven a gris (0–1).
  final double cool;

  /// La cifra final (0–1); el póster se atenúa detrás.
  final double card;

  /// Aparición del póster al empezar.
  final double fade;

  const RewindPosterPhase(
    this.build,
    this.lit,
    this.cool,
    this.card,
    this.fade,
  );

  /// Terminado y quieto: todo dibujado y medio encendido, sin la cifra.
  static const still = RewindPosterPhase(1, 0.55, 0, 0, 1);

  static double _span(double p, double from, double to) =>
      ((p - from) / (to - from)).clamp(0.0, 1.0);

  factory RewindPosterPhase.at(double p) => RewindPosterPhase(
    _span(p, 0.02, 0.72),
    _span(p, 0.72, 0.76),
    _span(p, 0.80, 0.86),
    Curves.easeOut.transform(_span(p, 0.88, 0.94)),
    _span(p, 0, 0.02),
  );

  /// Cuántas salidas de [n] se ven (la última se está dibujando).
  int shownCount(int n) => build <= 0 ? 0 : (build * n).ceil().clamp(0, n);

  /// Cuánto del trazo de la última salida se ve (0–1).
  double headFraction(int n) {
    if (build >= 1 || n == 0) return 1;
    final f = build * n;
    final frac = f - f.floor();
    return frac == 0 ? 1 : frac;
  }
}

class _PosterPainter extends CustomPainter {
  final RewindTimeline timeline;
  final RewindPosterPhase phase;
  final Color accent;

  _PosterPainter({
    required this.timeline,
    required this.phase,
    required this.accent,
  });

  static const _months = [
    'ENE',
    'FEB',
    'MAR',
    'ABR',
    'MAY',
    'JUN',
    'JUL',
    'AGO',
    'SEP',
    'OCT',
    'NOV',
    'DIC',
  ];
  // Salidas recientes que siguen en el color de acento mientras se apagan.
  static const _trail = 8;

  /// Ángulo del día [day] del año: el 1 de enero arriba, en sentido horario.
  static double _angle(int day, int daysInYear) =>
      day / daysInYear * 2 * math.pi - math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final ring = math.min(size.width, size.height) / 2 - 16;
    final r = ring * 0.8;
    final outings = timeline.outings;
    final n = outings.length;
    final shown = phase.shownCount(n);
    final days =
        DateTime.utc(
          timeline.year,
          12,
          31,
        ).difference(DateTime.utc(timeline.year)).inDays +
        1;
    final maxKm = math.max(timeline.maxKm, 0.1);
    final grey = AppTheme.white;

    // Anillo: marcas finas de semana y los meses.
    final tick =
        Paint()
          ..color = AppTheme.borderStrong
          ..strokeWidth = 0.6;
    for (var d = 0; d < days; d += 7) {
      final a = _angle(d, days);
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + dir * (ring - 2), c + dir * ring, tick);
    }
    for (var m = 0; m < 12; m++) {
      final day =
          DateTime.utc(
            timeline.year,
            m + 1,
          ).difference(DateTime.utc(timeline.year)).inDays;
      final a = _angle(day, days);
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + dir * (ring - 6),
        c + dir * ring,
        tick..strokeWidth = 1,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: _months[m],
          style: AppTheme.mono(size: 6.5, color: AppTheme.darkGrey),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final mid = _angle(day + 15, days);
      final at = c + Offset(math.cos(mid), math.sin(mid)) * (ring + 9);
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }

    // Una marca por salida, más larga cuantos más km.
    final mark = Paint()..strokeWidth = 1.1;
    for (var i = 0; i < shown; i++) {
      final o = outings[i];
      final a = _angle(o.day, days);
      final dir = Offset(math.cos(a), math.sin(a));
      final len = 3 + 12 * math.sqrt(o.km / maxKm);
      final age = shown - 1 - i;
      mark.color =
          age == 0 && phase.build < 1
              ? accent
              : Color.lerp(
                grey.withValues(alpha: 0.55),
                accent,
                phase.lit * (1 - phase.cool),
              )!;
      canvas.drawLine(c + dir * (ring - 10), c + dir * (ring - 10 - len), mark);
    }

    // Rutas: cada una escalada según sus km (las largas llenan el círculo).
    final stroke =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round;
    final dot = Paint();
    final head = phase.headFraction(n);
    for (var i = 0; i < shown; i++) {
      final o = outings[i];
      if (o.shape.isEmpty) continue;
      final age = shown - 1 - i;
      final scale = r * (0.45 + 0.55 * math.sqrt(o.km / maxKm));
      final isHead = age == 0 && phase.build < 1;
      final count =
          isHead ? math.max(2, (o.shape.length * head).ceil()) : o.shape.length;
      final path = Path();
      for (var j = 0; j < count; j++) {
        final (x, y) = o.shape[j];
        final p = c + Offset(x, -y) * scale;
        j == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      // Color: la nueva en acento, las recientes se apagan, las viejas grises.
      final recent = age < _trail ? (1 - age / _trail) * (1 - phase.lit) : 0.0;
      final base =
          Color.lerp(
            grey.withValues(alpha: 0.13),
            accent.withValues(alpha: 0.9),
            recent,
          )!;
      final lit = phase.lit * (1 - phase.cool);
      stroke
        ..color = Color.lerp(base, accent.withValues(alpha: 0.5), lit)!
        ..strokeWidth = isHead ? 1.6 : (recent > 0 ? 1.2 : 0.8);
      canvas.drawPath(path, stroke);
      // Punto blanco en la salida de cada recorrido; en la nueva, en la punta.
      final (sx, sy) = isHead ? o.shape[count - 1] : o.shape.first;
      dot.color = grey.withValues(alpha: isHead ? 1 : 0.5);
      canvas.drawCircle(c + Offset(sx, -sy) * scale, isHead ? 2.2 : 0.9, dot);
    }
  }

  @override
  bool shouldRepaint(_PosterPainter old) =>
      old.phase.build != phase.build ||
      old.phase.lit != phase.lit ||
      old.phase.cool != phase.cool ||
      old.accent != accent ||
      old.timeline != timeline;
}
