import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/climber_look.dart';
import '../models/summit.dart';
import '../utils/shop_colors.dart';
import '../utils/summit_3d.dart';
import '../utils/summit_place.dart';
import '../utils/summit_text.dart';
import 'climber_avatar.dart';
import 'summit_backdrop.dart';

/// Cómo se le ve: cansancio, sin equipo o bien.
ClimberMood summitMood(SummitClimber c) =>
    c.fatigued ? ClimberMood.tired : (c.suffering ? ClimberMood.suffering : ClimberMood.ok);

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

  /// El tramo del sendero que ya subí.
  final List<List<Offset>> doneLines;

  /// Color de cada trozo de [doneLines] (se repiten: una estela de la tienda
  /// puede tener varios).
  final List<Color> doneColors;
  final double lineWidth;
  final List<Tri2> front;
  _ScenePainter({required this.back, this.lines = const [], this.doneLines = const [], this.doneColors = const [], this.lineWidth = 1.4, this.front = const []});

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
    for (final (paths, colors) in [(lines, [Colors.white.withValues(alpha: 0.8)]), (doneLines, doneColors)]) {
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = lineWidth
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      for (final (i, l) in paths.indexed) {
        line.color = colors[i % colors.length];
        if (l.length > 1) canvas.drawPath(Path()..addPolygon(l, false), line);
      }
    }
    _tris(canvas, front);
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.back != back || old.front != front || old.lines != lines;
}

/// La montaña de la semana en 3D, con el paisaje del lugar. Abre de cerca,
/// mirándote; desde ahí se recorre con el dedo (arriba, abajo y alrededor), con
/// dos dedos se aleja y un botón alterna entre verla toda y volver a ti. En Hoy
/// ([preview]) es solo la foto de dónde vas.
class SummitMountain3D extends StatefulWidget {
  final SummitMountain mountain;
  final List<SummitClimber> climbers;
  final ValueChanged<SummitClimber> onTap;
  final double height;

  /// Imagen quieta para compartir: sin giro, sin ayuda y sin etiquetas.
  final bool still;

  /// Como portada de Hoy: de cerca y sin gestos (tocarla abre La Expedición).
  final bool preview;

  /// Dónde me vio la última vez: la cámara sube desde ahí (solo [preview]).
  final double? riseFrom;

  const SummitMountain3D({
    super.key,
    required this.mountain,
    required this.climbers,
    required this.onTap,
    this.height = 480,
    this.still = false,
    this.preview = false,
    this.riseFrom,
  });

  @override
  State<SummitMountain3D> createState() => _SummitMountain3DState();
}

class _SummitMountain3DState extends State<SummitMountain3D> with SingleTickerProviderStateMixin {
  static const _person = SummitView.person;

  late MountainShape _shape;
  late SummitPlace _place;
  late List<Face3> _mountain;
  late List<Prop3> _props;
  late List<double> _angles;
  late List<List<Face3>> _people;
  late List<V3> _feet;
  Size _size = Size.zero;

  late SummitView _view;
  late final AnimationController _fly = AnimationController(vsync: this)..addListener(_onFly);
  SummitView? _from, _to;
  Curve _curve = Curves.easeInOutCubic;

  /// Ya movió la montaña: sobra la ayuda.
  bool _moved = false;

  /// La cámara va conmigo, hasta que la persona la mueva o pida verla toda.
  bool _follow = true;
  double _level = 0;
  double _pinch = 1;

