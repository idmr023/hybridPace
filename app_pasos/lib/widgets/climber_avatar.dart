import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/climber_look.dart';
import 'summit_3d_view.dart';

/// Cómo está el avatar: bien, sufriendo un tramo sin su pieza, o cansado por
/// llevar días sin entrenar.
enum ClimberMood { ok, suffering, tired }

/// Avatar de La Expedición, dibujado por código con formas planas (sin imágenes,
/// sombras ni degradados). El cuerpo cambia con [stage] (0 = fuera de forma,
/// 4 = en plena forma) y lleva encima las piezas de [gear] (ids de la tienda).
class ClimberAvatar extends StatelessWidget {
  final ClimberLook look;
  final int stage;
  final double height;
  final Set<String> gear;
  final ClimberMood mood;

  /// Con la bandera de la cumbre en la mano.
  final bool flag;

  /// Solo la cabeza (para elegir cara y peinado).
  final bool headOnly;

  const ClimberAvatar({
    super.key,
    required this.look,
    this.stage = 2,
    this.height = 96,
    this.gear = const {},
    this.mood = ClimberMood.ok,
    this.flag = false,
    this.headOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: headOnly ? height : height * 0.62,
      height: height,
      child: CustomPaint(
        painter: _ClimberPainter(look: look, stage: stage.clamp(0, 4), gear: gear, mood: mood, flag: flag, headOnly: headOnly),
      ),
    );
  }
}

class _ClimberPainter extends CustomPainter {
  final ClimberLook look;
  final int stage;
  final Set<String> gear;
  final ClimberMood mood;
  final bool flag;
  final bool headOnly;

  _ClimberPainter({
    required this.look,
    required this.stage,
    required this.gear,
    required this.mood,
    required this.flag,
    required this.headOnly,
  });

  // Medidas en una rejilla de 62 × 100.
  static const _shoulder = [13.0, 14.0, 15.5, 17.0, 18.5];
  static const _waist = [15.5, 13.5, 12.0, 11.0, 10.5];
  static const _arm = [5.0, 5.5, 6.2, 7.0, 8.0];
  static const _leg = [7.0, 7.2, 7.6, 8.2, 8.8];
  static const _ink = Color(0xFF141415);
  static const _trousers = Color(0xFF3A3A3E);

  Paint _fill(Color c) => Paint()..color = c;
  Paint _line(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (headOnly) {
      // La cabeza (de y = 2 a y = 36) llena el cuadro.
      final k = size.height / 34;
      canvas.scale(k);
      canvas.translate(17 - 31, -2);
    } else {
      canvas.scale(size.height / 100);
      if (mood == ClimberMood.tired) {
        // Encorvado hacia delante.
        canvas.translate(31, 96);
        canvas.rotate(0.13);
        canvas.translate(-31, -96);
      }
    }
    const cx = 31.0;
    if (!headOnly) _body(canvas, cx);
    _head(canvas, cx);
    if (!headOnly) _marks(canvas, cx);
    canvas.restore();
  }

