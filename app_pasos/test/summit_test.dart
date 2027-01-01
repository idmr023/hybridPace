import 'package:app_pasos/models/climber_look.dart';
import 'package:app_pasos/models/summit.dart';
import 'package:app_pasos/screens/summit/summit_screen.dart';
import 'package:app_pasos/screens/summit/summit_share_screen.dart';
import 'package:app_pasos/services/summit_api.dart';
import 'package:app_pasos/services/summit_live.dart';
import 'package:app_pasos/utils/summit_3d.dart';
import 'package:app_pasos/utils/summit_layout.dart';
import 'package:app_pasos/utils/summit_place.dart';
import 'package:app_pasos/widgets/summit_home_card.dart';
import 'package:app_pasos/widgets/climber_avatar.dart';
import 'package:app_pasos/widgets/summit_mountain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

Map<String, dynamic> _state({bool canClaim = false, bool suffering = true}) {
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
    },
    'next': {'key': 'cerro_blanco', 'name': 'Gran Duna', 'place': 'Nazca', 'kind': 'duna', 'gear': [_gear('gear_gorro', 'Gorro y cantimplora'), _gear('gear_cuerda', 'Cuerda', owned: true)]},
    'me': {
      ...me,
      'warnings': suffering && !canClaim
          ? [
              {'kind': 'gear', 'gear': 'gear_abrigo', 'text': 'Sin abrigo tu avatar tirita y sube a la mitad en el tramo de frío.'},
            ]
          : [],
      'todayFilled': 0.5,
      'restLeft': 2,
      'reward': 3000,
      'canClaim': canClaim,
      'claimed': false,
    },
    'climbers': [
      _climber('ana', 'Ana', 0.62, friend: true),
      me,
      _climber('beto', 'Beto', 0, extra: {'position': 3, 'fatigued': true, 'idleDays': 4}),
    ],
    'gear': [_gear('gear_abrigo', 'Abrigo', neededNow: suffering && !canClaim), _gear('gear_crampones', 'Crampones', owned: true), _gear('gear_cuerda', 'Cuerda')],
    'rival': canClaim ? null : {'id': 'ana', 'name': 'Ana', 'gapM': 1152},
    'cheers': [
      {'name': 'Ana', 'at': '2027-01-06T20:00:00Z'},
    ],
    'rules': {'dayCap': 0.2, 'noGearFactor': 0.5, 'restDays': 2, 'slide': 0.04, 'duelBonus': 0.03, 'maxDuelBonus': 5, 'reward': 3000},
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
  Future<int> claim({bool lastWeek = false}) async {
    lastWeek ? lastClaims++ : claims++;
    return 3000;
  }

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

