import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/summit.dart';
import '../services/app_places.dart';
import '../services/summit_live.dart';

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
          child: Semantics(
            button: true,
            child: Material(
              key: const ValueKey('home-summit'),
              color: AppTheme.surface,
              shape: RoundedRectangleBorder(borderRadius: AppTheme.corners, side: BorderSide(color: AppTheme.border)),
              child: InkWell(
                borderRadius: AppTheme.corners,
                onTap: () => AppPlaces.byId('summit').open(context).then((_) => SummitLive.instance.refresh()),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    SizedBox(width: 92, height: 76, child: CustomPaint(painter: _PeakPainter(
                      me: s?.me?.frac,
                      friends: [for (final c in s?.climbers ?? const <SummitClimber>[]) if (c.isFriend && !c.isMe) c.frac],
                      hill: AppTheme.tertiary,
                      top: AppTheme.darkGrey,
                      accent: AppTheme.primary,
                      ring: AppTheme.surface,
                      other: AppTheme.white,
                    ))),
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
          ),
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

class _PeakPainter extends CustomPainter {
  final double? me;
  final List<double> friends;
  final Color hill, top, accent, ring, other;
  const _PeakPainter({required this.me, required this.friends, required this.hill, required this.top, required this.accent, required this.ring, required this.other});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    const peakY = 14.0;
    final peak = Offset(w / 2, peakY);
    canvas.drawPath(Path()..addPolygon([Offset(0, h), peak, Offset(w, h)], true), Paint()..color = hill.withValues(alpha: 0.55));
    final snow = (h - peakY) * 0.3;
    final half = (w / 2) * 0.3;
    canvas.drawPath(Path()..addPolygon([Offset(w / 2 - half, peakY + snow), peak, Offset(w / 2 + half, peakY + snow)], true), Paint()..color = top);
    final pole = Paint()
      ..color = other
      ..strokeWidth = 2;
    canvas.drawLine(peak, Offset(w / 2, 0), pole);
    canvas.drawPath(Path()..addPolygon([Offset(w / 2, 0), Offset(w / 2 + 13, 4.5), Offset(w / 2, 9)], true), Paint()..color = accent);

    // El camino va en zigzag de la base a la cumbre.
    Offset at(double f) {
      final y = h - 6 - (h - 6 - peakY) * f;
      final width = (w / 2) * ((y - peakY) / (h - peakY));
      const turns = 3.0;
      final t = (f * turns) % 2;
      final x = t < 1 ? t * 2 - 1 : 3 - t * 2;
      return Offset(w / 2 + x * width * 0.62, y);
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
        ..color = other.withValues(alpha: 0.35),
    );
    for (final f in friends.take(6)) {
      canvas.drawCircle(at(f.clamp(0, 1)), 3, Paint()..color = other);
    }
    if (me != null) {
      final p = at(me!.clamp(0, 1).toDouble());
      canvas.drawCircle(p, 8, Paint()..color = ring);
      canvas.drawCircle(p, 6, Paint()..color = accent);
    }
  }

  @override
  bool shouldRepaint(_PeakPainter old) => old.me != me || old.friends.length != friends.length || old.accent != accent || old.hill != hill || old.ring != ring || old.other != other;
}