  void _body(Canvas canvas, double cx) {
    final coat = gear.contains('gear_abrigo');
    final sh = _shoulder[stage] + (coat ? 1.5 : 0);
    final wa = _waist[stage] + (coat ? 1.5 : 0);
    final arm = _arm[stage] + (coat ? 1 : 0);
    final leg = _leg[stage];
    final clothes = look.clothes;

    // Piernas y zapatillas.
    for (final side in [-1.0, 1.0]) {
      final x = cx + side * (wa - leg / 2 - 0.5).clamp(leg / 2, 20);
      canvas.drawRect(Rect.fromLTWH(x - leg / 2, 63, leg, 31), _fill(_trousers));
      canvas.drawRect(Rect.fromLTWH(x - leg / 2 - (side < 0 ? 2 : 0), 94, leg + 2, 4), _fill(AppPalette.classic.text));
      if (gear.contains('gear_crampones')) {
        final spikes = Path();
        for (var i = 0; i < 3; i++) {
          final sx = x - leg / 2 + 1 + i * (leg / 2.4);
          spikes
            ..moveTo(sx, 98)
            ..lineTo(sx + 1.4, 100)
            ..lineTo(sx + 2.8, 98)
            ..close();
        }
        canvas.drawPath(spikes, _fill(AppPalette.classic.textSoft));
      }
    }

    // Brazos: el de la bandera va arriba.
    final armPaint = _line(clothes, arm);
    canvas.drawLine(Offset(cx - sh + arm / 2, 39), Offset(cx - sh - 2, 58), armPaint);
    canvas.drawCircle(Offset(cx - sh - 2, 60), arm / 2 + 0.4, _fill(look.skinColor));
    if (flag) {
      canvas.drawLine(Offset(cx + sh - arm / 2, 39), Offset(cx + sh + 5, 24), armPaint);
      canvas.drawCircle(Offset(cx + sh + 5.5, 22.5), arm / 2 + 0.4, _fill(look.skinColor));
      canvas.drawLine(Offset(cx + sh + 6, 30), Offset(cx + sh + 6, 2), _line(AppPalette.classic.text, 1.4));
      canvas.drawPath(
        Path()
          ..moveTo(cx + sh + 6.6, 2.5)
          ..lineTo(cx + sh + 6.6, 12)
          ..lineTo(cx + sh - 6, 7.2)
          ..close(),
        _fill(AppTheme.brand),
      );
    } else {
      canvas.drawLine(Offset(cx + sh - arm / 2, 39), Offset(cx + sh + 2, 58), armPaint);
      canvas.drawCircle(Offset(cx + sh + 2, 60), arm / 2 + 0.4, _fill(look.skinColor));
    }

    // Cuello y torso.
    canvas.drawRect(Rect.fromLTWH(cx - 3.5, 30, 7, 6), _fill(look.skinColor));
    final torso = Path()
      ..moveTo(cx - sh, 36)
      ..lineTo(cx + sh, 36)
      ..lineTo(cx + wa, 65)
      ..lineTo(cx - wa, 65)
      ..close();
    canvas.drawPath(torso, _fill(clothes));
    if (coat) {
      // Cierre del abrigo y bufanda.
      canvas.drawLine(Offset(cx, 40), Offset(cx, 65), _line(_ink, 1.2));
      canvas.drawRect(Rect.fromLTWH(cx - 7, 32.5, 14, 5), _fill(AppPalette.classic.text));
      canvas.drawRect(Rect.fromLTWH(cx + 2, 36, 4.5, 9), _fill(AppPalette.classic.text));
    }
    if (gear.contains('gear_cuerda')) {
      // Cuerda terciada.
      final rope = _line(AppPalette.classic.gold, 2);
      canvas.drawLine(Offset(cx - sh + 2, 37), Offset(cx + wa - 2, 62), rope);
      canvas.drawLine(Offset(cx - sh + 5.5, 37), Offset(cx + wa + 0.5, 59), rope);
    }
  }

