import 'dart:math' as math;
import 'dart:ui';

import '../models/climber_look.dart';

/// 3D de La Expedición sin motor externo: montaña de polígonos, personajes de
/// bloques y una cámara que gira alrededor (misma idea que la vista 3D de
/// rutas: proyección propia y caras ordenadas de atrás hacia delante).
/// Lógica pura; la pinta `lib/widgets/summit_3d_view.dart`.
/// Test: `test/summit_3d_test.dart`.

class V3 {
  final double x, y, z;
  const V3(this.x, this.y, this.z);
  static const zero = V3(0, 0, 0);
  static const up = V3(0, 1, 0);

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);
  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(dot(this));
  V3 get unit {
    final l = length;
    return l < 1e-12 ? this : this * (1 / l);
  }
}

/// Cara plana (triángulo o cuadrilátero convexo), vista desde fuera en
/// sentido antihorario. [twoSided] = se ve por los dos lados (banderas).
class Face3 {
  final List<V3> pts;
  final Color color;
  final bool twoSided;

  /// Sin sombreado (ojos, boca, marcas): siempre su color exacto.
  final bool flat;
  const Face3(this.pts, this.color, {this.twoSided = false, this.flat = false});

  V3 get normal => (pts[1] - pts[0]).cross(pts[2] - pts[0]).unit;
  V3 get center {
    var c = V3.zero;
    for (final p in pts) {
      c = c + p;
    }
    return c * (1 / pts.length);
  }
}

/// Cámara que orbita la montaña: [yaw] = desde qué lado se mira (el punto del
/// montaña con ese ángulo queda de frente) y [pitch] = cuánto se mira desde arriba.
class Camera3 {
  final double yaw;
  final double pitch;
  final double distance;
  final double focal;
  final V3 target;
  final Size viewport;

  const Camera3({
    required this.yaw,
    required this.viewport,
    required this.focal,
    this.pitch = 0.3,
    this.distance = 3.2,
    this.target = const V3(0, 0.46, 0),
    this.centerY = 0.56,
  });

  /// Dónde cae [target] en la pantalla, como fracción del alto.
  final double centerY;

  V3 get _forward => V3(-math.cos(pitch) * math.cos(yaw), -math.sin(pitch), -math.cos(pitch) * math.sin(yaw));
  V3 get _right => V3(math.sin(yaw), 0, -math.cos(yaw));
  V3 get position => target - _forward * distance;

  /// Profundidad de un punto (mayor = más lejos).
  double depth(V3 p) => (p - target).dot(_forward) + distance;

  Offset project(V3 p) {
    final rel = p - target;
    final right = _right;
    final forward = _forward;
    final up = right.cross(forward);
    final d = math.max(0.05, rel.dot(forward) + distance);
    return Offset(viewport.width / 2 + focal * rel.dot(right) / d, viewport.height * centerY - focal * rel.dot(up) / d);
  }

  /// Luz que acompaña a la cámara (de arriba, a la izquierda y algo de
  /// frente): lo que se mira siempre queda iluminado al girar.
  V3 get light {
    final right = _right;
    final forward = _forward;
    return (right * -0.45 + right.cross(forward) * 0.75 + forward * -0.5).unit;
  }

  /// ¿Se ve esta cara (no está de espaldas)?
  bool sees(Face3 f) => f.twoSided || f.normal.dot(position - f.pts[0]) > 0;
}

/// Triángulo ya proyectado y con su color sombreado.
class Tri2 {
  final Offset a, b, c;
  final Color color;
  final double depth;
  const Tri2(this.a, this.b, this.c, this.color, this.depth);
}

/// Color de una cara según cuánto mira a la luz (un tono por cara, sin degradados).
Color shade(Color color, V3 normal, V3 light) {
  final k = 0.58 + 0.42 * math.max(0.0, normal.dot(light));
  return Color.from(alpha: color.a, red: color.r * k, green: color.g * k, blue: color.b * k);
}

