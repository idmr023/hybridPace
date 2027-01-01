import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/climber_look.dart';
import '../models/summit.dart';
import '../utils/summit_3d.dart';
import 'climber_avatar.dart';
import 'summit_mountain.dart';

Mood3 _mood3(ClimberMood m) => switch (m) {
      ClimberMood.tired => Mood3.tired,
      ClimberMood.suffering => Mood3.suffering,
      ClimberMood.ok => Mood3.ok,
    };

/// Pinta triángulos ya proyectados (de lejos a cerca) y, entre la primera y
/// la segunda tanda, las líneas del sendero.
class _ScenePainter extends CustomPainter {
  final List<Tri2> back;
  final List<List<Offset>> lines;
  final List<Tri2> front;
  _ScenePainter({required this.back, this.lines = const [], this.front = const []});

  void _tris(Canvas canvas, List<Tri2> tris) {
    if (tris.isEmpty) return;
    final positions = <Offset>[];
    final colors = <Color>[];
    for (final t in tris) {
      positions..add(t.a)..add(t.b)..add(t.c);
      colors..add(t.color)..add(t.color)..add(t.color);
    }
    canvas.drawVertices(ui.Vertices(ui.VertexMode.triangles, positions, colors: colors), BlendMode.dst, Paint());
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    _tris(canvas, back);
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (final l in lines) {
      for (var i = 0; i + 1 < l.length; i++) {
        canvas.drawLine(l[i], l[i + 1], line);
      }
    }
    _tris(canvas, front);
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.back != back || old.front != front || old.lines != lines;
}

/// La montaña de la semana en 3D: polígonos planos, tramos de colores, sendero
/// en espiral, campamentos y todos los que suben, cada uno a su altura y
/// repartidos alrededor. Arrastrar gira la montaña y «Volver a mí» la
/// deja como al abrir.
class SummitMountain3D extends StatefulWidget {
  final SummitMountain mountain;
  final List<SummitClimber> climbers;
  final ValueChanged<SummitClimber> onTap;
  final double height;

  /// Imagen quieta para compartir: sin giro, sin ayuda y sin la etiqueta «TÚ».
  final bool still;

  const SummitMountain3D({
    super.key,
    required this.mountain,
    required this.climbers,
    required this.onTap,
    this.height = 480,
    this.still = false,
  });

  @override
  State<SummitMountain3D> createState() => _SummitMountain3DState();
}

class _SummitMountain3DState extends State<SummitMountain3D> {
  static const _person = 0.135; // alto de un personaje frente a la montaña (alto 1)

  late MountainShape _shape;
  late List<Face3> _mountain;
  late List<double> _angles;
  late List<List<Face3>> _people;
  late List<V3> _feet;
  double _yaw = 0;

  @override
  void initState() {
    super.initState();
    _build(recenter: true);
  }

  @override
  void didUpdateWidget(SummitMountain3D old) {
    super.didUpdateWidget(old);
    if (old.mountain != widget.mountain || old.climbers != widget.climbers) {
      _build(recenter: old.mountain.key != widget.mountain.key);
    }
  }

  /// Arma la escena (no depende de la cámara): se rehace solo si cambian los datos.
  void _build({required bool recenter}) {
    final m = widget.mountain;
    _shape = MountainShape.of(m.kind, m.key);
    _mountain = mountainFaces(_shape, [for (final z in m.zones) ZoneBand(z.to, summitZoneColor(z.kind))]);
    final me = widget.climbers.indexWhere((c) => c.isMe);
    _angles = climberAngles(_shape, [for (final c in widget.climbers) c.frac], me: me < 0 ? null : me);
    final needed = {for (final z in m.zones) if (z.gear != null) z.gear!.id};
    _feet = [];
    _people = [];
    for (var i = 0; i < widget.climbers.length; i++) {
      final c = widget.climbers[i];
      final feet = _shape.surface(c.frac, _angles[i], lift: 0.012);
      _feet.add(feet);
      _people.add(placeFaces(
        characterFaces(c.look, stage: c.stage, gear: c.gear.where(needed.contains).toSet(), mood: _mood3(summitMood(c)), flag: c.summited),
        feet: feet,
        facing: _angles[i],
        height: _person,
        lean: c.fatigued ? 0.3 : 0,
      ));
    }
    if (recenter) _yaw = _myAngle;
  }