/// Sube la hoja de detalles.
Future<void> _details(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('summitDetails')));
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  group('aspecto del avatar', () {
    test('lee solo índices válidos y vuelve al de serie con lo demás', () {
      expect(ClimberLook.fromJson(null), const ClimberLook());
      expect(ClimberLook.fromJson({'skin': 5, 'face': 4, 'hair': 0, 'hairColor': 5, 'color': 5}),
          const ClimberLook(skin: 5, face: 4, hair: 0, hairColor: 5, color: 5));
      expect(ClimberLook.fromJson({'skin': 99, 'face': -1, 'color': 'rojo'}), const ClimberLook());
      expect(ClimberLook.fromJson(const ClimberLook(color: 3).toJson()), const ClimberLook(color: 3));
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

  group('geometría de la montaña', () {
    const layout = SummitLayout(size: Size(360, 440));

    test('la base queda abajo, la cumbre arriba y el sendero dentro del dibujo', () {
      expect(layout.yOf(0), layout.baseY);
      expect(layout.yOf(1), layout.peakY);
      expect(layout.yOf(0.5), closeTo((layout.baseY + layout.peakY) / 2, 0.001));
      for (var i = 0; i <= 20; i++) {
        final p = layout.trail(i / 20);
        expect((p.dx - layout.centerX).abs(), lessThanOrEqualTo(layout.halfWidthAt(i / 20)));
      }
      expect(layout.trail(1).dx, closeTo(layout.centerX, 0.001));
    });

    test('veinte escaladores a la misma altura no se tapan', () {
      final spots = layout.place(List.filled(20, 0.0));
      for (var i = 0; i < spots.length; i++) {
        expect(spots[i].dx, inInclusiveRange(layout.avatar.width / 2, 360 - layout.avatar.width / 2));
        expect(spots[i].dy, layout.baseY);
      }
      // En 360 px caben 15 sin tocarse; los demás se aprietan, pero nadie queda
      // exactamente encima de otro.
      expect(spots.map((p) => p.dx.round()).toSet().length, 20);
    });

    test('cada uno queda a su altura y en el orden recibido', () {
      final spots = layout.place([0.2, 1, 0.6]);
      expect(spots[1].dy, lessThan(spots[2].dy));
      expect(spots[2].dy, lessThan(spots[0].dy));
      expect(spots[1].dy, layout.peakY);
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
        expect(p.zones.keys, containsAll(summitZoneColors.keys));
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

  testWidgets('la tarjeta de Inicio dice cuánto llevo subido', (tester) async {
    addTearDown(SummitLive.instance.clear);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: SummitHomeCard()))));
    expect(find.text('La Expedición'), findsOneWidget);
    SummitLive.instance.update(SummitState.fromJson(_state()));
    await tester.pump();
    expect(find.text('Expedición Huascarán'), findsOneWidget);
    expect(find.textContaining('Vas al 31 %.'), findsOneWidget);
    SummitLive.instance.update(SummitState.fromJson(_state(canClaim: true)));
    await tester.pump();
    expect(find.textContaining('Cobra tu premio'), findsOneWidget);
  });

  test('el estado se lee del servidor', () {
    final s = SummitState.fromJson(_state());
    expect(s.mountain.name, 'Huascarán');
    expect(s.mountain.zones.map((z) => z.kind), ['base', 'frio', 'nieve', 'pared']);
    expect(s.mountain.zones[1].gear!.id, 'gear_abrigo');
    expect(s.me!.isMe, isTrue);
    expect(s.me!.missingGear, 'gear_abrigo');
    expect(s.warnings.single.kind, 'gear');
    expect(s.todayFilled, 0.5);
    expect(s.climbers.length, 3);
    expect(s.climbers.last.fatigued, isTrue);
    expect(s.rival!.gapM, 1152);
    expect(s.next!.gear.map((g) => g.owned), [false, true]);
    expect(s.cheers, ['Ana']);
    expect(summitMeters(6768), '6.768');
    // Una respuesta vacía no rompe la pantalla.
    expect(SummitState.fromJson(const {}).climbers, isEmpty);
  });

  group('pantalla', () {
    testWidgets('muestra la montaña, a todos subiendo, mi estado, el aviso y el equipo', (tester) async {
      await _open(tester, SummitScreen(api: _FakeApi(_state()), buy: (_, _) async => false));
      expect(find.byKey(const ValueKey('summitName')), findsOneWidget);
      expect(find.text('Expedición Huascarán'), findsOneWidget);
      expect(find.textContaining('QUEDAN 4 DÍAS'), findsOneWidget);
      expect(find.text('Vas al 31 %. Te faltan 2.565 m para la cima.'), findsOneWidget);
      expect(find.text('TÚ'), findsOneWidget);
      await _tapKey(tester, 'summit3dAll');
      for (final id in ['me', 'ana', 'beto']) {
        expect(find.byKey(ValueKey('climber_$id')), findsOneWidget);
      }
      await _details(tester);
      expect(find.textContaining('Hoy llevas el 50 %'), findsOneWidget);
      expect(find.byKey(const ValueKey('summitWarning_gear')), findsOneWidget);
      expect(find.textContaining('sube a la mitad'), findsWidgets);
      expect(find.byKey(const ValueKey('summitGear_gear_abrigo')), findsOneWidget);
      expect(find.text('Ana, a 1.152 m'), findsOneWidget);
      expect(find.text('Gran Duna · duna en Nazca'), findsOneWidget);
      expect(find.text('Lleva: Gorro y cantimplora, Cuerda ✓'), findsOneWidget);
      expect(find.byKey(const ValueKey('summitCheers')), findsOneWidget);
      expect(find.byKey(const ValueKey('summitClaim')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tocar a alguien en la montaña abre su ficha y se le puede animar', (tester) async {
      final api = _FakeApi(_state());
      await _open(tester, SummitScreen(api: api, buy: (_, _) async => false));
      await _tapKey(tester, 'summit3dAll');
      await _tapKey(tester, 'climber_ana');
      expect(find.byKey(const ValueKey('climberSheetName')), findsOneWidget);
      expect(find.byKey(const ValueKey('climberChallenge')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('climberCheer')));
      await tester.pumpAndSettle();
      expect(api.cheered, ['ana']);
      expect(find.text('Le mandaste ánimo a Ana'), findsOneWidget);
    });

    testWidgets('abre cerca de mí; se recorre con el dedo y «Yo» me devuelve', (tester) async {
      await _open(tester, SummitScreen(api: _FakeApi(_state()), buy: (_, _) async => false), size: const Size(390, 760));
      bool on(String key) => tester.widget<Semantics>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Semantics)).first).properties.selected!;
      final me = find.byKey(const ValueKey('climber_me'));
      expect(on('summit3dBack'), isTrue);
      expect(tester.getSize(me).height, greaterThan(90)); // de cerca
      expect(find.byKey(const ValueKey('summit3dHint')), findsOneWidget);

      // Subir la mirada: dejo de verme y desaparece la ayuda.
      await tester.drag(find.byKey(const ValueKey('summit3d')), const Offset(0, 330));
      await tester.pumpAndSettle();
      expect(me, findsNothing);
      expect(on('summit3dBack'), isFalse);
      expect(find.byKey(const ValueKey('summit3dHint')), findsNothing);
      await _tapKey(tester, 'summit3dBack');
      expect(me, findsOneWidget);

      // Girar.
      await tester.drag(find.byKey(const ValueKey('summit3d')), const Offset(330, 0));
      await tester.pumpAndSettle();
      expect(on('summit3dBack'), isFalse);

      // Toda: me veo chico, con todos.
      await _tapKey(tester, 'summit3dAll');
      expect(on('summit3dAll'), isTrue);
      expect(tester.getSize(me).height, lessThan(70));
      await _tapKey(tester, 'summit3dTop');
      expect(on('summit3dTop'), isTrue);
    });

    testWidgets('si alguien va más arriba y no se ve, el botón lleva hasta él', (tester) async {
      await _open(tester, SummitScreen(api: _FakeApi(_state()), buy: (_, _) async => false), size: const Size(390, 760));
      expect(find.byKey(const ValueKey('climber_ana')), findsNothing);
      expect(find.text('Ana, más arriba'), findsOneWidget);
      await _tapKey(tester, 'summit3dNext');
      expect(find.byKey(const ValueKey('climber_ana')), findsOneWidget);
      expect(find.byKey(const ValueKey('summit3dNext')), findsNothing);
    });

    testWidgets('sin animaciones abre de frente a mí, y en pantalla ancha todo a la vista', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(1280, 800), disableAnimations: true),
        child: MaterialApp(home: SummitScreen(api: _FakeApi(_state()), buy: (_, _) async => false)),
      ));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('climber_me')), findsOneWidget);
      expect(find.byKey(const ValueKey('summitStatus')), findsOneWidget); // sin hoja
      expect(find.byKey(const ValueKey('summitDetails')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('mi ficha no ofrece animarme ni retarme', (tester) async {
      await _open(tester, SummitScreen(api: _FakeApi(_state()), buy: (_, _) async => false));
      await tester.tap(find.byKey(const ValueKey('climber_me')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('climberSheetName')), findsOneWidget);
      expect(find.text('Iván (tú)'), findsWidgets);
      expect(find.byKey(const ValueKey('climberCheer')), findsNothing);
    });

    testWidgets('comprar la pieza que falta desde el aviso recarga la montaña', (tester) async {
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
      );
      await _details(tester);
      await tester.tap(find.byKey(const ValueKey('summitWarningBuy')));
      await tester.pumpAndSettle();
      expect(bought, ['gear_abrigo']);
      expect(find.byKey(const ValueKey('summitWarning_gear')), findsNothing);
    });

    testWidgets('en la cumbre se cobra el premio', (tester) async {
      final api = _FakeApi(_state(canClaim: true));
      await _open(tester, SummitScreen(api: api, buy: (_, _) async => false));
      expect(find.byKey(const ValueKey('summitRival')), findsNothing);
      await _details(tester);
      await tester.tap(find.byKey(const ValueKey('summitClaim')));
      await tester.pumpAndSettle();
      expect(api.claims, 1);
      expect(find.textContaining('+3.000 pasos'), findsOneWidget);
    });

    testWidgets('el premio de la semana pasada se puede cobrar', (tester) async {
      final api = _FakeApi({
        ..._state(),
        'lastWeek': {'key': '2026-W53', 'mountain': {'key': 'alpamayo', 'name': 'Alpamayo'}, 'reward': 3000},
      });
      await _open(tester, SummitScreen(api: api, buy: (_, _) async => false));
      expect(find.textContaining('hiciste cumbre en Alpamayo'), findsOneWidget);
      api.state = _state();
      await _details(tester);
      await tester.tap(find.byKey(const ValueKey('summitClaimLast')));
      await tester.pumpAndSettle();
      expect((api.lastClaims, api.claims), (1, 0));
      expect(find.byKey(const ValueKey('summitLastWeek')), findsNothing);
    });

    testWidgets('la cumbre se comparte como afiche', (tester) async {
      await _open(tester, SummitScreen(api: _FakeApi(_state(canClaim: true)), buy: (_, _) async => false));
      await _details(tester);
      await tester.tap(find.byKey(const ValueKey('summitShare')));
      await tester.pumpAndSettle();
      expect(find.byType(SummitPoster), findsOneWidget);
      expect(find.text('HICE CUMBRE'), findsOneWidget);
      expect(find.byKey(const ValueKey('summitShareNow')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('las reglas explican equipo, descanso y duelos con los números del servidor', (tester) async {
      await _open(tester, SummitScreen(api: _FakeApi(_state()), buy: (_, _) async => false));
      await tester.tap(find.byKey(const ValueKey('summitRules')));
      await tester.pumpAndSettle();
      expect(find.textContaining('sin ella subes al 50 %'), findsOneWidget);
      expect(find.textContaining('Puedes descansar 2 días'), findsOneWidget);
      expect(find.textContaining('cobra 3.000 pasos'), findsOneWidget);
    });

    testWidgets('cabe en 320 px con letra grande', (tester) async {
      for (final (size, claim) in const [(Size(320, 3600), false), (Size(320, 568), false), (Size(320, 568), true), (Size(640, 360), false)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MediaQuery(
          key: ValueKey('$size$claim'),
          data: MediaQueryData(size: size, textScaler: const TextScaler.linear(1.6)),
          child: MaterialApp(home: SummitScreen(api: _FakeApi(_state(canClaim: claim)), buy: (_, _) async => false)),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size');
        await _details(tester);
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });
  });
}