/// Proyecta, descarta lo que está de espaldas, sombrea y ordena de lejos a cerca.
List<Tri2> renderFaces(Iterable<Face3> faces, Camera3 cam) {
  final out = <Tri2>[];
  final light = cam.light;
  final eye = cam.position;
  final w = cam.viewport.width, h = cam.viewport.height;
  for (final f in faces) {
    var n = f.normal;
    final front = n.dot(eye - f.pts[0]) > 0;
    if (!front && !f.twoSided) continue;
    if (!front) n = n * -1;
    final p = [for (final v in f.pts) cam.project(v)];
    // De cerca, casi toda la montaña queda fuera de la pantalla.
    if (p.every((o) => o.dx < 0) || p.every((o) => o.dx > w) || p.every((o) => o.dy < 0) || p.every((o) => o.dy > h)) continue;
    final color = f.flat ? f.color : shade(f.color, n, light);
    final depth = cam.depth(f.center);
    out.add(Tri2(p[0], p[1], p[2], color, depth));
    if (p.length == 4) out.add(Tri2(p[0], p[2], p[3], color, depth));
  }
  out.sort((a, b) => b.depth.compareTo(a.depth));
  return out;
}

// ───── Montaña ─────

/// Forma de la montaña. La altura va de 0 (base) a [height]; el radio a cada
/// altura y ángulo sale de [radius], así la malla, el sendero y los
/// escaladores pisan la misma superficie.
class MountainShape {
  final double height;
  final double baseRadius;
  final double topRadius;

  /// > 1 = picudo (nevado); < 1 = redondeado (duna).
  final double sharpness;
  final double rough;
  final int seed;

  /// Vueltas que da el sendero hasta la cumbre.
  final double turns;

  const MountainShape({
    this.height = 1,
    this.baseRadius = 0.47,
    this.topRadius = 0.045,
    this.sharpness = 1.25,
    this.rough = 1,
    this.seed = 0,
    this.turns = 1.6,
  });

  /// Cada tipo de montaña tiene su silueta; la semilla sale de su clave.
  factory MountainShape.of(String kind, String key) {
    final seed = key.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) % 9973);
    return switch (kind) {
      'duna' => MountainShape(height: 1.2, baseRadius: 0.5, sharpness: 0.82, rough: 0.45, topRadius: 0.06, seed: seed),
      'volcan' => MountainShape(height: 1.35, baseRadius: 0.5, sharpness: 1.05, rough: 0.6, topRadius: 0.1, seed: seed),
      'selva' => MountainShape(height: 1.5, sharpness: 1.0, rough: 1.1, topRadius: 0.07, seed: seed),
      'puna' => MountainShape(height: 1.35, baseRadius: 0.5, sharpness: 0.95, rough: 0.8, topRadius: 0.08, seed: seed),
      _ => MountainShape(height: 1.5, seed: seed),
    };
  }

  double radius(double frac, double angle) {
    final f = frac.clamp(0.0, 1.0);
    final base = topRadius + (baseRadius - topRadius) * math.pow(1 - f, sharpness);
    final s = seed * 0.37;
    final bumps = 0.09 * math.sin(3 * angle + s + 4 * f) + 0.055 * math.sin(5 * angle + 2.1 * s - 7 * f) + 0.035 * math.sin(9 * angle + 0.7 * s);
    return base * (1 + rough * bumps * (1 - 0.55 * f));
  }

  V3 surface(double frac, double angle, {double lift = 0}) {
    final r = radius(frac, angle) + lift;
    return V3(r * math.cos(angle), frac.clamp(0.0, 1.0) * height, r * math.sin(angle));
  }

  /// Ángulo del sendero (espiral) a esa altura.
  double trailAngle(double frac) => frac.clamp(0.0, 1.0) * turns * 2 * math.pi;

  V3 trail(double frac) => surface(frac, trailAngle(frac), lift: 0.006);
}

/// Tramo de la montaña para pintar: hasta dónde llega y de qué color.
class ZoneBand {
  final double to;
  final Color color;
  const ZoneBand(this.to, this.color);
}

/// Suelo: un polígono ancho bajo la base. Va aparte y se pinta antes que el
/// montaña: ordenada con sus caras, le comía la base a picos.
List<Face3> groundFaces(Color color, {int segments = 36, double radius = 0.72}) {
  V3 at(int s) => V3(radius * math.cos(s * 2 * math.pi / segments), -0.002, radius * math.sin(s * 2 * math.pi / segments));
  return [for (var s = 0; s < segments; s++) Face3([const V3(0, -0.002, 0), at(s + 1), at(s)], color, flat: true)];
}