  /// El suelo y las letras van con el tema; el afiche, siempre con el clásico.
  AppPalette get _palette => widget.still ? AppPalette.classic : AppTheme.palette;

  double get _myAngle {
    final i = widget.climbers.indexWhere((c) => c.isMe);
    return i < 0 ? _shape.trailAngle(0) : _angles[i];
  }

  Camera3 _camera(Size size) => Camera3(
        yaw: _yaw,
        viewport: size,
        // Que la montaña quepa a lo ancho y a lo alto.
        focal: math.min((size.width - 16) * 2.95, (size.height - 70) * 2.6),
      );

  /// Carpa de campamento en el sendero.
  List<Face3> _tent(double frac) {
    final angle = _shape.trailAngle(frac);
    final c = _shape.surface(frac, angle, lift: 0.01);
    const s = 0.028;
    final top = c + const V3(0, 0.05, 0);
    final base = [for (var k = 0; k < 4; k++) c + V3(s * math.cos(k * math.pi / 2 + angle), 0, s * math.sin(k * math.pi / 2 + angle))];
    return [for (var k = 0; k < 4; k++) Face3([base[k], top, base[(k + 1) % 4]], const Color(0xFFF2F2F2))];
  }

  /// Bandera de la cumbre.
  List<Face3> _flag() {
    final peak = V3(0, _shape.height + _shape.topRadius * 0.25, 0);
    return [
      ...box(peak + const V3(-0.005, 0, -0.005), peak + const V3(0.005, 0.13, 0.005), _palette.text),
      Face3([peak + const V3(0.005, 0.13, 0), peak + const V3(0.005, 0.075, 0), peak + const V3(0.085, 0.1, 0)], AppTheme.brand, twoSided: true, flat: true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final palette = _palette;
    final ground = groundFaces(palette.isLight ? palette.border : palette.surfaceAlt);
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(builder: (context, box) {
        final size = Size(box.maxWidth, widget.height);
        final cam = _camera(size);
        final climbers = widget.climbers;

        // Sendero: solo los tramos que miran a la cámara.
        final lines = <List<Offset>>[];
        var run = <Offset>[];
        for (var i = 0; i <= 160; i++) {
          final f = i / 160;
          if (facesCamera(_shape.trailAngle(f), f, _yaw)) {
            run.add(cam.project(_shape.trail(f)));
          } else if (run.isNotEmpty) {
            lines.add(run);
            run = <Offset>[];
          }
        }
        if (run.isNotEmpty) lines.add(run);

        // Delante de la montaña: campamentos, bandera y escaladores, de lejos a cerca.
        final groups = <(double, List<Face3>)>[
          for (final z in widget.mountain.zones)
            if (z.to < 1 && facesCamera(_shape.trailAngle(z.to), z.to, _yaw)) (cam.depth(_shape.trail(z.to)), _tent(z.to)),
          (cam.depth(V3(0, _shape.height, 0)), _flag()),
        ];
        final visible = <int>[];
        for (var i = 0; i < climbers.length; i++) {
          if (!facesCamera(_angles[i], climbers[i].frac, _yaw)) continue;
          visible.add(i);
          groups.add((cam.depth(_feet[i]), _people[i]));
        }
        groups.sort((a, b) => b.$1.compareTo(a.$1));
        final hidden = climbers.length - visible.length;
        final turned = math.cos(_yaw - _myAngle) < 0.85;

        return GestureDetector(
          key: const ValueKey('summit3d'),
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: widget.still ? null : (d) => setState(() => _yaw += d.delta.dx * 0.011),
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _ScenePainter(
                  back: [...renderFaces(ground, cam), ...renderFaces(_mountain, cam)],
                  lines: lines,
                  front: [for (final g in groups) ...renderFaces(g.$2, cam)],
                ),
              ),
            ),
            for (final z in widget.mountain.zones)
              Positioned(
                left: 8,
                top: (cam.project(V3(0, z.to * _shape.height, 0)).dy + 3).clamp(4.0, size.height - 16),
                child: Text(z.label.toUpperCase(), style: AppTheme.mono(size: 9, color: palette.textSoft)),
              ),
            for (final z in widget.mountain.zones)
              Positioned(
                right: 8,
                top: (cam.project(V3(0, z.to * _shape.height, 0)).dy + 3).clamp(4.0, size.height - 16),
                child: Text('${summitMeters(z.toM)} m', style: AppTheme.mono(size: 9, color: palette.textSoft)),
              ),
            // Zonas de toque (y la etiqueta «TÚ») sobre cada escalador visible.
            if (!widget.still)
              for (final i in visible) _target(cam, climbers[i], _feet[i]),
            if (!widget.still)
              Positioned(
                left: 0,
                right: 0,
                bottom: 8,
                // Con fondo: detrás está la ladera, oscura en todos los temas.
                child: Center(
                  child: Material(
                    color: palette.surface,
                    shape: RoundedRectangleBorder(borderRadius: AppTheme.corners, side: BorderSide(color: palette.border)),
                    child: turned
                        ? TextButton.icon(
                            key: const ValueKey('summit3dBack'),
                            onPressed: () => setState(() => _yaw = _myAngle),
                            icon: const Icon(Icons.my_location, size: 18),
                            label: const Text('Volver a mí'),
                          )
                        : Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: Text(
                              hidden > 0 ? 'Arrastra para girar · $hidden al otro lado' : 'Arrastra para girar',
                              key: const ValueKey('summit3dHint'),
                              style: AppTheme.mono(size: 10, color: palette.textSoft),
                            ),
                          ),
                  ),
                ),
              ),
          ]),
        );
      }),
    );
  }

  Widget _target(Camera3 cam, SummitClimber c, V3 feet) {
    final bottom = cam.project(feet);
    final top = cam.project(feet + V3(0, _person * (c.summited ? 1.1 : 1.0), 0));
    final h = math.max(30.0, bottom.dy - top.dy);
    final w = math.max(30.0, h * 0.7);
    return Positioned(
      left: bottom.dx - w / 2,
      top: bottom.dy - h - (c.isMe ? 16 : 0),
      width: w,
      height: h + (c.isMe ? 16 : 0),
      child: GestureDetector(
        key: ValueKey('climber_${c.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onTap(c),
        child: Semantics(
          label: '${c.isMe ? 'Tú' : c.name}, ${summitMeters(c.altitudeM)} metros',
          button: true,
          child: c.isMe
              ? Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    height: 12,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.circular(AppTheme.radiusSmall)),
                    child: Text('TÚ', style: AppTheme.mono(size: 8, color: AppTheme.palette.isLight ? Colors.white : Colors.black).copyWith(fontWeight: FontWeight.w700, height: 1)),
                  ),
                )
              : const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// Un personaje en 3D. Arrastrar lo gira.
class ClimberAvatar3D extends StatefulWidget {
  final ClimberLook look;
  final int stage;
  final double height;
  final Set<String> gear;
  final ClimberMood mood;
  final bool flag;

  const ClimberAvatar3D({
    super.key,
    required this.look,
    this.stage = 2,
    this.height = 150,
    this.gear = const {},
    this.mood = ClimberMood.ok,
    this.flag = false,
  });

  @override
  State<ClimberAvatar3D> createState() => _ClimberAvatar3DState();
}

class _ClimberAvatar3DState extends State<ClimberAvatar3D> {
  // De frente es π/2; arranca en tres cuartos.
  double _yaw = math.pi / 2 - 0.5;

  @override
  Widget build(BuildContext context) {
    final size = Size(widget.height * 0.8, widget.height);
    // Con bandera el personaje mide casi 1,5: se aleja para que quepa.
    final tall = widget.flag ? 1.5 : 1.08;
    final cam = Camera3(
      yaw: _yaw,
      pitch: 0.16,
      viewport: size,
      distance: 4,
      focal: size.height * 0.86 * 4 / tall,
      target: V3(0, tall / 2 - 0.02, 0),
      centerY: 0.5,
    );
    final faces = placeFaces(
      characterFaces(widget.look, stage: widget.stage, gear: widget.gear, mood: _mood3(widget.mood), flag: widget.flag),
      feet: V3.zero,
      facing: math.pi / 2,
      height: 1,
      lean: widget.mood == ClimberMood.tired ? 0.26 : 0,
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (d) => setState(() => _yaw += d.delta.dx * 0.02),
      child: SizedBox.fromSize(size: size, child: CustomPaint(painter: _ScenePainter(back: renderFaces(faces, cam)))),
    );
  }
}
