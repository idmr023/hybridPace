import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/summit.dart';
import '../utils/summit_layout.dart';
import 'climber_avatar.dart';

/// Color plano de cada tipo de tramo.
const summitZoneColors = <String, Color>{
  'base': Color(0xFF3B4A36),
  'calor': Color(0xFF8A5A2B),
  'lluvia': Color(0xFF2B5D4F),
  'frio': Color(0xFF4A5A70),
  'nieve': Color(0xFFC9D3DE),
  'pared': Color(0xFF55555A),
};

Color summitZoneColor(String kind) => summitZoneColors[kind] ?? const Color(0xFF3B4A36);

/// "6768" → "6.768"
String summitMeters(int m) {
  final s = m.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return buf.toString();
}

ClimberMood summitMood(SummitClimber c) =>
    c.fatigued ? ClimberMood.tired : (c.suffering ? ClimberMood.suffering : ClimberMood.ok);

/// La montaña de la semana con sus tramos y todos los que la suben, cada uno a
/// su altura. Tocar a alguien llama a [onTap].
class SummitMountainView extends StatelessWidget {
  final SummitMountain mountain;
  final List<SummitClimber> climbers;
  final ValueChanged<SummitClimber> onTap;
  final double height;

  const SummitMountainView({
    super.key,
    required this.mountain,
    required this.climbers,
    required this.onTap,
    this.height = 480,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: LayoutBuilder(builder: (context, box) {
        final layout = SummitLayout(size: Size(box.maxWidth, height));
        final spots = layout.place([for (final c in climbers) c.frac]);
        // Yo voy al final para quedar encima de los demás.
        final order = [
          for (var i = 0; i < climbers.length; i++)
            if (!climbers[i].isMe) i,
          for (var i = 0; i < climbers.length; i++)
            if (climbers[i].isMe) i,
        ];
        final needed = {for (final z in mountain.zones) if (z.gear != null) z.gear!.id};
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: CustomPaint(painter: _MountainPainter(layout: layout, zones: mountain.zones))),
          for (final z in mountain.zones)
            Positioned(
              left: 8,
              top: layout.yOf(z.to) + 4,
              child: Text(z.label.toUpperCase(), style: AppTheme.mono(size: 9, color: AppTheme.grey)),
            ),
          for (final z in mountain.zones)
            Positioned(
              right: 8,
              top: layout.yOf(z.to) + 4,
              child: Text('${summitMeters(z.toM)} m', style: AppTheme.mono(size: 9, color: AppTheme.grey)),
            ),
          for (final i in order) _climber(layout, climbers[i], spots[i], needed),
        ]);
      }),
    );
  }

  Widget _climber(SummitLayout layout, SummitClimber c, Offset feet, Set<String> needed) {
    final size = layout.avatar;
    return Positioned(
      left: feet.dx - size.width / 2,
      top: feet.dy - size.height - (c.isMe ? 14 : 0),
      child: GestureDetector(
        key: ValueKey('climber_${c.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(c),
        child: Semantics(
          label: '${c.isMe ? 'Tú' : c.name}, ${summitMeters(c.altitudeM)} metros',
          button: true,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (c.isMe)
              Container(
                height: 12,
                margin: const EdgeInsets.only(bottom: 2),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(AppTheme.radiusSmall)),
                child: Text('TÚ', style: AppTheme.mono(size: 8, color: AppTheme.palette.isLight ? Colors.white : Colors.black).copyWith(fontWeight: FontWeight.w700, height: 1)),
              ),
            ClimberAvatar(
              look: c.look,
              stage: c.stage,
              height: size.height,
              gear: c.gear.where(needed.contains).toSet(),
              mood: summitMood(c),
              flag: c.summited,
            ),
          ]),
        ),
      ),
    );
  }
}

class _MountainPainter extends CustomPainter {
  final SummitLayout layout;
  final List<SummitZone> zones;
  _MountainPainter({required this.layout, required this.zones});

  @override
  void paint(Canvas canvas, Size size) {
    // Tramos, recortados a la silueta.
    canvas.save();
    canvas.clipPath(layout.outline());
    for (final z in zones) {
      canvas.drawRect(
        Rect.fromLTRB(0, layout.yOf(z.to), size.width, layout.yOf(z.from) + 0.5),
        Paint()..color = summitZoneColor(z.kind),
      );
    }
    canvas.restore();

    // Límite de cada tramo: ahí está el campamento.
    final rule = Paint()
      ..color = AppTheme.borderStrong
      ..strokeWidth = 1;
    for (final z in zones) {
      if (z.to >= 1) continue;
      final y = layout.yOf(z.to);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), rule);
    }

    // Sendero en zigzag hasta la cumbre.
    final trail = Path();
    for (var i = 0; i <= 60; i++) {
      final p = layout.trail(i / 60);
      i == 0 ? trail.moveTo(p.dx, p.dy) : trail.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      trail,
      Paint()
        ..color = AppTheme.white.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Carpas de los campamentos.
    for (final z in zones) {
      if (z.to >= 1) continue;
      final p = layout.trail(z.to);
      canvas.drawPath(
        Path()
          ..moveTo(p.dx - 6, p.dy)
          ..lineTo(p.dx, p.dy - 9)
          ..lineTo(p.dx + 6, p.dy)
          ..close(),
        Paint()..color = AppTheme.white,
      );
    }

    // Bandera de la cumbre.
    final peak = Offset(layout.centerX, layout.peakY);
    canvas.drawLine(peak, peak.translate(0, -20), Paint()..color = AppTheme.white..strokeWidth = 1.5);
    canvas.drawPath(
      Path()
        ..moveTo(peak.dx + 0.75, peak.dy - 20)
        ..lineTo(peak.dx + 14, peak.dy - 15.5)
        ..lineTo(peak.dx + 0.75, peak.dy - 11)
        ..close(),
      Paint()..color = AppTheme.brand,
    );
  }

  @override
  bool shouldRepaint(_MountainPainter old) => old.layout.size != layout.size || old.zones != zones;
}