/// Malla de la montaña: anillos de abajo arriba (uno exacto en cada límite de
/// tramo, para que los colores corten limpio).
List<Face3> mountainFaces(MountainShape shape, List<ZoneBand> zones, {int segments = 28, int rings = 16}) {
  final fracs = <double>{for (var i = 0; i <= rings; i++) i / rings, for (final z in zones) z.to.clamp(0.0, 1.0)}.toList()..sort();
  Color colorAt(double f) => zones.firstWhere((z) => f < z.to, orElse: () => zones.isEmpty ? const ZoneBand(1, Color(0xFF55555A)) : zones.last).color;
  V3 at(int ring, int seg) => shape.surface(fracs[ring], seg % segments * 2 * math.pi / segments);

  final faces = <Face3>[];
  for (var r = 0; r < fracs.length - 1; r++) {
    final base = colorAt((fracs[r] + fracs[r + 1]) / 2);
    for (var s = 0; s < segments; s++) {
      // Un matiz distinto por cara, para que se lean las facetas.
      final k = 0.94 + 0.12 * (((r * 7 + s * 13 + shape.seed) % 10) / 10);
      final color = Color.from(alpha: 1, red: (base.r * k).clamp(0, 1), green: (base.g * k).clamp(0, 1), blue: (base.b * k).clamp(0, 1));
      faces.add(Face3([at(r, s), at(r + 1, s), at(r + 1, s + 1), at(r, s + 1)], color));
    }
  }
  // Tapa de la cumbre.
  final top = fracs.length - 1;
  final peak = V3(0, shape.height + shape.topRadius * 0.25, 0);
  for (var s = 0; s < segments; s++) {
    faces.add(Face3([at(top, s), peak, at(top, s + 1)], colorAt(1)));
  }
  return faces;
}

/// Ángulo de cada escalador alrededor de la montaña, en el orden de [fracs].
/// Cada uno va en el sendero a su altura; si ahí ya hay alguien se corre a
/// un lado, así quedan repartidos alrededor.
///
/// Con [me] (mi posición en la lista), yo voy el primero en mi sitio del sendero
/// y a los que caerían detrás de la montaña se los trae a la cara que miro al abrir:
/// nadie se pierde de vista si caben. Cuando ya no caben, siguen alrededor.
/// [lean] = cuánto se abre la mirada hacia un lado de mí (ver [SummitView.side]).
List<double> climberAngles(MountainShape shape, List<double> fracs, {int? me, double spacing = 0.085, double heightGap = 0.09, double lean = 0}) {
  final order = List<int>.generate(fracs.length, (i) => i)..sort((a, b) => fracs[b].compareTo(fracs[a]));
  final front = me == null ? null : shape.trailAngle(fracs[me].clamp(0.0, 1.0)) + lean;
  if (me != null) order..remove(me)..insert(0, me);
  final out = List<double>.filled(fracs.length, 0);
  final placed = <(double, double)>[]; // (frac, ángulo)
  double arc(double a, double b, double r) {
    var d = (a - b) % (2 * math.pi);
    if (d > math.pi) d = 2 * math.pi - d;
    return d * r;
  }

  for (final i in order) {
    final f = fracs[i].clamp(0.0, 1.0);
    var home = shape.trailAngle(f);
    if (front != null) {
      final off = math.atan2(math.sin(home - front), math.cos(home - front));
      // Media vuelta se encoge a la cara visible; lo que ya se ve no se mueve.
      home = front + (off.abs() <= frontArc ? off : off * frontArc / math.pi);
    }
    final r = math.max(0.05, shape.radius(f, home));
    bool free(double a, double gap) =>
        placed.every((p) => (p.$1 - f).abs() * shape.height >= heightGap || arc(p.$2, a, r) >= gap - 1e-6);
    bool inFront(double a) => front == null || math.cos(a - front) >= math.cos(frontArc + 0.15);
    var angle = home;
    // Primero con holgura y a la vista; si no cabe, más juntos (arriba la montaña
    // es angosto) y, al final, por detrás.
    search:
    for (final (visibleOnly, tight) in [if (front != null) ...const [(true, 1.0), (true, 0.6)], const (false, 1.0), const (false, 0.5), const (false, 0.25)]) {
      final step = spacing * tight / r;
      final tries = math.max(1, (math.pi / step).floor());
      for (var k = 0; k <= 2 * tries; k++) {
        final candidate = home + (k.isOdd ? 1 : -1) * ((k + 1) ~/ 2) * step;
        if (free(candidate, spacing * tight) && (!visibleOnly || inFront(candidate))) {
          angle = candidate;
          break search;
        }
      }
    }
    placed.add((f, angle));
    out[i] = angle;
  }
  return out;
}

