import 'package:app_pasos/models/climber_look.dart';
import 'package:app_pasos/models/summit.dart';
import 'package:app_pasos/screens/summit/summit_screen.dart';
import 'package:app_pasos/screens/summit/summit_share_screen.dart';
import 'package:app_pasos/services/summit_api.dart';
import 'package:app_pasos/services/summit_live.dart';
import 'package:app_pasos/utils/summit_3d.dart';
import 'package:app_pasos/utils/summit_place.dart';
import 'package:app_pasos/widgets/summit_3d_view.dart';
import 'package:app_pasos/widgets/summit_hero.dart';
import 'package:app_pasos/widgets/climber_avatar.dart';
import 'package:app_pasos/utils/summit_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _gear(String id, String name, {bool owned = false, bool neededNow = false}) =>
    {'id': id, 'name': name, 'description': 'Para su tramo', 'price': 6000, 'owned': owned, 'neededNow': neededNow};

Map<String, dynamic> _climber(String id, String name, double frac, {bool me = false, bool friend = false, Map<String, dynamic> extra = const {}}) => {
      'id': id,
      'name': name,
      'look': {'skin': 2, 'face': 1, 'hair': 3, 'hairColor': 1, 'color': 2},
      'level': 7,
      'isMe': me,
      'isFriend': friend,
      'cheeredByMe': false,
      'frac': frac,
      'altitudeM': (3050 + frac * 3718).round(),
      'zone': frac < 0.25 ? 'base' : 'frio',
      'summited': frac >= 1,
      'fatigued': false,
      'suffering': false,
      'missingGear': null,
      'idleDays': 0,
      'stage': 2,
      'activeDays': 11,
      'points': 300,
      'todayPoints': 75,
      'position': 1,
      'gear': <String>[],
      ...extra,
    };

Map<String, dynamic> _state({bool canClaim = false, bool suffering = true, bool claimed = false, Map<String, dynamic>? gate}) {
  final me = _climber('me', 'Iván', canClaim ? 1 : 0.31, me: true, extra: {
    'position': canClaim ? 1 : 2,
    'suffering': suffering && !canClaim,
    'missingGear': suffering && !canClaim ? 'gear_abrigo' : null,
  });
  return {
    'week': {'key': '2027-W01', 'daysLeft': 4},
    'mountain': {
      'key': 'huascaran', 'name': 'Huascarán', 'place': 'Áncash', 'kind': 'nevado', 'baseM': 3050, 'summitM': 6768,
      'zones': [
        {'kind': 'base', 'label': 'Base', 'from': 0, 'to': 0.25, 'fromM': 3050, 'toM': 3980, 'gear': null},
        {'kind': 'frio', 'label': 'Frío', 'from': 0.25, 'to': 0.5, 'fromM': 3980, 'toM': 4909, 'gear': _gear('gear_abrigo', 'Abrigo')},
        {'kind': 'nieve', 'label': 'Nieve', 'from': 0.5, 'to': 0.8, 'fromM': 4909, 'toM': 6024, 'gear': _gear('gear_crampones', 'Crampones')},
        {'kind': 'pared', 'label': 'Pared empinada', 'from': 0.8, 'to': 1, 'fromM': 6024, 'toM': 6768, 'gear': _gear('gear_cuerda', 'Cuerda')},
      ],
      'stops': [
        for (final (i, at) in const [0.25, 0.5, 0.8].indexed) {'index': i, 'at': at, 'atM': 4000, 'title': 'Grieta $i', 'game': 'jump', 'passed': i == 0},
      ],
    },
    'next': {'key': 'cerro_blanco', 'name': 'Gran Duna', 'place': 'Nazca', 'kind': 'duna', 'gear': [_gear('gear_gorro', 'Gorro y cantimplora'), _gear('gear_cuerda', 'Cuerda', owned: true)]},
    'me': {
      ...me,
      'stop': gate,
      'todayFilled': 0.5,
      'restLeft': 2,
      'reward': 3000,
      'canClaim': canClaim && !claimed,
      'claimed': claimed,
    },
    'climbers': [
      _climber('ana', 'Ana', 0.62, friend: true),
      me,
      _climber('beto', 'Beto', 0, friend: true, extra: {'position': 3, 'fatigued': true, 'idleDays': 4}),
      _climber('zoe', 'Zoe', 0, extra: {'position': 4, 'isRival': true}),
    ],
    'group': {'size': 2, 'promote': 1, 'demote': 0},
    'gear': [_gear('gear_abrigo', 'Abrigo', neededNow: suffering && !canClaim), _gear('gear_crampones', 'Crampones', owned: true), _gear('gear_cuerda', 'Cuerda')],
    'cheers': [
      {'name': 'Ana', 'at': '2027-01-06T20:00:00Z'},
    ],
    'rules': {'fullDayPoints': 150, 'placeBonus': [2000, 1000, 500], 'dayCap': 0.2, 'noGearFactor': 0.5, 'restDays': 2, 'slide': 0.04, 'duelBonus': 0.03, 'maxDuelBonus': 5, 'reward': 3000},
  };
}

