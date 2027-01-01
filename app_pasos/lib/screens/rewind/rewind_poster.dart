import 'dart:math' as math;
import 'dart:ui' as ui;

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
    final accent = AppTheme.primary;
    final current = shown > 0 ? timeline.outings[shown - 1] : null;
    // Cursor que parpadea dos veces por segundo (24 s de póster).
    final cursor = still || ((progress * 48).floor().isEven);
    // Los totales suben a la par que se dibuja cada recorrido (sin saltos).
    final totals = phase.totals(timeline);
    final rows = <(String, String)>[
      ('SALIDAS', rewindNumber(shown)),
      ('DISTANCIA', '${rewindNumber(totals.km, decimals: 1)} KM'),
      ('TIEMPO EN MOVIMIENTO', rewindHours(totals.seconds.round()).toUpperCase()),
      ('DESNIVEL', '${rewindNumber(totals.elevation.round())} M'),
    ];
    final label = AppTheme.mono(size: 8, color: AppPalette.classic.textFaint);
    final value = AppTheme.mono(
      size: 9,
      weight: FontWeight.w700,
      color: AppPalette.classic.text,
    );

    final poster = Container(
      color: AppPalette.classic.background,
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
                        color: AppPalette.classic.text,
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
                    // La nube de rutas sigue detrás de la cifra final.
                    opacity: 1 - phase.card * 0.45,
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
                            color: AppPalette.classic.text,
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
                          '${rewindNumber(n)} ${n == 1 ? 'SALIDA' : 'SALIDAS'} · ${timeline.periodTag}',
                          style: AppTheme.mono(
                            size: 9,
                            weight: FontWeight.w700,
                            color: AppPalette.classic.text,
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
                            '> ${timeline.dayLabel(current.day)} ${rewindSportTag(current.kind)} ${rewindNumber(current.km, decimals: 1)} KM',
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
                        color: AppPalette.classic.text,
                      ).copyWith(height: 1, letterSpacing: -2),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        timeline.periodTitle,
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
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppPalette.classic.border, width: 0.5),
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
                          color: AppPalette.classic.text,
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
///
/// Mientras se arma, cada salida se dibuja durante una ventana corta y las
/// ventanas se solapan: varias rutas se trazan a la vez, cada una con su punto
/// en la punta, como un video y no una sucesión de cuadros.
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

  /// Parte de [build] que tarda en dibujarse cada salida: con muchas salidas,
  /// unas 6 a la vez; con pocas, cada una se toma su tiempo.
  static double window(int n) => n <= 0 ? 1 : (6 / n).clamp(0.06, 0.45);

  /// Momento (en [build]) en que empieza a dibujarse la salida [i] de [n].
  static double startOf(int i, int n) => n <= 1 ? 0 : i / (n - 1) * (1 - window(n));

  /// Cuánto se ve del trazo de la salida [i] de [n] (0–1, con aceleración
  /// suave al empezar y al terminar).
  double drawn(int i, int n) {
    if (build >= 1) return 1;
    final t = ((build - startOf(i, n)) / window(n)).clamp(0.0, 1.0);
    return Curves.easeInOut.transform(t);
  }

  /// Cuánto hace que terminó de dibujarse la salida [i]: 1 = recién
  /// terminada (en el acento), 0 = ya gris.
  double recent(int i, int n) {
    if (build >= 1) return 0;
    final w = window(n);
    final end = startOf(i, n) + w;
    if (build < end) return 1;
    return 1 - ((build - end) / (w * 1.5)).clamp(0.0, 1.0);
  }

  /// Cuántas salidas de [n] empezaron a dibujarse.
  int shownCount(int n) {
    if (build <= 0 || n == 0) return 0;
    if (build >= 1) return n;
    var lo = 0, hi = n; // primera que aún no empieza
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      startOf(mid, n) < build ? lo = mid + 1 : hi = mid;
    }
    return lo.clamp(1, n);
  }

  /// Totales que se ven: cada salida suma lo que lleva dibujado.
  ({double km, double seconds, double elevation}) totals(RewindTimeline t) {
    final n = t.outings.length;
    if (n == 0) return (km: 0, seconds: 0, elevation: 0);
    if (build >= 1) {
      return (km: t.kmUpTo.last, seconds: t.secondsUpTo.last.toDouble(), elevation: t.elevationUpTo.last.toDouble());
    }
    var km = 0.0, sec = 0.0, elev = 0.0;
    for (var i = 0; i < shownCount(n); i++) {
      final f = drawn(i, n);
      final o = t.outings[i];
      km += o.km * f;
      sec += o.seconds * f;
      elev += o.elevation * f;
    }
    return (km: km, seconds: sec, elevation: elev);
  }
}