// ───── Personaje ─────

const _ink = Color(0xFF141415);
const _trousers = Color(0xFF3A3A3E);
const _white = Color(0xFFF2F2F2);
const _grey = Color(0xFFA1A1A6);
const _gold = Color(0xFFE8B021);
const _flag = Color(0xFFFF5A1F);

/// Caja entre dos esquinas, o tronco de pirámide si se da otro tamaño arriba
/// ([topHalfX]/[topHalfZ]): así el torso pasa de «pera» a «V» según la forma.
List<Face3> box(V3 min, V3 max, Color color, {double? topHalfX, double? topHalfZ}) {
  final cx = (min.x + max.x) / 2;
  final cz = (min.z + max.z) / 2;
  final bx = (max.x - min.x) / 2;
  final bz = (max.z - min.z) / 2;
  final tx = topHalfX ?? bx;
  final tz = topHalfZ ?? bz;
  final a = V3(cx - bx, min.y, cz - bz), b = V3(cx + bx, min.y, cz - bz);
  final c = V3(cx + bx, min.y, cz + bz), d = V3(cx - bx, min.y, cz + bz);
  final e = V3(cx - tx, max.y, cz - tz), f = V3(cx + tx, max.y, cz - tz);
  final g = V3(cx + tx, max.y, cz + tz), h = V3(cx - tx, max.y, cz + tz);
  return [
    Face3([d, c, g, h], color), // frente (+z)
    Face3([b, a, e, f], color), // espalda
    Face3([c, b, f, g], color), // +x
    Face3([a, d, h, e], color), // −x
    Face3([h, g, f, e], color), // arriba
    Face3([a, b, c, d], color), // abajo
  ];
}

/// Marca plana sobre un plano frontal (ojos, boca, cejas): rectángulo de
/// [w]×[h] centrado en (x, y), girado [tilt] radianes.
Face3 _mark(double x, double y, double z, double w, double h, Color color, {double tilt = 0}) {
  V3 p(double dx, double dy) =>
      V3(x + dx * math.cos(tilt) - dy * math.sin(tilt), y + dx * math.sin(tilt) + dy * math.cos(tilt), z);
  return Face3([p(-w / 2, -h / 2), p(w / 2, -h / 2), p(w / 2, h / 2), p(-w / 2, h / 2)], color, flat: true);
}

/// Estado del personaje (igual que `ClimberMood` del avatar plano).
enum Mood3 { ok, suffering, tired }