class _FakeApi extends SummitApi {
  Map<String, dynamic> state;
  final cheered = <String>[];
  int claims = 0, lastClaims = 0;
  _FakeApi(this.state);

  @override
  Future<SummitState> current() async => SummitState.fromJson(state);
  @override
  Future<SummitPrize> claim({bool lastWeek = false}) async {
    lastWeek ? lastClaims++ : claims++;
    return lastWeek ? const SummitPrize(reward: 3000) : const SummitPrize(reward: 4000, bonus: 1000, position: 2, racers: 4);
  }

  final seen = <String>[];
  @override
  Future<void> seenResult(String week) async => seen.add(week);

  @override
  Future<void> cheer(String userId) async => cheered.add(userId);
}

Future<void> _open(WidgetTester tester, Widget screen, {Size size = const Size(420, 2600)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SummitLive.instance.rivals.value = null;
    SummitLive.instance.state.value = null;
  });

  group('aspecto del avatar', () {
    test('lee solo índices válidos y vuelve al de serie con lo demás', () {
      expect(ClimberLook.fromJson(null), const ClimberLook());
      expect(ClimberLook.fromJson({'skin': 5, 'face': 4, 'hair': 0, 'hairColor': 5, 'color': 5}),
          const ClimberLook(skin: 5, face: 4, hair: 0, hairColor: 5, color: 5));
      expect(ClimberLook.fromJson({'skin': 99, 'face': -1, 'color': 'rojo'}), const ClimberLook());
      expect(ClimberLook.fromJson(const ClimberLook(color: 3).toJson()), const ClimberLook(color: 3));
    });

    test('la ropa de la tienda va por encima del color elegido y no se guarda', () {
      final look = ClimberLook.fromJson({'color': 2, 'outfit': 'skin_oro'});
      expect(look.clothes, ClimberLook.outfits['skin_oro']);
      expect(look.toJson().containsKey('outfit'), isFalse);
      expect(ClimberLook.fromJson({'color': 2, 'outfit': 'skin_rara'}).clothes, ClimberLook.colors[2]);
    });

    test('las paletas tienen el mismo tamaño que en el servidor', () {
      // backend/utils/climberLook.js → LOOK_OPTIONS
      expect(ClimberLook.skins.length, 6);
      expect(ClimberLook.faceCount, 5);
      expect(ClimberLook.hairCount, 6);
      expect(ClimberLook.hairColors.length, 6);
      expect(ClimberLook.colors.length, 6);
      expect(ClimberLook.faceNames.length, ClimberLook.faceCount);
      expect(ClimberLook.hairNames.length, ClimberLook.hairCount);
    });

    testWidgets('se dibuja en todas las formas, caras, peinados, estados y con todo el equipo', (tester) async {
      const gear = {'gear_gorro', 'gear_impermeable', 'gear_abrigo', 'gear_crampones', 'gear_cuerda'};
      await tester.pumpWidget(MaterialApp(
        home: SingleChildScrollView(
          child: Wrap(children: [
            for (var stage = 0; stage < 5; stage++)
              for (final mood in ClimberMood.values)
                ClimberAvatar(look: ClimberLook(face: stage, hair: stage, skin: stage, color: stage), stage: stage, mood: mood, gear: stage.isEven ? gear : const {}, flag: stage == 4),
            for (var hair = 0; hair < ClimberLook.hairCount; hair++) ClimberAvatar(look: ClimberLook(hair: hair), headOnly: true, height: 34),
          ]),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.byType(ClimberAvatar), findsNWidgets(5 * 3 + ClimberLook.hairCount));
    });

    testWidgets('el selector cambia piel, cara, peinado y ropa', (tester) async {
      tester.view.physicalSize = const Size(420, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var look = const ClimberLook();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) => ClimberLookPicker(look: look, onChanged: (l) => setState(() => look = l)),
            ),
          ),
        ),
      ));
      // Cada toque parte del aspecto ya pintado: se redibuja entre uno y otro.
      for (final key in ['look_skin_4', 'look_face_2', 'look_color_5']) {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pump();
      }
      expect(look, const ClimberLook(skin: 4, face: 2, color: 5));
      // Sin pelo no se pregunta el color de pelo.
      expect(find.byKey(const ValueKey('look_hairColor_0')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('look_hair_0')));
      await tester.pump();
      expect(look.hair, 0);
      expect(find.byKey(const ValueKey('look_hairColor_0')), findsNothing);
    });
  });

  group('reparto en la montaña 3D', () {
    final shape = MountainShape.of('nevado', 'huascaran');

    test('con pocos amigos nadie abre escondido detrás, esté a la altura que esté', () {
      for (var mine = 0; mine <= 20; mine++) {
        final fracs = [mine / 20, for (var i = 0; i < 7; i++) i / 7];
        final angles = climberAngles(shape, fracs, me: 0);
        for (var i = 0; i < fracs.length; i++) {
          expect(facesCamera(angles[i], fracs[i], angles[0]), isTrue, reason: 'yo a ${fracs[0]}, otro a ${fracs[i]}');
        }
      }
    });

    test('yo voy en mi sitio del sendero y nadie queda encima de otro', () {
      final fracs = [for (var i = 0; i < 12; i++) 0.3, 0.9];
      final angles = climberAngles(shape, fracs, me: 3);
      expect(angles[3], shape.trailAngle(0.3));
      for (var i = 0; i < 12; i++) {
        for (var j = i + 1; j < 12; j++) {
          expect((angles[i] - angles[j]).abs(), greaterThan(0.05));
        }
      }
    });

    test('con la mirada de costado también abren todos a la vista', () {
      for (var mine = 0; mine <= 20; mine++) {
        final fracs = [mine / 20, for (var i = 0; i < 7; i++) i / 7];
        final angles = climberAngles(shape, fracs, me: 0, spacing: 0.09, heightGap: 0.13, lean: SummitView.side);
        expect(angles[0], shape.trailAngle(mine / 20));
        for (var i = 0; i < fracs.length; i++) {
          expect(facesCamera(angles[i], fracs[i], angles[0] + SummitView.side), isTrue, reason: 'yo a ${fracs[0]}, otro a ${fracs[i]}');
        }
      }
    });

    test('si no caben delante, siguen alrededor en vez de amontonarse', () {
      final angles = climberAngles(shape, List.filled(30, 0.6), me: 0);
      expect(angles.map((a) => a.toStringAsFixed(3)).toSet().length, greaterThan(20));
    });
  });

  group('la cámara', () {
    final shape = MountainShape.of('nevado', 'huascaran');

    test('de cerca se me ve grande y a media pantalla; de lejos entra toda', () {
      for (final size in const [Size(320, 380), Size(360, 560), Size(420, 760), Size(900, 700)]) {
        for (final f in [0.0, 0.3, 0.8, 1.0]) {
          final view = SummitView(yaw: shape.trailAngle(f) + SummitView.side, level: f);
          final cam = view.camera(size, shape, foot: 64);
          final feet = cam.project(shape.surface(f, shape.trailAngle(f)));
          final head = cam.project(shape.surface(f, shape.trailAngle(f)) + const V3(0, SummitView.person, 0));
          expect(feet.dx, closeTo(size.width / 2, 2));
          expect(feet.dy, inInclusiveRange(size.height * 0.4, size.height * 0.72));
          expect(feet.dy - head.dy, greaterThan(75), reason: '$size');
          // La montaña mide varias pantallas.
          expect(view.scale(size, shape) * shape.height, greaterThan(size.height * 1.8));
        }
        for (final kind in ['nevado', 'duna', 'volcan', 'selva', 'puna']) {
          final m = MountainShape.of(kind, kind);
          final all = const SummitView(yaw: 1, zoom: 1).camera(size, m, foot: 64);
          expect(all.project(V3(0, m.height + 0.2, 0)).dy, greaterThan(0), reason: 'bandera, $kind $size');
          expect(all.project(V3(m.baseRadius * 0.9, 0, 0)).dy, lessThan(size.height - 50), reason: 'base, $kind $size');
        }
      }
    });

    test('arrastrar sube, baja y gira; dos dedos alejan; nunca se sale', () {
      const size = Size(360, 560);
      const v = SummitView(yaw: 1, level: 0.4);
      expect(v.drag(const Offset(0, 200), size, shape).level, greaterThan(0.45));
      expect(v.drag(const Offset(0, -200), size, shape).level, lessThan(0.35));
      expect(v.drag(const Offset(50, 0), size, shape).yaw, greaterThan(1));
      expect(v.drag(const Offset(0, 99999), size, shape).level, 1);
      expect(v.drag(const Offset(0, -99999), size, shape).level, 0);
      expect(v.pinch(0.5, size, shape).zoom, greaterThan(0.2));
      expect(v.pinch(0.001, size, shape).zoom, 1);
      expect(v.pinch(9, size, shape).zoom, 0);
    });

    test('cada montaña tiene su paisaje, distinto de los demás', () {
      const server = {'huascaran': 'nevado', 'cerro_blanco': 'duna', 'misti': 'volcan', 'machu_picchu': 'selva', 'vinicunca': 'puna', 'alpamayo': 'nevado'};
      for (final e in server.entries) {
        final p = SummitPlace.of(e.key, e.value);
        expect(p.key, e.key);
        expect(p.zones.keys, containsAll(['base', 'calor', 'lluvia', 'frio', 'nieve', 'pared']));
      }
      expect({for (final p in SummitPlace.all) p.sky.last}.length, server.length);
      expect({for (final p in SummitPlace.all) p.ground}.length, server.length);
      expect(SummitPlace.of('nueva', 'duna').key, 'cerro_blanco'); // sin paisaje propio, el de su tipo
      expect(SummitPlace.of('nueva', '').key, 'huascaran');
    });

    test('las plantas y piedras no pisan el sendero', () {
      final props = slopeProps(shape, zoneAt: (_) => 'base', plant: 'tree', plantColor: const Color(0xFF00FF00), zoneColor: (_) => const Color(0xFF888888));
      expect(props.length, greaterThan(30));
      for (final p in props) {
        for (var i = 0; i <= 200; i++) {
          expect((shape.trail(i / 200) - p.feet).length, greaterThan(0.03));
        }
      }
    });
  });

  test('aviso: a las 6 p. m. del último día que evita la bajada', () {
    SummitState at(String? day) => SummitState.fromJson({
          ..._state(),
          'me': {...(_state()['me'] as Map<String, dynamic>), 'trainBy': day},
        });
    expect(summitReminderAt(at('2027-01-08'), DateTime(2027, 1, 6, 12)), DateTime(2027, 1, 8, 18));
    expect(summitReminderAt(at('2027-01-08'), DateTime(2027, 1, 8, 19)), isNull);
    expect(summitReminderAt(at(null), DateTime(2027, 1, 6)), isNull);
  });

  group('la portada de Hoy', () {
    Widget hero() => MaterialApp(home: Scaffold(body: ListView(children: [SummitHero(header: (_, ink) => Text('Hola', style: TextStyle(color: ink)))])));
    String line() => (find.byKey(const ValueKey('home-summit-line')).evaluate().single.widget as Text).data!;

    testWidgets('sin datos invita; con datos dice mi puesto y quién va arriba', (tester) async {
      await tester.pumpWidget(hero());
      expect(find.text('La Expedición'), findsOneWidget);
      SummitLive.instance.update(SummitState.fromJson(_state(suffering: false)));
      await tester.pumpAndSettle();
      expect(find.text('Expedición Huascarán'), findsOneWidget);
      expect(line(), 'Vas 2.º de 3. Sube 1.152 m y alcanzas a Ana.');
      expect(find.text('TÚ'), findsOneWidget);
      SummitLive.instance.update(SummitState.fromJson(_state(canClaim: true)));
      await tester.pumpAndSettle();
      expect(line(), '¡Llegaste a la cima! Planta tu bandera.');
      expect(tester.takeException(), isNull);
    });

    testWidgets('dice cuánto subí desde la última vez, solo una vez', (tester) async {
      SharedPreferences.setMockInitialValues({'summit_seen': 'me|huascaran|4000'});
      SummitLive.instance.state.value = SummitState.fromJson(_state(suffering: false));
      await tester.pumpWidget(hero());
      await tester.pumpAndSettle();
      expect(line(), 'Subiste 203 m. Vas 2.º de 3.');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(hero());
      await tester.pumpAndSettle();
      expect(line(), startsWith('Vas 2.º'));
    });

    testWidgets('lo de otra cuenta u otra montaña no cuenta como subida', (tester) async {
      SharedPreferences.setMockInitialValues({'summit_seen': 'otra|huascaran|3100'});
      SummitLive.instance.state.value = SummitState.fromJson(_state(suffering: false));
      await tester.pumpWidget(hero());
      await tester.pumpAndSettle();
      expect(line(), startsWith('Vas 2.º'));
    });
  });

  group('con quién compito', () {
    SummitState crew({int friends = 0, int level = 0}) => SummitState.fromJson({
          ..._state(),
          'climbers': [
            for (var i = 0; i < friends; i++) _climber('f$i', 'F$i', 0.9 - i / 100, friend: true),
            _climber('me', 'Yo', 0.3, me: true),
            for (var i = 0; i < level; i++) _climber('l$i', 'L$i', 0.2, extra: {'isRival': true}),
          ],
        });

    test('con dos amigos o más salen ellos; con menos, gente de mi nivel', () {
      expect(rivalsShown(crew(friends: 2, level: 5), null), Rivals.friends);
      expect(rivalsShown(crew(friends: 1, level: 5), null), Rivals.level);
      expect(rivalsShown(crew(friends: 1, level: 5), Rivals.friends), Rivals.friends);
      expect(rivalsShown(crew(friends: 3, level: 5), Rivals.level), Rivals.level);
      // Sin nadie de mi nivel no hay nada que elegir; sin amigos tampoco.
      expect(rivalsShown(crew(friends: 3), Rivals.level), Rivals.friends);
      expect(rivalsShown(crew(level: 5), Rivals.friends), Rivals.level);
      expect(rivalsShown(crew(), null), Rivals.friends);
    });

    test('en la montaña caben doce: yo, los tres primeros y los más cercanos', () {
      final all = crew(friends: 20, level: 9);
      final shown = onMountain([for (final c in all.climbers) c]);
      expect(shown.length, 12);
      expect(shown.map((c) => c.id), containsAll(['f0', 'f1', 'f2', 'me', 'f19', 'l0']));
      expect(shown.map((c) => c.id).toList(), [for (final c in all.climbers) if (shown.contains(c)) c.id]); // en orden
    });
  });

  group('la línea que lo resume', () {
    String line(Map<String, dynamic> s) {
      final d = SummitState.fromJson(s);
      return summitLine(d, crewOf(d, null));
    }

    test('dice lo más importante primero', () {
      expect(line(_state()), 'Con abrigo subes el doble en este tramo. Mira tu mochila.');
      expect(line(_state(gate: {'index': 1, 'title': 'La grieta', 'waitingM': 320, 'game': 'jump', 'goal': 8})), 'Parada: La grieta. Pásala y subes 320 m de golpe.');
      expect(line({..._state(canClaim: true), 'lastWeek': {'key': 'x', 'mountain': {'name': 'Alpamayo'}, 'reward': 3000}}), contains('semana pasada'));
      expect(line(_state(canClaim: true, claimed: true)), 'Tu bandera está en la cima. El lunes: Expedición Gran Duna.');
    });

    test('después de unos días sin entrenar, invita a volver', () {
      String tired(double frac) {
        final s = _state(suffering: false);
        s['me'] = _climber('me', 'Iván', frac, me: true, extra: {'fatigued': true, 'idleDays': 4});
        return line(s);
      }

      expect(tired(0), 'Tu aventura empieza hoy: con un entreno ya estás subiendo.');
      expect(tired(0.25), contains('campamento'));
      expect(tired(0.31), anyOf(contains('vuelves a subir'), contains('Cada paso te sube'), contains('lo hiciste tú')));
    });

    test('siempre en positivo: nunca dice qué se pierde', () {
      final bad = RegExp(r'sin (abrigo|equipo|entrenar)|baja|mitad|perd|pierd|falta|cansa|lent|quedaste|si no\b', caseSensitive: false);
      for (final fatigued in [true, false]) {
        for (final suffering in [true, false]) {
          for (final frac in [0.0, 0.25, 0.31, 0.9]) {
            for (var day = 0; day < 7; day++) {
              final s = _state(suffering: suffering);
              s['me'] = _climber('me', 'Iván', frac, me: true, extra: {'fatigued': fatigued, 'suffering': suffering, 'idleDays': 4});
              (s['week'] as Map)['daysLeft'] = day;
              expect(line(s), isNot(matches(bad)));
            }
          }
        }
      }
    });

    test('a solas dice cuánto falta, sin inventar puestos', () {
      final alone = _state(suffering: false);
      alone['climbers'] = [alone['me']];
      expect(line(alone), 'Ya subiste el 31 %. La cima está a 2.565 m.');
    });

    test('lo de hoy dice cuánto me sube, con el tope del día', () {
      final s = SummitState.fromJson(_state(suffering: false)); // ya llevo medio día
      expect(climbPromise(s, {'kind': 'run', 'km': 2}), 'Hacerlo te sube unos 300 m.');
      expect(climbPromise(s, {'kind': 'run', 'km': 30}), 'Hacerlo te sube unos 350 m.');
      expect(climbPromise(s, {'kind': 'gym'}), 'Hacerlo te sube unos 350 m.');
      expect(climbPromise(s, {'kind': 'rest'}), isNull);
      expect(climbPromise(null, {'kind': 'run', 'km': 5}), isNull);
      expect(climbPromise(SummitState.fromJson(_state(gate: {'index': 1})), {'kind': 'run', 'km': 5}), isNull);
    });
  });

  test('el estado se lee del servidor', () {
    final s = SummitState.fromJson(_state());
    expect(s.mountain.name, 'Huascarán');
    expect(s.mountain.zones.map((z) => z.kind), ['base', 'frio', 'nieve', 'pared']);
    expect(s.mountain.zones[1].gear!.id, 'gear_abrigo');
    expect(s.me!.isMe, isTrue);
    expect(s.me!.missingGear, 'gear_abrigo');
    expect(s.todayFilled, 0.5);
    expect(s.climbers.length, 4);
    expect(s.climbers[2].fatigued, isTrue);
    expect(s.mountain.stops.map((p) => p.passed), [true, false, false]);
    expect(s.gate, isNull);
    expect((s.groupUp, s.groupDown), (1, 0));
    expect(s.next!.gear.map((g) => g.owned), [false, true]);
    expect(s.cheers, ['Ana']);
    expect(summitMeters(6768), '6.768');
    // Una respuesta vacía no rompe la pantalla.
    expect(SummitState.fromJson(const {}).climbers, isEmpty);
  });

  group('pantalla', () {
    Widget screen(SummitApi api) => SummitScreen(api: api, buy: (_, _) async => false);

    testWidgets('solo la montaña, una línea y un botón; puestos y mochila se piden', (tester) async {
      await _open(tester, screen(_FakeApi(_state())), size: const Size(390, 760));
      expect(find.text('Expedición Huascarán'), findsOneWidget);
      expect(find.text('Quedan 4 días'), findsOneWidget);
      expect(find.text('Con abrigo subes el doble en este tramo. Mira tu mochila.'), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byKey(const ValueKey('summitTrain')), findsOneWidget);
      // La montaña se lleva más de media pantalla.
      expect(tester.getSize(find.byKey(const ValueKey('summit3d'))).height, greaterThan(380));
      expect(find.text('Ana'), findsNothing);

      await _tapKey(tester, 'summitStandings');
      for (final id in ['ana', 'me', 'beto']) {
        expect(find.byKey(ValueKey('summitRow_$id')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('summitRow_zoe')), findsNothing);
      expect(find.textContaining('2.000 pasos extra'), findsOneWidget);
      expect(find.byKey(const ValueKey('summitCheers')), findsOneWidget);
      // Gente de mi nivel: cambia la tabla y también la montaña.
      await _tapKey(tester, 'rivalsLevel');
      expect(find.byKey(const ValueKey('summitRow_zoe')), findsOneWidget);
      expect(find.byKey(const ValueKey('summitRow_ana')), findsNothing);
      expect(find.textContaining('el primer puesto gana puntos de nivel'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin amigos, los puestos invitan a traer a alguien', (tester) async {
      final alone = _state();
      alone['climbers'] = [alone['me']];
      await _open(tester, screen(_FakeApi(alone)), size: const Size(390, 760));
      await _tapKey(tester, 'summitStandings');
      expect(find.byKey(const ValueKey('summitInvite')), findsOneWidget);
      expect(find.byKey(const ValueKey('rivalsLevel')), findsNothing);
    });

    testWidgets('abre cerca de mí; un botón muestra toda y me devuelve', (tester) async {
      await _open(tester, screen(_FakeApi(_state())), size: const Size(390, 760));
      final me = find.byKey(const ValueKey('climber_me'));
      expect(tester.getSize(me).height, greaterThan(90)); // de cerca
      expect(find.byKey(const ValueKey('summit3dHint')), findsOneWidget);
      expect(find.text('Ver toda'), findsOneWidget);

      await tester.drag(find.byKey(const ValueKey('summit3d')), const Offset(0, 330));
      await tester.pumpAndSettle();
      expect(me, findsNothing);
      expect(find.byKey(const ValueKey('summit3dHint')), findsNothing);
      expect(find.text('Volver a mí'), findsOneWidget);
      await _tapKey(tester, 'summit3dView');
      expect(me, findsOneWidget);

      await _tapKey(tester, 'summit3dView');
      expect(find.text('Volver a mí'), findsOneWidget);
      expect(tester.getSize(me).height, lessThan(70));
      for (final id in ['ana', 'beto']) {
        expect(find.byKey(ValueKey('climber_$id')), findsOneWidget);
      }
    });

    testWidgets('abre de cerca desde el primer instante, sin pasar por la montaña entera', (tester) async {
      tester.view.physicalSize = const Size(390, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: screen(_FakeApi(_state()))));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byKey(const ValueKey('summit3dView')).evaluate().isEmpty) continue;
        expect(find.text('Ver toda'), findsOneWidget);
        expect(tester.getSize(find.byKey(const ValueKey('climber_me'))).height, greaterThan(90));
      }
      expect(find.text('Ver toda'), findsOneWidget);
    });

    testWidgets('tocar mientras vuelve a mí no la deja a medio camino', (tester) async {
      await _open(tester, screen(_FakeApi(_state())), size: const Size(390, 760));
      await _tapKey(tester, 'summit3dView');
      await tester.tap(find.byKey(const ValueKey('summit3dView')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Ver toda'), findsOneWidget);
      await tester.tapAt(const Offset(40, 120));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const ValueKey('climber_me'))).height, greaterThan(90));
      expect(find.text('Ver toda'), findsOneWidget);
    });

    testWidgets('si la estoy viendo toda, los datos nuevos no me mueven', (tester) async {
      Widget at(double frac) {
        final json = _state(suffering: false);
        json['climbers'] = [json['me'] = _climber('me', 'Iván', frac, me: true)];
        final s = SummitState.fromJson(json);
        return MaterialApp(home: Scaffold(body: SizedBox(width: 390, height: 520, child: SummitMountain3D(mountain: s.mountain, climbers: s.climbers, onTap: (_) {}))));
      }

      await tester.pumpWidget(at(0.3));
      await _tapKey(tester, 'summit3dView');
      await tester.pumpWidget(at(0.35));
      await tester.pumpAndSettle();
      expect(find.text('Volver a mí'), findsOneWidget);
      expect(tester.getSize(find.byKey(const ValueKey('climber_me'))).height, lessThan(70));
    });

    testWidgets('si subo mientras me miran, la cámara sube conmigo', (tester) async {
      Widget at(double frac) {
        final json = _state(suffering: false);
        json['climbers'] = [json['me'] = _climber('me', 'Iván', frac, me: true)];
        final s = SummitState.fromJson(json);
        return SizedBox(width: 390, height: 520, child: SummitMountain3D(mountain: s.mountain, climbers: s.climbers, onTap: (_) {}));
      }

      await _open(tester, Scaffold(body: at(0.5)), size: const Size(390, 760));
      expect(find.text('Ver toda'), findsOneWidget);
      // Pasar una parada puede subirme un buen trecho de golpe.
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: at(0.85))));
      await tester.pumpAndSettle();
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: at(0.99))));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('climber_me')), findsOneWidget);
      expect(find.text('Ver toda'), findsOneWidget);
    });

    testWidgets('tocar a alguien en la montaña abre su ficha y se le puede dar ánimo', (tester) async {
      final api = _FakeApi(_state());
      await _open(tester, screen(api), size: const Size(390, 760));
      await _tapKey(tester, 'summit3dView');
      await _tapKey(tester, 'climber_ana');
      expect(find.byKey(const ValueKey('climberSheetName')), findsOneWidget);
      expect(find.text('Retar'), findsOneWidget);
      await _tapKey(tester, 'climberCheer');
      expect(api.cheered, ['ana']);
      expect(find.text('Le mandaste ánimo a Ana'), findsOneWidget);
    });

    testWidgets('mi ficha no ofrece animarme ni retarme', (tester) async {
      await _open(tester, screen(_FakeApi(_state())), size: const Size(390, 760));
      await _tapKey(tester, 'climber_me');
      expect(find.text('Iván (tú)'), findsOneWidget);
      expect(find.byKey(const ValueKey('climberCheer')), findsNothing);
      expect(find.byKey(const ValueKey('climberChallenge')), findsNothing);
    });

    testWidgets('en computadora los puestos van al lado, sin abrir nada', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(1280, 800), disableAnimations: true),
        child: MaterialApp(home: screen(_FakeApi(_state()))),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('climber_me')), findsOneWidget);
      expect(find.byKey(const ValueKey('summitRow_ana')), findsOneWidget);
      expect(find.byKey(const ValueKey('summitStandings')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('la pieza que falta se compra desde la mochila y la línea cambia', (tester) async {
      final api = _FakeApi(_state());
      final bought = <String>[];
      await _open(
        tester,
        SummitScreen(
          api: api,
          buy: (_, g) async {
            bought.add(g.id);
            api.state = _state(suffering: false);
            return true;
          },
        ),
        size: const Size(390, 760),
      );
      await _tapKey(tester, 'summitBag');
      expect(find.text('Te ayuda ahora mismo'), findsOneWidget);
      expect(find.text('PARA LA PRÓXIMA: GRAN DUNA'), findsOneWidget);
      await _tapKey(tester, 'summitGear_gear_abrigo');
      expect(bought, ['gear_abrigo']);
      expect(find.text('Te ayuda ahora mismo'), findsNothing);
      expect(find.textContaining('Vas 2.º de 3'), findsOneWidget);
    });

    testWidgets('en la cima: planto mi bandera, me dice el puesto y lo comparto', (tester) async {
      final api = _FakeApi(_state(canClaim: true));
      await _open(tester, screen(api), size: const Size(390, 760));
      expect(find.byKey(const ValueKey('summitTrain')), findsNothing);
      api.state = _state(canClaim: true, claimed: true);
      await _tapKey(tester, 'summitClaim');
      expect(api.claims, 1);
      expect(find.byKey(const ValueKey('summitWon')), findsOneWidget);
      expect(find.text('Llegaste en el puesto 2 de 4. Ganaste 4.000 pasos, 1.000 de ellos por tu puesto.'), findsOneWidget);
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      await _tapKey(tester, 'summitShare');
      expect(find.byType(SummitPoster), findsOneWidget);
      expect(find.text('HICE CUMBRE'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el premio de la semana pasada se cobra antes que nada', (tester) async {
      final api = _FakeApi({
        ..._state(),
        'lastWeek': {'key': '2026-W53', 'mountain': {'key': 'alpamayo', 'name': 'Alpamayo'}, 'reward': 3000},
      });
      await _open(tester, screen(api), size: const Size(390, 760));
      expect(find.text('Cobrar 3.000 pasos'), findsOneWidget);
      api.state = _state();
      await _tapKey(tester, 'summitClaimLast');
      expect((api.lastClaims, api.claims), (1, 0));
      expect(find.byKey(const ValueKey('summitClaimLast')), findsNothing);
      expect(find.byKey(const ValueKey('summitTrain')), findsOneWidget);
    });

    testWidgets('cómo quedó la semana pasada se cuenta una sola vez', (tester) async {
      final api = _FakeApi({..._state(), 'result': {'week': '2026-W53', 'finalRank': 2, 'pointsDelta': 40}});
      await _open(tester, screen(api), size: const Size(390, 760));
      expect(find.text('Quedaste en el puesto 2'), findsOneWidget);
      expect(find.textContaining('Ganaste 40 puntos de nivel.'), findsOneWidget);
      expect(api.seen, isEmpty);
      await _tapKey(tester, 'summitResultOk');
      expect(api.seen, ['2026-W53']);
      expect(find.byKey(const ValueKey('summitResult')), findsNothing);
    });

    testWidgets('con una parada, el botón lleva a pasarla', (tester) async {
      final gate = {'index': 1, 'title': 'La grieta', 'text': 'El hielo se abrió.', 'waitingM': 320, 'game': 'jump', 'goal': 8};
      await _open(tester, screen(_FakeApi(_state(gate: gate))), size: const Size(390, 760));
      await _tapKey(tester, 'summitStop');
      expect(find.byKey(const ValueKey('stop-title')), findsOneWidget);
      expect(find.text('Saltar 8 veces'), findsOneWidget);
    });

    testWidgets('las reglas se explican con los números del servidor', (tester) async {
      await _open(tester, screen(_FakeApi(_state())), size: const Size(390, 1200));
      await _tapKey(tester, 'summitRules');
      expect(find.textContaining('como mucho el 20 %'), findsOneWidget);
      expect(find.textContaining('parar 2 días seguidos'), findsOneWidget);
      expect(find.textContaining('da 3.000 pasos'), findsOneWidget);
    });

    testWidgets('cabe en 320 px con letra al doble, también las hojas', (tester) async {
      for (final (size, claim) in const [(Size(320, 568), false), (Size(320, 568), true), (Size(640, 360), false)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MediaQuery(
          key: ValueKey('$size$claim'),
          data: MediaQueryData(size: size, textScaler: const TextScaler.linear(2)),
          child: MaterialApp(home: screen(_FakeApi(_state(canClaim: claim)))),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size');
        for (final k in ['summitStandings', 'summitBag', 'summitRules']) {
          await tester.ensureVisible(find.byKey(ValueKey(k)));
          await tester.pumpAndSettle();
          await _tapKey(tester, k);
          expect(tester.takeException(), isNull, reason: '$size $k');
          await tester.tapAt(const Offset(10, 4));
          await tester.pumpAndSettle();
        }
      }
    });
  });
}
