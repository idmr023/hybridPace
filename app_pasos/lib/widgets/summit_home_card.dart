import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/summit.dart';
import '../services/app_places.dart';
import '../services/summit_live.dart';
import '../utils/summit_place.dart';
import 'motion.dart';
import 'summit_backdrop.dart';

/// La expedición de la semana en Inicio: la montaña en pequeño, con dónde vas tú
/// (y tus amigos) y quién está justo arriba. Tocarlo abre La Expedición.
class SummitHomeCard extends StatelessWidget {
  const SummitHomeCard({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SummitState?>(
      valueListenable: SummitLive.instance.state,
      builder: (context, s, _) {
        final (title, detail) = summitHomeLines(s);
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: PressScale(child: Semantics(
            button: true,
            child: Material(
              key: const ValueKey('home-summit'),
              color: AppTheme.surface,
              shape: RoundedRectangleBorder(borderRadius: AppTheme.corners, side: BorderSide(color: AppTheme.border)),
              child: InkWell(
                borderRadius: AppTheme.corners,
                onTap: () => AppPlaces.byId('summit').open(context).then((_) => SummitLive.instance.refresh()),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    ClipRRect(
                      borderRadius: AppTheme.corners,
                      child: SizedBox(
                        width: 96,
                        height: 88,
                        child: CustomPaint(
                          painter: _PeakPainter(
                            place: SummitPlace.of(s?.mountain.key ?? 'huascaran', s?.mountain.kind ?? 'nevado'),
                            zones: [for (final z in s?.mountain.zones ?? const <SummitZone>[]) (z.to, z.kind)],
                            me: s?.me?.frac,
                            friends: [for (final c in s?.climbers ?? const <SummitClimber>[]) if (c.isFriend && !c.isMe) c.frac],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title, style: AppTheme.titleLarge.copyWith(fontSize: 19)),
                        if (detail.isNotEmpty) ...[const SizedBox(height: 4), Text(detail, style: AppTheme.bodyLarge.copyWith(fontSize: 16, height: 1.3))],
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          )),
        );
      },
    );
  }
}

/// Título y detalle de la tarjeta de la expedición.
(String, String) summitHomeLines(SummitState? s) {
  if (s == null) return ('La Expedición', 'Entrena y sube la montaña de la semana');
  final me = s.me;
  final name = s.mountain.expedition;
  if (me == null) return (name, 'Entrena y sube con tus amigos');
  if (s.lastWeek != null) return ('Tienes un premio por cobrar', 'Hiciste cumbre la semana pasada');
  if (s.canClaim) return ('¡Hiciste cumbre!', 'Cobra tu premio de la $name');
  if (me.summited) return ('Hiciste cumbre', s.next == null ? name : 'El lunes: ${s.next!.expedition}');
  if (me.frac <= 0) return (name, 'Entrena hoy y empieza a subir');
  final rival = s.rival;
  final rivalLine = rival == null || rival.gapM <= 0 || rival.name.isEmpty ? '' : ' ${rival.name.split(' ').first} va ${rival.gapM} ${rival.gapM == 1 ? 'metro' : 'metros'} más arriba.';
  return (name, 'Vas al ${(me.frac * 100).floor()} %.$rivalLine');
}

/// La montaña en pequeño, con el cielo y el suelo de su lugar.
class _PeakPainter extends CustomPainter {
  final SummitPlace place;

  /// Hasta dónde llega cada tramo y de qué tipo es.
  final List<(double, String)> zones;
  final double? me;
  final List<double> friends;
  const _PeakPainter({required this.place, required this.zones, required this.me, required this.friends});

  static const _other = Color(0xFF141415);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    SummitBackdropPainter(place: place, horizon: h * 0.78, yaw: 1, scale: 0.26).paint(canvas, size);
    const peakY = 18.0;
    final base = h - 6;
    final peak = Offset(w / 2, peakY);
    final half = w * 0.4;
    double yAt(double f) => base - (base - peakY) * f;
    double halfAt(double f) => half * (1 - f) + 2 * f;
    var from = 0.0;
    for (final (to, kind) in zones.isEmpty ? const [(0.5, 'base'), (1.0, 'pared')] : zones) {
      canvas.drawPath(
        Path()..addPolygon([Offset(w / 2 - halfAt(from), yAt(from)), Offset(w / 2 - halfAt(to), yAt(to)), Offset(w / 2 + halfAt(to), yAt(to)), Offset(w / 2 + halfAt(from), yAt(from))], true),
        Paint()..color = place.zone(kind),
      );
      from = to;
    }
    canvas.drawLine(
      peak,
      Offset(w / 2, 5),
      Paint()
        ..color = _other
        ..strokeWidth = 2,
    );
    canvas.drawPath(Path()..addPolygon([Offset(w / 2, 4), Offset(w / 2 + 12, 8.5), Offset(w / 2, 13)], true), Paint()..color = AppTheme.brand);

    // El camino va en zigzag de la base a la cumbre.
    Offset at(double f) {
      const turns = 3.0;
      final t = (f * turns) % 2;
      final x = t < 1 ? t * 2 - 1 : 3 - t * 2;
      return Offset(w / 2 + x * halfAt(f) * 0.62, yAt(f) - 4 * (1 - f));
    }

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i <= 60; i++) {
      final p = at(i / 60);
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.7),
    );
    for (final f in friends.take(6)) {
      final p = at(f.clamp(0.0, 1.0));
      canvas
        ..drawCircle(p, 4, Paint()..color = Colors.white)
        ..drawCircle(p, 2.8, Paint()..color = _other);
    }
    if (me != null) {
      final p = at(me!.clamp(0.0, 1.0));
      canvas
        ..drawCircle(p, 8, Paint()..color = Colors.white)
        ..drawCircle(p, 6, Paint()..color = AppTheme.brand);
    }
  }

  @override
  bool shouldRepaint(_PeakPainter old) => old.me != me || old.friends.length != friends.length || old.place != place || old.zones.length != zones.length;
}