/// Lo que no cambia entre cuadros: los recorridos ya convertidos en curvas y
/// medidos, y las etiquetas de los meses. Se calcula una vez por año.
class _PosterGeometry {
  final List<Path?> paths;
  final List<ui.PathMetric?> metrics;
  /// Marcas grandes del anillo (día del período) con su etiqueta, y si la
  /// etiqueta va centrada en el tramo (meses del año) o sobre la marca (días
  /// del mes).
  final List<(int, TextPainter)> labels;
  final bool labelsMid;

  /// Cada cuántos días va una marca fina.
  final int minorStep;

  _PosterGeometry(this.paths, this.metrics, this.labels, this.labelsMid, this.minorStep);

  static final _cache = Expando<_PosterGeometry>();

  static _PosterGeometry of(RewindTimeline t) => _cache[t] ??= _build(t);

  static _PosterGeometry _build(RewindTimeline t) {
    final paths = <Path?>[];
    final metrics = <ui.PathMetric?>[];
    for (final o in t.outings) {
      if (o.shape.length < 2) {
        paths.add(null);
        metrics.add(null);
        continue;
      }
      // Curva suave por los puntos medios (las formas traen ≤ 40 puntos).
      final pts = [for (final (x, y) in o.shape) Offset(x, -y)];
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var j = 1; j < pts.length - 1; j++) {
        final mid = (pts[j] + pts[j + 1]) / 2;
        path.quadraticBezierTo(pts[j].dx, pts[j].dy, mid.dx, mid.dy);
      }
      path.lineTo(pts.last.dx, pts.last.dy);
      final it = path.computeMetrics().iterator;
      paths.add(path);
      metrics.add(it.moveNext() ? it.current : null);
    }
    TextPainter text(String s) => TextPainter(
      text: TextSpan(
        text: s,
        style: AppTheme.mono(size: 6.5, color: AppPalette.classic.textFaint),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    if (t.month != null) {
      // Mes: una marca por día y etiquetas cada semana (1, 8, 15, 22, 29).
      return _PosterGeometry(paths, metrics, [
        for (var d = 0; d < t.days; d += 7) (d, text('${d + 1}')),
      ], false, 1);
    }
    return _PosterGeometry(paths, metrics, [
      for (var m = 0; m < 12; m++)
        (
          DateTime.utc(t.year, m + 1).difference(DateTime.utc(t.year)).inDays,
          text(rewindMonthsShort[m]),
        ),
    ], true, 7);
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

  /// Ángulo del día [day] del año: el 1 de enero arriba, en sentido horario.
  static double _angle(int day, int daysInYear) =>
      day / daysInYear * 2 * math.pi - math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final geo = _PosterGeometry.of(timeline);
    final c = Offset(size.width / 2, size.height / 2);
    final ring = math.min(size.width, size.height) / 2 - 16;
    final r = ring * 0.8;
    final outings = timeline.outings;
    final n = outings.length;
    final shown = phase.shownCount(n);
    final days = math.max(timeline.days, 1);
    final maxKm = math.max(timeline.maxKm, 0.1);
    final grey = AppPalette.classic.text;
    final lit = phase.lit * (1 - phase.cool);

    // Anillo: marcas finas (semanas del año o días del mes) y las grandes
    // con su etiqueta (meses o semanas del mes).
    final tick =
        Paint()
          ..color = AppPalette.classic.borderStrong
          ..strokeWidth = 0.6;
    for (var d = 0; d < days; d += geo.minorStep) {
      final a = _angle(d, days);
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + dir * (ring - 2), c + dir * ring, tick);
    }
    tick.strokeWidth = 1;
    for (final (day, tp) in geo.labels) {
      final a = _angle(day, days);
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + dir * (ring - 6), c + dir * ring, tick);
      final mid = geo.labelsMid ? _angle(day + 15, days) : a;
      final at = c + Offset(math.cos(mid), math.sin(mid)) * (ring + 9);
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }

    // Una marca por salida, más larga cuantos más km; crece al dibujarse.
    final mark = Paint()..strokeWidth = 1.1;
    for (var i = 0; i < shown; i++) {
      final o = outings[i];
      final a = _angle(o.day, days);
      final dir = Offset(math.cos(a), math.sin(a));
      final len = (3 + 12 * math.sqrt(o.km / maxKm)) * (0.3 + 0.7 * phase.drawn(i, n));
      final rec = phase.recent(i, n);
      final base = Color.lerp(grey.withValues(alpha: 0.55), accent, rec)!;
      mark.color = Color.lerp(base, accent, lit)!;
      canvas.drawLine(c + dir * (ring - 10), c + dir * (ring - 10 - len), mark);
    }

    // Rutas: cada una escalada según sus km (las largas llenan el círculo).
    // Primero las ya dibujadas (gris o apagándose), encima las que se trazan.
    final stroke =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round;
    final glow =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..blendMode = BlendMode.plus;
    final dot = Paint();
    final active = <int>[];
    for (var i = 0; i < shown; i++) {
      final path = geo.paths[i];
      if (path == null) continue;
      final f = phase.drawn(i, n);
      if (f < 1) {
        active.add(i);
        continue;
      }
      final o = outings[i];
      final scale = r * (0.45 + 0.55 * math.sqrt(o.km / maxKm));
      final rec = phase.recent(i, n);
      final base = Color.lerp(grey.withValues(alpha: 0.12), accent.withValues(alpha: 0.85), rec)!;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(scale);
      if (rec > 0.25) {
        // Brillo de las recién terminadas, que se apaga con ellas.
        glow
          ..color = accent.withValues(alpha: 0.35 * rec)
          ..strokeWidth = 4 / scale
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.5 / scale);
        canvas.drawPath(path, glow);
      }
      stroke
        ..color = Color.lerp(base, accent.withValues(alpha: 0.75), lit)!
        ..strokeWidth = (rec > 0 ? 1.2 : 0.8 + 0.5 * lit) / scale
        // Las recientes suman su brillo; al encender todas, sin sumar
        // (si no, cientos de rutas naranjas se saturan a blanco).
        ..blendMode = rec > 0 && lit == 0 ? BlendMode.plus : BlendMode.srcOver;
      canvas.drawPath(path, stroke);
      canvas.restore();
      // Punto en la salida de cada recorrido.
      final (sx, sy) = o.shape.first;
      dot.color = grey.withValues(alpha: 0.35 + 0.4 * rec);
      canvas.drawCircle(c + Offset(sx, -sy) * scale, 0.9, dot);
    }

    // Las que se están trazando: brillo, trazo en acento y punto blanco en la punta.
    for (final i in active) {
      final metric = geo.metrics[i];
      if (metric == null) continue;
      final o = outings[i];
      final f = phase.drawn(i, n);
      final scale = r * (0.45 + 0.55 * math.sqrt(o.km / maxKm));
      final len = metric.length * f;
      if (len <= 0) continue;
      final part = metric.extractPath(0, len);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(scale);
      glow
        ..color = accent.withValues(alpha: 0.55)
        ..strokeWidth = 5 / scale
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 / scale);
      canvas.drawPath(part, glow);
      stroke
        ..color = accent
        ..strokeWidth = 1.6 / scale
        ..blendMode = BlendMode.plus;
      canvas.drawPath(part, stroke);
      canvas.restore();
      final tip = metric.getTangentForOffset(len)?.position;
      if (tip != null) {
        final at = c + tip * scale;
        dot.color = accent.withValues(alpha: 0.6);
        dot.maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
        canvas.drawCircle(at, 4, dot);
        dot
          ..maskFilter = null
          ..color = grey;
        canvas.drawCircle(at, 2, dot);
      }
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