  @override
  void initState() {
    super.initState();
    _build();
    final from = widget.riseFrom;
    final rise = widget.preview && from != null;
    _view = widget.still ? _stillView : (rise ? SummitView(yaw: _shape.trailAngle(from) + SummitView.side, level: from) : _mine);
    if (rise) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _goTo(_mine, const Duration(milliseconds: 1900));
      });
    }
  }

  @override
  void didUpdateWidget(SummitMountain3D old) {
    super.didUpdateWidget(old);
    if (old.mountain == widget.mountain && old.climbers == widget.climbers) return;
    final before = _level;
    _build();
    if (widget.still) {
      _view = _stillView;
    } else if (old.mountain.key != widget.mountain.key || _follow) {
      _follow = true;
      // Ya estoy ahí o ya va en camino: no se empieza de nuevo.
      final heading = _fly.isAnimating ? _to! : _view;
      if (heading.distanceTo(_mine) > 0.001) _goTo(_mine, Duration(milliseconds: _level - before > 0.02 ? 1600 : 900));
    }
  }

  @override
  void dispose() {
    _fly.dispose();
    super.dispose();
  }

  /// Arma la escena (no depende de la cámara): se rehace solo si cambian los datos.
  void _build() {
    final m = widget.mountain;
    _shape = MountainShape.of(m.kind, m.key);
    _place = SummitPlace.of(m.key, m.kind);
    _mountain = mountainFaces(_shape, [for (final z in m.zones) ZoneBand(z.to, _place.zone(z.kind))]);
    _props = slopeProps(
      _shape,
      zoneAt: (f) => m.zones.where((z) => f < z.to).firstOrNull?.kind ?? 'base',
      plant: _place.plant,
      plantColor: _place.plantColor,
      zoneColor: _place.zone,
    );
    final me = widget.climbers.indexWhere((c) => c.isMe);
    _level = me < 0 ? 0 : widget.climbers[me].frac;
    _angles = climberAngles(_shape, [for (final c in widget.climbers) c.frac], me: me < 0 ? null : me, spacing: 0.09, heightGap: 0.13, lean: SummitView.side);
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
  }

  // ───── Cámara ─────

  /// Mirar de cerca a quien está en la posición [i].
  SummitView _at(int i) => SummitView(yaw: _angles[i] + SummitView.side, level: widget.climbers[i].frac.clamp(0.0, 1.0));

  SummitView get _mine {
    final i = widget.climbers.indexWhere((c) => c.isMe);
    return i < 0 ? SummitView(yaw: _shape.trailAngle(0) + SummitView.side) : _at(i);
  }

  SummitView get _all => SummitView(yaw: _mine.yaw, level: _mine.level, zoom: 1);

  /// En el afiche, más cerca que la montaña entera: se me ve con la bandera.
  SummitView get _stillView => SummitView(yaw: _mine.yaw - 0.25, level: _mine.level, zoom: 0.3);

  void _onFly() {
    final a = _from, b = _to;
    if (a == null || b == null) return;
    setState(() => _view = SummitView.lerp(a, b, _curve.transform(_fly.value)));
  }

  /// Lleva la cámara hasta [to] por el lado más corto.
  void _goTo(SummitView to, [Duration time = const Duration(milliseconds: 850), Curve curve = Curves.easeInOutCubic]) {
    final turn = math.atan2(math.sin(to.yaw - _view.yaw), math.cos(to.yaw - _view.yaw));
    final target = SummitView(yaw: _view.yaw + turn, level: to.level, zoom: to.zoom);
    if (MediaQuery.disableAnimationsOf(context)) {
      _fly.stop();
      setState(() => _view = target);
      return;
    }
    _from = _view;
    _to = target;
    _curve = curve;
    _fly
      ..duration = time
      ..forward(from: 0);
  }

  void _dragStart(ScaleStartDetails d) {
    // Solo tocar no suelta la cámara si viene hacia mí.
    if (!_follow) _fly.stop();
    _pinch = 1;
  }

  /// La persona movió la cámara a [to]: ¿sigue mirándome?
  void _movedTo(SummitView to) => _follow = to.distanceTo(_mine) < 0.12;

  void _dragUpdate(ScaleUpdateDetails d) {
    if (d.focalPointDelta == Offset.zero && d.pointerCount < 2) return;
    _fly.stop();
    setState(() {
      _moved = true;
      _view = _view.drag(d.focalPointDelta, _size, _shape);
      if (d.pointerCount > 1) {
        _view = _view.pinch(d.scale / _pinch, _size, _shape);
        _pinch = d.scale;
      }
      _movedTo(_view);
    });
  }

  /// Al soltar, la montaña sigue un poco con el impulso del dedo.
  void _dragEnd(ScaleEndDetails d) {
    final v = d.velocity.pixelsPerSecond;
    if (v.distance < 120) return;
    final push = v * math.min(0.16, 260 / v.distance);
    final to = _view.drag(push, _size, _shape);
    if (MediaQuery.disableAnimationsOf(context)) return;
    setState(() => _movedTo(to));
    _from = _view;
    _to = to;
    _curve = Curves.easeOutCubic;
    _fly
      ..duration = const Duration(milliseconds: 600)
      ..forward(from: 0);
  }

  void _wheel(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (_) {
      _fly.stop();
      setState(() => _movedTo(_view = _view.pinch(math.exp(-e.scrollDelta.dy / 400), _size, _shape)));
    });
  }

  // ───── Escena ─────

  /// Carpa de campamento en el sendero.
  List<Face3> _tent(double frac) {
    final angle = _shape.trailAngle(frac);
    final c = _shape.surface(frac, angle, lift: 0.01);
    const s = 0.045;
    final top = c + const V3(0, 0.07, 0);
    final base = [for (var k = 0; k < 4; k++) c + V3(s * math.cos(k * math.pi / 2 + angle), 0, s * math.sin(k * math.pi / 2 + angle))];
    return [for (var k = 0; k < 4; k++) Face3([base[k], top, base[(k + 1) % 4]], k.isEven ? AppTheme.brand : const Color(0xFFF2F2F2))];
  }

  /// Parada sin pasar: dos postes con una barra roja y blanca que cierra el paso.
  List<Face3> _barrier(double frac) {
    final angle = _shape.trailAngle(frac);
    final c = _shape.surface(frac, angle, lift: 0.008);
    final out = V3(math.cos(angle), 0, math.sin(angle));
    final a = c + out * -0.02, b = c + out * 0.05;
    List<Face3> post(V3 p) => box(p + const V3(-0.005, 0, -0.005), p + const V3(0.005, 0.075, 0.005), const Color(0xFF2A2A2D));
    final bar = <Face3>[];
    for (var k = 0; k < 5; k++) {
      final p = a + (b - a) * (k / 5), q = a + (b - a) * ((k + 1) / 5);
      bar.add(Face3([p + const V3(0, 0.045, 0), p + const V3(0, 0.066, 0), q + const V3(0, 0.066, 0), q + const V3(0, 0.045, 0)], k.isEven ? const Color(0xFFD93A2B) : const Color(0xFFFFFFFF), twoSided: true, flat: true));
    }
    return [...post(a), ...post(b), ...bar];
  }

  /// Bandera de la cumbre.
  List<Face3> _flag() {
    final peak = V3(0, _shape.height + _shape.topRadius * 0.25, 0);
    return [
      ...box(peak + const V3(-0.0035, 0, -0.0035), peak + const V3(0.0035, 0.19, 0.0035), const Color(0xFF2A2A2D)),
      Face3([peak + const V3(0.005, 0.19, 0), peak + const V3(0.005, 0.12, 0), peak + const V3(0.11, 0.155, 0)], AppTheme.brand, twoSided: true, flat: true),
    ];
  }

  /// Dónde cae en la pantalla la línea del suelo.
  double _horizon(Camera3 cam) => cam.project(V3(-2 * math.cos(_view.yaw), 0, -2 * math.sin(_view.yaw))).dy;

  /// Alto que tapa el botón de abajo: la montaña entera cabe encima.
  double get _foot => widget.still || widget.preview ? 0 : 64;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(builder: (context, box) {
        final size = _size = Size(box.maxWidth, widget.height);
        final cam = _view.camera(size, _shape, foot: _foot, centerY: widget.still ? 0.56 : (widget.preview ? 0.6 : null));
        final near = _view.zoom < 0.5;
        final climbers = widget.climbers;
        final yaw = _view.yaw;

        // Sendero: solo lo que mira a la cámara; lo ya subido, del color de la marca.
        final me = climbers.where((c) => c.isMe).firstOrNull;
        final mine = me?.frac ?? 0;
        final colors = ShopColors.trail(me?.trail) ?? [AppTheme.brand];
        final done = <List<Offset>>[], left = <List<Offset>>[];
        List<Offset>? run;
        bool? runDone;
        var runLength = 0;
        for (var i = 0; i <= 320; i++) {
          final f = i / 320;
          if (!facesCamera(_shape.trailAngle(f), f, yaw)) {
            run = null;
            continue;
          }
          final p = cam.project(_shape.trail(f));
          final isDone = f <= mine;
          if (run == null || runDone != isDone || (isDone && colors.length > 1 && runLength >= 3)) {
            run = [if (run != null) run.last, p];
            runDone = isDone;
            runLength = 0;
            (isDone ? done : left).add(run);
          } else {
            run.add(p);
          }
          runLength++;
        }

        // Detrás del borde y delante de la montaña, cada grupo de lejos a cerca.
        final behind = <(double, List<Face3>)>[], ahead = <(double, List<Face3>)>[];
        void add(double angle, double frac, V3 at, List<Face3> faces) {
          if (facesCamera(angle, frac, yaw)) {
            ahead.add((cam.depth(at), faces));
          } else if (peeksBehind(angle, frac, yaw)) {
            behind.add((cam.depth(at), faces));
          }
        }

        for (final p in _props) {
          add(p.angle, p.frac, p.feet, p.faces);
        }
        final stops = widget.mountain.stops;
        for (final p in stops) {
          add(_shape.trailAngle(p.at), p.at, _shape.trail(p.at), p.passed ? _tent(p.at) : _barrier(p.at));
        }
        for (final z in stops.isEmpty ? widget.mountain.zones : const <SummitZone>[]) {
          if (z.to < 1) add(_shape.trailAngle(z.to), z.to, _shape.trail(z.to), _tent(z.to));
        }
        ahead.add((cam.depth(V3(0, _shape.height, 0)), _flag()));
        final visible = <int>[];
        for (var i = 0; i < climbers.length; i++) {
          add(_angles[i], climbers[i].frac, _feet[i], _people[i]);
          if (facesCamera(_angles[i], climbers[i].frac, yaw)) visible.add(i);
        }
        for (final g in [behind, ahead]) {
          g.sort((a, b) => b.$1.compareTo(a.$1));
        }

        final scene = Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned.fill(
            child: CustomPaint(painter: SummitBackdropPainter(place: _place, horizon: _horizon(cam), yaw: yaw, scale: near ? 1.5 - _view.zoom : 1)),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: _ScenePainter(
                back: [for (final g in behind) ...renderFaces(g.$2, cam), ...renderFaces(_mountain, cam)],
                lines: left,
                doneLines: done,
                doneColors: colors,
                lineWidth: (0.009 * _view.scale(size, _shape, foot: _foot)).clamp(1.6, 7.0),
                front: [for (final g in ahead) ...renderFaces(g.$2, cam)],
              ),
            ),
          ),
          if (!widget.still) ...[
            if (!widget.preview) for (final z in widget.mountain.zones) ..._zoneTags(cam, z, size),
            for (final i in visible)
              if (_onScreen(cam, i, size)) _target(cam, climbers[i], _feet[i], near),
            if (!widget.preview) Positioned(left: 8, right: 8, bottom: 8, child: _controls(climbers.length - visible.length)),
          ],
        ]);
        if (widget.still) return scene;
        if (widget.preview) return IgnorePointer(child: RepaintBoundary(child: scene));
        return Listener(
          onPointerSignal: _wheel,
          child: GestureDetector(
            key: const ValueKey('summit3d'),
            behavior: HitTestBehavior.opaque,
            onScaleStart: _dragStart,
            onScaleUpdate: _dragUpdate,
            onScaleEnd: _dragEnd,
            child: scene,
          ),
        );
      }),
    );
  }

  bool _onScreen(Camera3 cam, int i, Size size) {
    final p = cam.project(_feet[i]);
    // En la portada no se puede mover: mejor sin nombres cortados por el borde.
    final side = widget.preview ? -34 : 30;
    return p.dy > 0 && p.dy < size.height + 40 && p.dx > -side && p.dx < size.width + side;
  }

  /// Nombre y altura del tramo, en el borde donde termina.
  List<Widget> _zoneTags(Camera3 cam, SummitZone z, Size size) {
    final y = cam.project(V3(0, z.to * _shape.height, 0)).dy;
    if (y < 4 || y > size.height - 90) return const [];
    return [
      Positioned(left: 8, top: y + 4, child: _Tag(z.label)),
      Positioned(right: 8, top: y + 4, child: _Tag('${summitMeters(z.toM)} m')),
    ];
  }

  Widget _controls(int hidden) {
    final onAll = _view.zoom > 0.96;
    final hint = !_moved && _follow
        ? const _Tag('Arrastra para recorrer la montaña', key: ValueKey('summit3dHint'))
        : (onAll && hidden > 0 ? _Tag(hidden == 1 ? 'Hay 1 persona al otro lado' : 'Hay $hidden personas al otro lado') : null);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: Align(alignment: Alignment.centerLeft, child: hint ?? const SizedBox.shrink())),
      const SizedBox(width: 8),
      _SceneButton(
        key: const ValueKey('summit3dView'),
        icon: _follow ? Icons.terrain_outlined : Icons.person_pin_circle_outlined,
        label: _follow ? 'Ver toda' : 'Volver a mí',
        onTap: () {
          _moved = true;
          _follow = !_follow;
          _goTo(_follow ? _mine : _all);
        },
      ),
    ]);
  }

  Widget _target(Camera3 cam, SummitClimber c, V3 feet, bool near) {
    final bottom = cam.project(feet);
    final top = cam.project(feet + V3(0, _person * (c.summited ? 1.1 : 1.0), 0));
    final h = math.max(34.0, bottom.dy - top.dy);
    final w = math.max(34.0, h * 0.7);
    final tag = c.isMe ? 'TÚ' : (near ? c.name.split(' ').first : null);
    const tagH = 20.0;
    return Positioned(
      // La etiqueta puede ser más ancha que la persona.
      left: bottom.dx - 60,
      top: bottom.dy - h - (tag == null ? 0 : tagH + 2),
      width: 120,
      height: h + (tag == null ? 0 : tagH + 2),
      child: Semantics(
        label: '${c.isMe ? 'Tú' : c.name}, ${summitMeters(c.altitudeM)} metros',
        button: true,
        excludeSemantics: true,
        child: Column(children: [
          if (tag != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Container(
                height: tagH,
                padding: const EdgeInsets.fromLTRB(7, 3, 7, 0),
                decoration: BoxDecoration(color: c.isMe ? AppTheme.brand : const Color(0xE6141415), borderRadius: BorderRadius.circular(AppTheme.radiusSmall)),
                child: MediaQuery.withNoTextScaling(
                  child: Text(
                    tag,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 12.5, height: 1, fontWeight: FontWeight.w700, color: c.isMe ? const Color(0xFF120804) : Colors.white),
                  ),
                ),
              ),
            ),
          Expanded(
            child: GestureDetector(
              key: ValueKey('climber_${c.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onTap(c),
              child: SizedBox(width: w, height: h),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Letrero sobre el paisaje: fondo oscuro fijo, se lee con cualquier cielo.
class _Tag extends StatelessWidget {
  final String text;
  const _Tag(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xCC141415), borderRadius: BorderRadius.circular(AppTheme.radiusSmall)),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.4,
          child: Text(text, style: const TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 12.5, height: 1.15, fontWeight: FontWeight.w600, color: Colors.white)),
        ),
      );
}

/// Botón sobre el paisaje: 48 px de alto, ícono y palabra.
class _SceneButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _SceneButton({super.key, required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.white;
    return Semantics(
      button: true,
      child: Material(
        color: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: AppTheme.corners, side: BorderSide(color: AppTheme.border)),
        child: InkWell(
          borderRadius: AppTheme.corners,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.2,
                child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 20, color: ink),
                  const SizedBox(width: 6),
                  Text(label, maxLines: 1, style: TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
                ])),
              ),
            ),
          ),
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

  /// Desde dónde se ve al empezar: π/2 es de frente.
  final double yaw;

  const ClimberAvatar3D({
    super.key,
    required this.look,
    this.stage = 2,
    this.height = 150,
    this.gear = const {},
    this.mood = ClimberMood.ok,
    this.flag = false,
    this.yaw = math.pi / 2 - 0.5,
  });

  @override
  State<ClimberAvatar3D> createState() => _ClimberAvatar3DState();
}

class _ClimberAvatar3DState extends State<ClimberAvatar3D> {
  late double _yaw = widget.yaw;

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