  void _head(Canvas canvas, double cx) {
    const cy = 19.0;
    const r = 12.0;
    final hair = _fill(look.hairTint);
    final head = Rect.fromCircle(center: Offset(cx, cy), radius: r);

    // Capucha del impermeable, por detrás.
    if (gear.contains('gear_impermeable')) {
      canvas.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: r + 3), math.pi * 0.9, math.pi * 1.2, true, _fill(look.clothes));
    }
    // Pelo que cae por detrás de la cara.
    if (look.hair == 3) {
      canvas.drawRect(Rect.fromLTWH(cx - r - 1, cy - 2, 5.5, 17), hair);
      canvas.drawRect(Rect.fromLTWH(cx + r - 4.5, cy - 2, 5.5, 17), hair);
    }
    if (look.hair == 4) canvas.drawCircle(Offset(cx, cy - r - 2.5), 4.6, hair);

    canvas.drawCircle(Offset(cx, cy), r, _fill(look.skinColor));

    // Pelo por delante.
    final cap = Rect.fromCircle(center: Offset(cx, cy), radius: r + 0.8);
    switch (look.hair) {
      case 1:
      case 3:
      case 4:
        canvas.drawArc(cap, math.pi * 1.08, math.pi * 0.84, false, hair);
      case 2:
        canvas.drawArc(cap, math.pi * 1.08, math.pi * 0.84, false, hair);
        canvas.drawPath(
          Path()
            ..moveTo(cx - 4, cy - r + 1)
            ..lineTo(cx + 9, cy - r - 5.5)
            ..lineTo(cx + 10, cy - r + 3)
            ..close(),
          hair,
        );
      case 5:
        for (var i = 0; i < 6; i++) {
          final a = math.pi * (1.06 + i * 0.176);
          canvas.drawCircle(Offset(cx + math.cos(a) * (r - 0.5), cy + math.sin(a) * (r - 0.5)), 4.4, hair);
        }
        canvas.drawCircle(Offset(cx, cy - r + 2.5), 5, hair);
    }

    // Gorro con visera (va sobre el pelo).
    if (gear.contains('gear_gorro')) {
      canvas.drawArc(cap, math.pi * 1.04, math.pi * 0.92, false, _fill(AppPalette.classic.text));
      canvas.drawRect(Rect.fromLTWH(cx - r - 1, cy - 5.2, 2 * r + 7, 2.4), _fill(AppPalette.classic.text));
    }

    _face(canvas, cx, cy);
    // Evita que el borde de la cabeza se pierda sobre fondos claros (nieve).
    canvas.drawCircle(head.center, r, _line(_ink.withValues(alpha: 0.35), 0.6));
  }

  void _face(Canvas canvas, double cx, double cy) {
    final ink = _line(_ink, 1.5);
    final dot = _fill(_ink);
    const ey = 18.5;
    const ex = 4.6;
    const my = 25.0;

    void eyeDots() {
      canvas.drawCircle(Offset(cx - ex, ey), 1.5, dot);
      canvas.drawCircle(Offset(cx + ex, ey), 1.5, dot);
    }

    void eyeLines() {
      canvas.drawLine(Offset(cx - ex - 1.8, ey), Offset(cx - ex + 1.8, ey), ink);
      canvas.drawLine(Offset(cx + ex - 1.8, ey), Offset(cx + ex + 1.8, ey), ink);
    }

    void smile(double w) =>
        canvas.drawArc(Rect.fromCenter(center: Offset(cx, my - 1.5), width: w, height: 6), 0.15 * math.pi, 0.7 * math.pi, false, ink);
    void frown() =>
        canvas.drawArc(Rect.fromCenter(center: Offset(cx, my + 2.5), width: 7, height: 5), 1.15 * math.pi, 0.7 * math.pi, false, ink);
    void flat(double w) => canvas.drawLine(Offset(cx - w / 2, my), Offset(cx + w / 2, my), ink);

    if (mood == ClimberMood.tired) {
      eyeLines();
      canvas.drawCircle(Offset(cx, my + 0.5), 1.9, _line(_ink, 1.3));
      return;
    }
    if (mood == ClimberMood.suffering) {
      eyeDots();
      // Cejas de apuro.
      canvas.drawLine(Offset(cx - ex - 2, ey - 3.2), Offset(cx - ex + 1.8, ey - 4.6), ink);
      canvas.drawLine(Offset(cx + ex + 2, ey - 3.2), Offset(cx + ex - 1.8, ey - 4.6), ink);
      frown();
      return;
    }
    switch (look.face) {
      case 1:
        eyeDots();
        smile(9);
      case 2:
        eyeDots();
        canvas.drawLine(Offset(cx - ex - 2, ey - 4.4), Offset(cx - ex + 2, ey - 3), ink);
        canvas.drawLine(Offset(cx + ex + 2, ey - 4.4), Offset(cx + ex - 2, ey - 3), ink);
        flat(6);
      case 3:
        canvas.drawCircle(Offset(cx - ex, ey), 1.5, dot);
        canvas.drawLine(Offset(cx + ex - 1.8, ey), Offset(cx + ex + 1.8, ey), ink);
        canvas.drawArc(Rect.fromCenter(center: Offset(cx + 1.5, my - 1.5), width: 8, height: 6), 0.1 * math.pi, 0.6 * math.pi, false, ink);
      case 4:
        eyeLines();
        flat(4);
      default:
        eyeDots();
        flat(6);
    }
  }

  /// Señales alrededor: tiritona o resbalón si sufre, sudor si está cansado.
  void _marks(Canvas canvas, double cx) {
    if (mood == ClimberMood.suffering) {
      final p = _line(AppPalette.classic.gold, 1.4);
      for (final side in [-1.0, 1.0]) {
        final x = cx + side * 27;
        canvas.drawLine(Offset(x, 40), Offset(x + side * 2.5, 44), p);
        canvas.drawLine(Offset(x + side * 2.5, 44), Offset(x, 48), p);
        canvas.drawLine(Offset(x, 48), Offset(x + side * 2.5, 52), p);
      }
    } else if (mood == ClimberMood.tired) {
      final drop = Path()
        ..moveTo(cx + 16, 8)
        ..lineTo(cx + 18.4, 13)
        ..arcToPoint(Offset(cx + 13.6, 13), radius: const Radius.circular(2.4))
        ..close();
      canvas.drawPath(drop, _fill(const Color(0xFF6FB6FF)));
    }
  }

  @override
  bool shouldRepaint(_ClimberPainter old) =>
      old.look != look ||
      old.stage != stage ||
      old.mood != mood ||
      old.flag != flag ||
      old.headOnly != headOnly ||
      old.gear.length != gear.length ||
      !old.gear.containsAll(gear);
}