/// Personaje de bloques en coordenadas propias: pies en el origen, mira
/// hacia +z y mide 1 de alto (sin contar la bandera). [stage] 0–4 cambia el
/// cuerpo; [gear] son ids de la tienda.
List<Face3> characterFaces(ClimberLook look, {int stage = 2, Set<String> gear = const {}, Mood3 mood = Mood3.ok, bool flag = false}) {
  final s = stage.clamp(0, 4);
  final coat = gear.contains('gear_abrigo');
  final pad = coat ? 0.014 : 0.0;
  final shoulder = const [0.150, 0.160, 0.175, 0.190, 0.205][s] + pad;
  final waist = const [0.172, 0.150, 0.135, 0.125, 0.120][s] + pad;
  final belly = const [0.115, 0.095, 0.082, 0.080, 0.080][s] + pad;
  final chest = const [0.080, 0.080, 0.084, 0.090, 0.096][s] + pad;
  final arm = const [0.054, 0.060, 0.068, 0.076, 0.085][s] + pad * 0.6;
  final leg = const [0.105, 0.108, 0.114, 0.122, 0.130][s];
  final skin = look.skinColor;
  final clothes = look.clothes;
  final hair = look.hairTint;
  final faces = <Face3>[];

  // Piernas, zapatillas y crampones.
  for (final side in [-1.0, 1.0]) {
    final x = side * math.max(leg / 2 + 0.004, waist - leg / 2 - 0.012);
    faces.addAll(box(V3(x - leg / 2, 0.05, -0.065), V3(x + leg / 2, 0.41, 0.065), _trousers));
    faces.addAll(box(V3(x - leg / 2 - 0.004, 0, -0.07), V3(x + leg / 2 + 0.004, 0.05, 0.11), _white));
    if (gear.contains('gear_crampones')) {
      faces.addAll(box(V3(x - leg / 2 - 0.012, -0.022, -0.08), V3(x + leg / 2 + 0.012, 0, 0.12), _grey));
    }
  }

  // Torso: ancho de cintura abajo, de hombros arriba.
  faces.addAll(box(V3(-waist, 0.40, -belly), V3(waist, 0.71, belly), clothes, topHalfX: shoulder, topHalfZ: chest));
  if (coat) faces.add(_mark(0, 0.55, belly * 0.5 + chest * 0.5 + 0.004, 0.012, 0.27, _ink));
  if (gear.contains('gear_cuerda')) {
    // Cuerda terciada, por delante y por detrás.
    for (final z in [1.0, -1.0]) {
      for (final off in [0.0, 0.035]) {
        final a = V3(-shoulder + 0.02, 0.70 - off, z * (chest + 0.004));
        final b = V3(waist - 0.02, 0.44 - off + 0.035, z * (belly + 0.004));
        const w = V3(0, 0.022, 0);
        faces.add(Face3(z > 0 ? [a - w, b - w, b, a] : [b - w, a - w, a, b], _gold, flat: true));
      }
    }
  }

  // Brazos y manos; con bandera, el derecho va arriba.
  for (final side in [-1.0, 1.0]) {
    final x = side * (shoulder + arm / 2 - 0.006);
    if (flag && side > 0) {
      faces.addAll(box(V3(x - arm / 2, 0.64, -arm / 2), V3(x + arm / 2, 0.93, arm / 2), clothes));
      faces.addAll(box(V3(x - arm / 2, 0.93, -arm / 2), V3(x + arm / 2, 0.985, arm / 2), skin));
      faces.addAll(box(V3(x - 0.008, 0.90, -0.008), V3(x + 0.008, 1.46, 0.008), _white));
      faces.add(Face3([V3(x + 0.008, 1.45, 0), V3(x + 0.008, 1.27, 0), V3(x + 0.24, 1.36, 0)], _flag, twoSided: true, flat: true));
    } else {
      faces.addAll(box(V3(x - arm / 2, 0.44, -arm / 2), V3(x + arm / 2, 0.70, arm / 2), clothes));
      faces.addAll(box(V3(x - arm / 2, 0.385, -arm / 2), V3(x + arm / 2, 0.44, arm / 2), skin));
    }
  }

  // Cuello (o bufanda) y cabeza.
  faces.addAll(box(const V3(-0.045, 0.70, -0.045), const V3(0.045, 0.75, 0.045), skin));
  if (coat) faces.addAll(box(const V3(-0.085, 0.69, -0.085), const V3(0.085, 0.755, 0.085), _white));
  const hw = 0.118, hd = 0.112, y0 = 0.745, y1 = 0.985;
  faces.addAll(box(const V3(-hw, y0, -hd), const V3(hw, y1, hd), skin));

  // Pelo.
  void cap(double half, double from, double to) => faces.addAll(box(V3(-half, from, -half + 0.004), V3(half, to, half - 0.004), hair));
  void back(double from) => faces.addAll(box(V3(-hw - 0.008, from, -hd - 0.016), V3(hw + 0.008, y1, -hd + 0.03), hair));
  switch (look.hair) {
    case 1:
      cap(hw + 0.008, y1 - 0.035, y1 + 0.02);
      back(y0 + 0.09);
    case 2:
      cap(hw + 0.008, y1 - 0.03, y1 + 0.02);
      back(y0 + 0.09);
      faces.addAll(box(const V3(-0.085, y1 + 0.01, 0.01), const V3(0.085, y1 + 0.075, hd + 0.02), hair, topHalfX: 0.06, topHalfZ: 0.03));
    case 3:
      cap(hw + 0.008, y1 - 0.035, y1 + 0.02);
      back(y0 - 0.11);
      for (final side in [-1.0, 1.0]) {
        faces.addAll(box(V3(side * (hw + 0.012) - 0.014, y0 - 0.08, -hd), V3(side * (hw + 0.012) + 0.014, y1 - 0.02, 0.01), hair));
      }
    case 4:
      cap(hw + 0.008, y1 - 0.035, y1 + 0.02);
      back(y0 + 0.09);
      faces.addAll(box(const V3(-0.05, y1 + 0.02, -0.07), const V3(0.05, y1 + 0.105, 0.03), hair));
    case 5:
      cap(hw + 0.03, y1 - 0.06, y1 + 0.05);
      faces.addAll(box(V3(-hw - 0.03, y0 + 0.05, -hd - 0.03), V3(hw + 0.03, y1, -hd + 0.05), hair));
  }

  // Gorro con visera y capucha del impermeable.
  if (gear.contains('gear_gorro')) {
    faces.addAll(box(V3(-hw - 0.014, y1 - 0.05, -hd - 0.014), V3(hw + 0.014, y1 + 0.035, hd + 0.014), _white));
    faces.addAll(box(V3(-0.1, y1 - 0.05, hd), V3(0.1, y1 - 0.03, hd + 0.1), _white));
  }
  if (gear.contains('gear_impermeable')) {
    faces.addAll(box(V3(-hw - 0.03, y0 - 0.03, -hd - 0.035), V3(hw + 0.03, y1 + 0.06, -hd - 0.012), clothes));
    faces.addAll(box(V3(-hw - 0.03, y1 + 0.04, -hd - 0.035), V3(hw + 0.03, y1 + 0.06, hd * 0.5), clothes));
    for (final side in [-1.0, 1.0]) {
      faces.addAll(box(V3(side * (hw + 0.022) - 0.008, y0 - 0.03, -hd - 0.03), V3(side * (hw + 0.022) + 0.008, y1 + 0.05, hd * 0.4), clothes));
    }
  }

  // Cara: marcas planas un pelo por delante de la cabeza.
  const fz = hd + 0.003, ey = 0.895, ex = 0.052, my = 0.815;
  void eyes({bool thin = false, bool wink = false}) {
    faces.add(_mark(-ex, ey, fz, 0.03, thin ? 0.01 : 0.03, _ink));
    faces.add(_mark(ex, ey, fz, 0.03, thin || wink ? 0.01 : 0.03, _ink));
  }

  void brows(double tilt) {
    faces.add(_mark(-ex, ey + 0.038, fz, 0.045, 0.011, _ink, tilt: -tilt));
    faces.add(_mark(ex, ey + 0.038, fz, 0.045, 0.011, _ink, tilt: tilt));
  }

  // Boca: tramo central y dos comisuras que suben (sonrisa) o bajan (apuro).
  void mouth(double w, {double curve = 0, double x = 0}) {
    faces.add(_mark(x, my, fz, w, 0.012, _ink));
    if (curve != 0) {
      faces.add(_mark(x - w / 2 - 0.008, my + curve, fz, 0.022, 0.012, _ink));
      faces.add(_mark(x + w / 2 + 0.008, my + curve, fz, 0.022, 0.012, _ink));
    }
  }

  if (mood == Mood3.tired) {
    eyes(thin: true);
    faces.add(_mark(0, my, fz, 0.03, 0.03, _ink));
  } else if (mood == Mood3.suffering) {
    eyes();
    brows(-0.45);
    mouth(0.05, curve: -0.014);
  } else {
    switch (look.face) {
      case 1:
        eyes();
        mouth(0.07, curve: 0.014);
      case 2:
        eyes();
        brows(0.4);
        mouth(0.06);
      case 3:
        eyes(wink: true);
        mouth(0.06, curve: 0.014, x: 0.012);
      case 4:
        eyes(thin: true);
        mouth(0.035);
      default:
        eyes();
        mouth(0.06);
    }
  }
  if (mood == Mood3.suffering) {
    // Tiritona: rombos a los lados de la cabeza.
    for (final side in [-1.0, 1.0]) {
      final c = V3(side * 0.22, 0.9, 0);
      faces.add(Face3([c + const V3(0, 0.035, 0), c + const V3(-0.02, 0, 0), c + const V3(0, -0.035, 0), c + const V3(0.02, 0, 0)], _gold, twoSided: true, flat: true));
    }
  }
  return faces;
}

