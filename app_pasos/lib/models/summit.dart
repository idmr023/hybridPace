import 'climber_look.dart';

/// Modelos de La Expedición (backend: GET /api/summit). Ver docs/EXPEDICION.md.

double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;
int _i(dynamic v) => (v as num?)?.toInt() ?? 0;
List<Map<String, dynamic>> _maps(dynamic v) =>
    ((v as List?) ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

/// Pieza del equipo: no hace más fuerte, evita subir a la mitad en su tramo.
class SummitGear {
  final String id;
  final String name;
  final String description;
  final int price;
  final bool owned;
  final bool neededNow;

  const SummitGear({
    required this.id,
    required this.name,
    this.description = '',
    this.price = 0,
    this.owned = false,
    this.neededNow = false,
  });

  factory SummitGear.fromJson(Map<String, dynamic> j) => SummitGear(
        id: j['id'] ?? '',
        name: j['name'] ?? '',
        description: j['description'] ?? '',
        price: _i(j['price']),
        owned: j['owned'] == true,
        neededNow: j['neededNow'] == true,
      );
}

/// Tramo de la montaña: de [from] a [to] (fracción 0..1 de la subida).
class SummitZone {
  final String kind; // base | calor | lluvia | frio | nieve | pared
  final String label;
  final double from;
  final double to;
  final int fromM;
  final int toM;
  final SummitGear? gear;

  const SummitZone({
    required this.kind,
    required this.label,
    required this.from,
    required this.to,
    this.fromM = 0,
    this.toM = 0,
    this.gear,
  });

  factory SummitZone.fromJson(Map<String, dynamic> j) => SummitZone(
        kind: j['kind'] ?? 'base',
        label: j['label'] ?? '',
        from: _d(j['from']),
        to: _d(j['to']),
        fromM: _i(j['fromM']),
        toM: _i(j['toM']),
        gear: j['gear'] is Map ? SummitGear.fromJson(Map<String, dynamic>.from(j['gear'])) : null,
      );
}

/// Parada del camino: para seguir hay que moverse o hacer una tarea de la app.
class SummitStop {
  final int index;
  final double at; // 0..1 de la subida
  final int atM;
  final String title;
  final String game; // jump | march | balance
  final bool passed;
  const SummitStop({required this.index, required this.at, this.atM = 0, this.title = '', this.game = 'jump', this.passed = false});

  factory SummitStop.fromJson(Map<String, dynamic> j) =>
      SummitStop(index: _i(j['index']), at: _d(j['at']), atM: _i(j['atM']), title: j['title'] ?? '', game: j['game'] ?? 'jump', passed: j['passed'] == true);
}

/// Lo que se puede hacer en vez del juego, con lo que la app ya tiene.
class SummitTask {
  final String id; // poster | food | test | checkin | cheer | duel
  final String title;
  final String text;
  final String place; // AppPlaces
  final int need;
  final int done;
  const SummitTask({required this.id, required this.title, this.text = '', this.place = '', this.need = 1, this.done = 0});

  bool get ready => done >= need;

  factory SummitTask.fromJson(Map<String, dynamic> j) =>
      SummitTask(id: j['id'] ?? '', title: j['title'] ?? '', text: j['text'] ?? '', place: j['place'] ?? '', need: _i(j['need']), done: _i(j['done']));
}

/// La parada en la que espero ahora.
class SummitGate {
  final int index;
  final String title;
  final String text;
  final String game;
  final int goal; // saltos, pasos o segundos
  final int waitingM; // metros guardados que subo al pasar
  final SummitTask? task;
  const SummitGate({required this.index, this.title = '', this.text = '', this.game = 'jump', this.goal = 8, this.waitingM = 0, this.task});

  factory SummitGate.fromJson(Map<String, dynamic> j) => SummitGate(
        index: _i(j['index']),
        title: j['title'] ?? '',
        text: j['text'] ?? '',
        game: j['game'] ?? 'jump',
        goal: _i(j['goal']),
        waitingM: _i(j['waitingM']),
        task: j['task'] is Map ? SummitTask.fromJson(Map<String, dynamic>.from(j['task'])) : null,
      );
}

/// Cómo quedé la semana pasada con la gente de mi nivel.
class SummitResult {
  final String week;
  final int rank;
  final int pointsDelta;
  const SummitResult({required this.week, this.rank = 0, this.pointsDelta = 0});
}

class SummitMountain {
  final String key;
  final String name;
  final String place;
  final String kind; // nevado | duna | volcan | selva | puna
  final int baseM;
  final int summitM;
  final List<SummitZone> zones;
  final List<SummitGear> gear; // solo en la montaña de la próxima semana
  final List<SummitStop> stops;

  const SummitMountain({
    required this.key,
    required this.name,
    this.place = '',
    this.kind = 'nevado',
    this.baseM = 0,
    this.summitM = 0,
    this.zones = const [],
    this.gear = const [],
    this.stops = const [],
  });

  factory SummitMountain.fromJson(Map<String, dynamic> j) => SummitMountain(
        key: j['key'] ?? '',
        name: j['name'] ?? '',
        place: j['place'] ?? '',
        kind: j['kind'] ?? 'nevado',
        baseM: _i(j['baseM']),
        summitM: _i(j['summitM']),
        zones: _maps(j['zones']).map(SummitZone.fromJson).toList(),
        gear: _maps(j['gear']).map(SummitGear.fromJson).toList(),
        stops: _maps(j['stops']).map(SummitStop.fromJson).toList(),
      );

  static const kindNames = {
    'nevado': 'Nevado',
    'duna': 'Duna',
    'volcan': 'Volcán',
    'selva': 'Selva',
    'puna': 'Puna',
  };

  /// Nombre de la competencia de esa semana: «Expedición Huascarán».
  String get expedition => 'Expedición ${name.replaceFirst('Montaña ', '')}';

  String get kindName => kindNames[kind] ?? 'Montaña';
}

/// Alguien subiendo la montaña (yo, un amigo o alguien de mi grupo de liga).
class SummitClimber {
  final String id;
  final String name;
  final ClimberLook look;
  final int level;
  final bool isMe;
  final bool isFriend;

  /// Es de mi grupo de la semana: gente de mi nivel.
  final bool isRival;
  final bool cheeredByMe;

  /// Estela de la tienda: el color del camino que ya subió.
  final String? trail;
  final double frac; // 0 = base, 1 = cumbre
  final int altitudeM;
  final String zone;
  final bool summited;
  final bool fatigued;
  final bool suffering;
  final String? missingGear;
  final int idleDays;
  final int stage; // forma del avatar, 0..4
  final int activeDays;
  final int points;
  final int todayPoints;
  final int position;
  final List<String> gear;

  const SummitClimber({
    required this.id,
    required this.name,
    this.look = const ClimberLook(),
    this.level = 0,
    this.isMe = false,
    this.isFriend = false,
    this.isRival = false,
    this.trail,
    this.cheeredByMe = false,
    this.frac = 0,
    this.altitudeM = 0,
    this.zone = 'base',
    this.summited = false,
    this.fatigued = false,
    this.suffering = false,
    this.missingGear,
    this.idleDays = 0,
    this.stage = 0,
    this.activeDays = 0,
    this.points = 0,
    this.todayPoints = 0,
    this.position = 0,
    this.gear = const [],
  });

  factory SummitClimber.fromJson(Map<String, dynamic> j) => SummitClimber(
        id: j['id'] ?? '',
        name: j['name'] ?? '',
        look: ClimberLook.fromJson(j['look']),
        level: _i(j['level']),
        isMe: j['isMe'] == true,
        isFriend: j['isFriend'] == true,
        isRival: j['isRival'] == true,
        trail: j['trail'] as String?,
        cheeredByMe: j['cheeredByMe'] == true,
        frac: _d(j['frac']).clamp(0, 1).toDouble(),
        altitudeM: _i(j['altitudeM']),
        zone: j['zone'] ?? 'base',
        summited: j['summited'] == true,
        fatigued: j['fatigued'] == true,
        suffering: j['suffering'] == true,
        missingGear: j['missingGear'] as String?,
        idleDays: _i(j['idleDays']),
        stage: _i(j['stage']).clamp(0, 4),
        activeDays: _i(j['activeDays']),
        points: _i(j['points']),
        todayPoints: _i(j['todayPoints']),
        position: _i(j['position']),
        gear: ((j['gear'] as List?) ?? const []).map((e) => e.toString()).toList(),
      );
}

/// Cumbre de la semana pasada sin cobrar.
class SummitPending {
  final String mountain;
  final int reward;
  const SummitPending({required this.mountain, this.reward = 0});
}

/// Todo lo que pinta la pantalla de la montaña de la semana.
class SummitState {
  final String weekKey;
  final int daysLeft;
  final SummitMountain mountain;
  final SummitMountain? next;
  final SummitClimber? me;
  final double todayFilled; // 0..1 de lo que se puede subir hoy
  final int restLeft;
  final int reward;
  final bool canClaim;
  final bool claimed;

  /// Último día para entrenar antes de que el avatar empiece a bajar.
  final DateTime? trainBy;
  final SummitPending? lastWeek;
  final List<SummitClimber> climbers;
  final List<SummitGear> gear;

  /// Parada en la que espero, o null si el camino está libre.
  final SummitGate? gate;

  /// Pasos extra por el puesto si planto la bandera ahora.
  final int placeBonus;
  final SummitResult? result;

  /// Con gente de mi nivel: cuántos suman puntos y cuántos pierden.
  final int groupUp;
  final int groupDown;
  final List<String> cheers; // nombres de quienes me animaron esta semana
  final Map<String, dynamic> rules;

  const SummitState({
    required this.weekKey,
    required this.mountain,
    this.daysLeft = 0,
    this.next,
    this.me,
    this.todayFilled = 0,
    this.restLeft = 0,
    this.reward = 0,
    this.canClaim = false,
    this.claimed = false,
    this.trainBy,
    this.lastWeek,
    this.climbers = const [],
    this.gear = const [],
    this.gate,
    this.placeBonus = 0,
    this.result,
    this.groupUp = 0,
    this.groupDown = 0,
    this.cheers = const [],
    this.rules = const {},
  });

  List<SummitClimber> get friends => [for (final c in climbers) if (c.isMe || c.isFriend) c];
  List<SummitClimber> get level => [for (final c in climbers) if (c.isMe || c.isRival) c];

  /// Metros que sube entrenar [points] hoy, con el tope del día y a la mitad si
  /// falta el equipo del tramo. Aproximado: el tramo puede cambiar en el camino.
  int gainFor(num points) {
    final m = me;
    if (m == null || m.summited || points <= 0) return 0;
    final full = (rules['fullDayPoints'] as num?)?.toDouble() ?? 150;
    final cap = (rules['dayCap'] as num?)?.toDouble() ?? 0.2;
    var up = (points / full).clamp(0.0, (1 - todayFilled).clamp(0.0, 1.0)) * cap;
    if (m.suffering) up *= (rules['noGearFactor'] as num?)?.toDouble() ?? 0.5;
    return ((up > 1 - m.frac ? 1 - m.frac : up) * (mountain.summitM - mountain.baseM)).round();
  }

  factory SummitState.fromJson(Map<String, dynamic> j) {
    final week = Map<String, dynamic>.from((j['week'] as Map?) ?? const {});
    final me = j['me'] is Map ? Map<String, dynamic>.from(j['me']) : null;
    final last = j['lastWeek'] is Map ? Map<String, dynamic>.from(j['lastWeek']) : null;
    final result = j['result'] is Map ? Map<String, dynamic>.from(j['result']) : null;
    final group = j['group'] is Map ? Map<String, dynamic>.from(j['group']) : const <String, dynamic>{};
    return SummitState(
      weekKey: week['key'] ?? '',
      daysLeft: _i(week['daysLeft']),
      mountain: SummitMountain.fromJson(Map<String, dynamic>.from((j['mountain'] as Map?) ?? const {})),
      next: j['next'] is Map ? SummitMountain.fromJson(Map<String, dynamic>.from(j['next'])) : null,
      me: me == null ? null : SummitClimber.fromJson(me),
      todayFilled: _d(me?['todayFilled']).clamp(0, 1).toDouble(),
      restLeft: _i(me?['restLeft']),
      reward: _i(me?['reward']),
      canClaim: me?['canClaim'] == true,
      claimed: me?['claimed'] == true,
      trainBy: DateTime.tryParse(me?['trainBy']?.toString() ?? ''),
      lastWeek: last == null ? null : SummitPending(mountain: ((last['mountain'] as Map?)?['name'] ?? '').toString(), reward: _i(last['reward'])),
      climbers: _maps(j['climbers']).map(SummitClimber.fromJson).toList(),
      gear: _maps(j['gear']).map(SummitGear.fromJson).toList(),
      gate: me?['stop'] is Map ? SummitGate.fromJson(Map<String, dynamic>.from(me!['stop'])) : null,
      placeBonus: _i(me?['placeBonus']),
      result: result == null ? null : SummitResult(week: '${result['week'] ?? ''}', rank: _i(result['finalRank']), pointsDelta: _i(result['pointsDelta'])),
      groupUp: _i(group['promote']),
      groupDown: _i(group['demote']),
      cheers: _maps(j['cheers']).map((c) => (c['name'] ?? '').toString()).where((n) => n.isNotEmpty).toList(),
      rules: Map<String, dynamic>.from((j['rules'] as Map?) ?? const {}),
    );
  }
}