/// Selector del aspecto: piel, cara, peinado, color de pelo y de ropa.
/// Se usa al crear la cuenta y en Editar perfil.
class ClimberLookPicker extends StatelessWidget {
  final ClimberLook look;
  final ValueChanged<ClimberLook> onChanged;

  /// Forma con la que se enseña la vista previa.
  final int stage;
  const ClimberLookPicker({super.key, required this.look, required this.onChanged, this.stage = 1});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Center(
        child: Container(
          key: const ValueKey('lookPreview'),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(color: AppTheme.border),
          ),
          // En 3D: se puede girar arrastrando.
          child: ClimberAvatar3D(look: look, stage: stage, height: 150),
        ),
      ),
      _label('Piel'),
      _swatches('skin', ClimberLook.skins, look.skin, (i) => look.copyWith(skin: i)),
      _label('Cara'),
      _heads('face', ClimberLook.faceCount, look.face, (i) => look.copyWith(face: i), ClimberLook.faceNames),
      _label('Peinado'),
      _heads('hair', ClimberLook.hairCount, look.hair, (i) => look.copyWith(hair: i), ClimberLook.hairNames),
      if (look.hair != 0) ...[
        _label('Color de pelo'),
        _swatches('hairColor', ClimberLook.hairColors, look.hairColor, (i) => look.copyWith(hairColor: i)),
      ],
      _label('Ropa'),
      _swatches('color', ClimberLook.colors, look.color, (i) => look.copyWith(color: i)),
    ]);
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(text, style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
      );

  Widget _tile({required String id, required bool selected, required String tooltip, required VoidCallback onTap, required Widget child}) {
    return Semantics(
      label: tooltip,
      selected: selected,
      button: true,
      child: InkWell(
        key: ValueKey('look_$id'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(color: selected ? AppTheme.white : AppTheme.border, width: selected ? 2 : 1),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _swatches(String key, List<Color> palette, int selected, ClimberLook Function(int) pick) {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (var i = 0; i < palette.length; i++)
        _tile(
          id: '${key}_$i',
          selected: i == selected,
          tooltip: 'Color ${i + 1}',
          onTap: () => onChanged(pick(i)),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: palette[i], borderRadius: BorderRadius.circular(AppTheme.radiusSmall)),
          ),
        ),
    ]);
  }

  Widget _heads(String key, int count, int selected, ClimberLook Function(int) pick, List<String> names) {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (var i = 0; i < count; i++)
        _tile(
          id: '${key}_$i',
          selected: i == selected,
          tooltip: names[i],
          onTap: () => onChanged(pick(i)),
          child: ClimberAvatar(look: pick(i), height: 34, headOnly: true),
        ),
    ]);
  }
}