/// Coloca un personaje en el mundo: [height] de alto, pies en [feet] y
/// mirando hacia el ángulo [facing] (0 = +x). [lean] lo inclina hacia delante.
List<Face3> placeFaces(List<Face3> faces, {required V3 feet, required double facing, double height = 0.13, double lean = 0}) {
  final front = V3(math.cos(facing), 0, math.sin(facing));
  final side = V3.up.cross(front);
  final cl = math.cos(lean), sl = math.sin(lean);
  V3 move(V3 p) {
    // Inclinación hacia delante con los pies fijos.
    final y = p.y * cl - p.z * sl;
    final z = p.y * sl + p.z * cl;
    return feet + side * (p.x * height) + V3.up * (y * height) + front * (z * height);
  }

  return [for (final f in faces) Face3([for (final p in f.pts) move(p)], f.color, twoSided: f.twoSided, flat: f.flat)];
}

// ───── Mirada ─────

/// Hacia dónde se mira en La Expedición. De cerca ([zoom] 0) la cámara va
/// pegada a la ladera, a la altura [level], un poco de costado para que se vea
/// también el paisaje; de lejos ([zoom] 1) entra la montaña entera.
class SummitView {
  final double yaw;
  final double level;
  final double zoom;
  const SummitView({required this.yaw, this.level = 0, this.zoom = 0});

  /// Cuánto de costado se mira la ladera (radianes).
  static const side = 1.0;

  /// Alto de una persona en la montaña, en las mismas unidades que su alto.
  static const person = 0.1;
  static const _near = 1.5, _far = 3.2;

  /// Píxeles por unidad de cerca: la persona ocupa casi un cuarto del alto.
  static double nearScale(Size size) => (size.height * 0.25).clamp(84.0, 150.0) / person;

  /// Píxeles por unidad para que quepa toda, a lo ancho y a lo alto. [foot] =
  /// lo que tapan los botones de abajo.
  static double farScale(Size size, MountainShape shape, {double foot = 0}) {
    final wide = (size.width - 16) * 0.46 / shape.baseRadius;
    final tall = (size.height - foot - 50) * 0.8 / shape.height;
    return math.max(20.0, math.min(wide, tall));
  }

  double scale(Size size, MountainShape shape, {double foot = 0}) =>
      nearScale(size) * math.pow(farScale(size, shape, foot: foot) / nearScale(size), zoom).toDouble();

  Camera3 camera(Size size, MountainShape shape, {double foot = 0, double? centerY}) {
    double mix(double a, double b) => a + (b - a) * zoom;
    final distance = mix(_near, _far);
    final close = shape.surface(level, yaw - side) + V3(0, person * 0.6, 0);
    final all = V3(0, shape.height * 0.47, 0);
    return Camera3(
      yaw: yaw,
      viewport: size,
      distance: distance,
      focal: scale(size, shape, foot: foot) * distance,
      pitch: mix(0.13, 0.26),
      target: close * (1 - zoom) + all * zoom,
      centerY: centerY ?? mix(0.54 - foot * 0.25 / size.height, 0.56 - foot * 0.5 / size.height),
    );
  }

  /// La mirada tras arrastrar [delta] píxeles: la montaña sigue al dedo.
  SummitView drag(Offset delta, Size size, MountainShape shape) {
    final s = scale(size, shape);
    final r = shape.radius(level, yaw - side);
    final turn = (1 / (r * s * (0.5 + 0.5 * zoom))).clamp(0.002, 0.012);
    return SummitView(
      yaw: yaw + delta.dx * turn,
      level: (level + delta.dy * (1 - zoom) / (s * shape.height)).clamp(0.0, 1.0),
      zoom: zoom,
    );
  }

  /// La mirada tras separar o juntar dos dedos ([factor] > 1 acerca).
  SummitView pinch(double factor, Size size, MountainShape shape) {
    final range = math.log(nearScale(size) / farScale(size, shape));
    if (range < 0.05 || factor <= 0) return this;
    return SummitView(yaw: yaw, level: level, zoom: (zoom - math.log(factor) / range).clamp(0.0, 1.0));
  }

  static SummitView lerp(SummitView a, SummitView b, double t) => SummitView(
        yaw: a.yaw + (b.yaw - a.yaw) * t,
        level: a.level + (b.level - a.level) * t,
        zoom: a.zoom + (b.zoom - a.zoom) * t,
      );

  /// Cuánto se parecen dos miradas (0 = iguales), para saber qué botón marcar.
  double distanceTo(SummitView o) => (math.sin((yaw - o.yaw) / 2).abs() * 2) + (level - o.level).abs() * 4 + (zoom - o.zoom).abs() * 2;
}

// ───── Lo que hay en la ladera ─────

/// Pirámide de [sides] lados con la base en [c].
List<Face3> cone(V3 c, double radius, double height, Color color, {int sides = 5, double turn = 0}) {
  final top = c + V3(0, height, 0);
  final ring = [for (var i = 0; i < sides; i++) c + V3(radius * math.cos(turn + i * 2 * math.pi / sides), 0, radius * math.sin(turn + i * 2 * math.pi / sides))];
  return [for (var i = 0; i < sides; i++) Face3([ring[i], top, ring[(i + 1) % sides]], color)];
}

/// Una planta o piedra de la ladera, ya armada.
class Prop3 {
  final double frac;
  final double angle;
  final V3 feet;
  final List<Face3> faces;
  const Prop3(this.frac, this.angle, this.feet, this.faces);
}

/// Plantas abajo, piedras en medio y bloques de hielo en la nieve: de cerca dan
/// el tamaño de la montaña. Siempre en el mismo sitio (salen de la semilla) y
/// nunca encima del sendero.
List<Prop3> slopeProps(MountainShape shape, {required String Function(double frac) zoneAt, required String plant, required Color plantColor, required Color Function(String kind) zoneColor, int count = 150}) {
  final rnd = math.Random(shape.seed);
  final out = <Prop3>[];
  Color darker(Color c, double k) => Color.from(alpha: 1, red: c.r * k, green: c.g * k, blue: c.b * k);
  for (var i = 0; i < count; i++) {
    // Más abajo que arriba: la base es más ancha.
    final f = 0.01 + 0.9 * math.pow(rnd.nextDouble(), 1.35).toDouble();
    final a = rnd.nextDouble() * 2 * math.pi;
    final size = 0.7 + rnd.nextDouble() * 0.7;
    final turn = rnd.nextDouble() * math.pi;
    final r = shape.radius(f, a);
    // Lejos del sendero, en cualquiera de sus vueltas.
    var clear = true;
    for (var lap = -1; lap <= shape.turns.ceil(); lap++) {
      final tf = (a + lap * 2 * math.pi) / (shape.turns * 2 * math.pi);
      if (tf >= -0.05 && tf <= 1.05 && (tf - f).abs() * shape.height < 0.11) clear = false;
    }
    if (!clear || r < 0.1) continue;
    final feet = shape.surface(f, a, lift: -0.006);
    final kind = zoneAt(f);
    final faces = switch (kind) {
      'nieve' => cone(feet, 0.03 * size, 0.045 * size, const Color(0xFFFFFFFF), sides: 4, turn: turn),
      'frio' || 'pared' => cone(feet, 0.032 * size, 0.036 * size, darker(zoneColor(kind), 0.8), turn: turn),
      _ => switch (plant) {
          'tree' => [
              ...box(feet + const V3(-0.006, 0, -0.006), feet + V3(0.006, 0.035 * size, 0.006), const Color(0xFF6B4A2E)),
              ...cone(feet + V3(0, 0.025 * size, 0), 0.042 * size, 0.07 * size, plantColor, turn: turn),
              ...cone(feet + V3(0, 0.06 * size, 0), 0.03 * size, 0.06 * size, plantColor, turn: turn),
            ],
          'cactus' when i % 3 == 0 => [
              ...box(feet + const V3(-0.008, 0, -0.008), feet + V3(0.008, 0.075 * size, 0.008), plantColor),
              ...box(feet + V3(-0.028, 0.03 * size, -0.006), feet + V3(-0.016, 0.06 * size, 0.006), plantColor),
              ...box(feet + V3(-0.028, 0.03 * size, -0.006), feet + V3(0, 0.042 * size, 0.006), plantColor),
            ],
          'ichu' when i % 2 == 0 => cone(feet, 0.02 * size, 0.035 * size, plantColor, turn: turn),
          _ => cone(feet, 0.03 * size, 0.026 * size, darker(zoneColor(kind), 0.78), turn: turn),
        },
    };
    out.add(Prop3(f, a, feet, faces));
  }
  return out;
}

/// Hasta dónde se reparte a la gente a cada lado de quien mira (radianes).
const frontArc = 1.1;

/// Lo que está justo detrás del borde: se pinta antes que la montaña, así asoma
/// en vez de aparecer de golpe.
bool peeksBehind(double angle, double frac, double yaw) => !facesCamera(angle, frac, yaw) && math.cos(angle - yaw) > -0.45;

/// ¿Se ve desde la cámara quien está en ese ángulo de la montaña? Los de la
/// cumbre se ven desde cualquier lado.
bool facesCamera(double angle, double frac, double yaw) => frac >= 0.97 || math.cos(angle - yaw) > 0.08;
