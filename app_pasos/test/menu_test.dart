import 'package:app_pasos/config/theme.dart';
import 'package:app_pasos/models/user.dart';
import 'package:app_pasos/providers/auth_provider.dart';
import 'package:app_pasos/providers/league_provider.dart';
import 'package:app_pasos/providers/xp_provider.dart';
import 'package:app_pasos/screens/body/body_screen.dart';
import 'package:app_pasos/screens/menu_screen.dart';
import 'package:app_pasos/services/app_places.dart';
import 'package:app_pasos/services/run_features_api.dart';
import 'package:app_pasos/widgets/main_nav_bar.dart';
import 'package:app_pasos/widgets/motion.dart';
import 'package:app_pasos/widgets/quick_add_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

User _user(List<String>? features) => User.fromJson({'_id': 'u1', 'username': 'ana', 'displayName': 'Ana', if (features != null) 'features': features});

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  final User? user;
  _Auth(this.user);
  @override
  String? get token => null;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Servidor de mentira para el agua.
class _Api implements RunFeaturesApi {
  int ml;
  bool down = false;
  final sent = <int>[];
  _Api([this.ml = 0]);

  @override
  Future<Map<String, dynamic>> post(String path, [Object? body]) async {
    if (down) throw Exception('sin internet');
    final add = (body as Map)['ml'] as int;
    sent.add(add);
    return {'waterMl': ml += add};
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Widget _app(Widget child, {double scale = 1, User? user, bool still = false}) => MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _Auth(user ?? _user(null))),
        ChangeNotifierProvider(create: (_) => LeagueProvider()),
        ChangeNotifierProvider(create: (_) => XpProvider()),
      ],
      child: MaterialApp(
        theme: AppTheme.themeData,
        builder: (context, w) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: still), child: w!),
        home: child,
      ),
    );

void _size(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MenuScreen.open.value = null;
  });

  Finder key(String k) => find.byKey(ValueKey(k));
  Future<void> tap(WidgetTester t, String k) async {
    await t.tap(key(k));
    await t.pumpAndSettle();
  }

  group('Menú', () {
    testWidgets('cuatro grupos; al abrir uno se achican y sale lo suyo', (t) async {
      _size(t, const Size(390, 800));
      await t.pumpWidget(_app(const MenuScreen()));
      await t.pumpAndSettle();
      for (final g in ['train', 'body', 'people', 'play']) {
        expect(key('group-tile-$g'), findsOneWidget);
      }
      final big = t.getSize(key('group-tile-body'));
      expect(find.byKey(const ValueKey('place-body')), findsNothing);

      await tap(t, 'group-tile-body');
      expect(t.getSize(key('group-tile-body')).height, lessThan(big.height * 0.7));
      expect(t.getTopLeft(key('group-tile-play')).dy, t.getTopLeft(key('group-tile-train')).dy); // en fila
      expect(key('place-body'), findsOneWidget);
      expect(key('place-nutrition'), findsOneWidget);
      expect(key('place-plan'), findsNothing);
      // Se ve sin bajar.
      expect(t.getBottomLeft(key('place-dashboard')).dy, lessThan(800));

      await tap(t, 'group-tile-play');
      expect(key('place-themes'), findsOneWidget);
      expect(key('place-body'), findsNothing);
      await tap(t, 'group-tile-play'); // otra vez: vuelve a los cuatro
      expect(t.getSize(key('group-tile-body')), big);
      expect(key('place-themes'), findsNothing);
    });

    testWidgets('tres toques: Menú, grupo y pantalla', (t) async {
      _size(t, const Size(390, 800));
      await t.pumpWidget(_app(const MenuScreen()));
      await t.pumpAndSettle();
      await tap(t, 'group-tile-body');
      await t.tap(key('place-body'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.byType(BodyScreen), findsOneWidget);
      expect(await PlaceUses.load(), ['body']); // cuenta para «Lo que más usas»
    });

    testWidgets('mi cuenta se abre desde mi nombre', (t) async {
      _size(t, const Size(390, 1000));
      await t.pumpWidget(_app(const MenuScreen()));
      await t.pumpAndSettle();
      await tap(t, 'menu-account');
      expect(key('place-profile'), findsOneWidget);
      expect(key('place-features'), findsOneWidget);
      expect(key('menu-logout'), findsOneWidget);
      expect(find.text('Eliminar cuenta'), findsOneWidget);
      expect(find.text('Verificar clubes'), findsNothing); // solo administradores
    });

    testWidgets('buscar: resultados, y el coach si no hay nada', (t) async {
      _size(t, const Size(390, 800));
      await t.pumpWidget(_app(const MenuScreen()));
      await t.pumpAndSettle();
      await t.enterText(key('search-box'), 'zzzz');
      await t.pumpAndSettle();
      expect(key('result-coach'), findsOneWidget);
      await t.enterText(key('search-box'), 'kilos');
      await t.pumpAndSettle();
      expect(key('result-body'), findsOneWidget);
      expect(key('group-tile-body'), findsNothing);
      await t.tap(find.byTooltip('Borrar'));
      await t.pumpAndSettle();
      expect(key('group-tile-body'), findsOneWidget);
    });

    testWidgets('cabe en 320 px y con la letra al 200 %; lo abierto queda a la vista', (t) async {
      for (final (size, scale) in const [(Size(320, 568), 1.0), (Size(320, 568), 2.0), (Size(360, 640), 1.3), (Size(800, 1000), 1.0)]) {
        _size(t, size);
        for (final g in [null, ...PlaceGroup.values]) {
          MenuScreen.open.value = g;
          await t.pumpWidget(_app(const MenuScreen(), scale: scale));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '$size $scale $g');
        }
      }
      _size(t, const Size(360, 640));
      MenuScreen.open.value = PlaceGroup.body;
      await t.pumpWidget(_app(const MenuScreen(), scale: 2));
      await t.pumpAndSettle();
      expect(key('group-tile-body'), findsOneWidget);
      expect(key('group-tile-people'), findsNothing); // con letra gigante queda solo el abierto
      expect(t.getTopLeft(find.byKey(const ValueKey('group-body'))).dy, lessThan(640));
    });

    test('cada lugar está en un grupo con nombre, color y explicación', () {
      for (final g in PlaceGroup.values) {
        expect(AppPlaces.all.where((p) => p.group == g), isNotEmpty);
        expect(g.hint, isNotEmpty);
      }
    });
  });

  group('barra de abajo', () {
    testWidgets('mide lo justo, con botones grandes y la marca en el elegido', (t) async {
      _size(t, const Size(360, 640));
      final taps = <String>[];
      NavItem item(String s, {bool action = false}) => NavItem(key: ValueKey(s), icon: Icons.home_outlined, selectedIcon: Icons.home, label: s, action: action, onTap: () => taps.add(s));
      Widget bar(int i) => _app(
            Scaffold(
              body: const Text('contenido'),
              bottomNavigationBar: MainNavBar(selected: i, items: [item('Hoy'), item('Entrenar'), item('Anotar', action: true), item('Menú')]),
            ),
            scale: 2,
          );
      await t.pumpWidget(bar(0));
      await t.pumpAndSettle();
      expect(t.getSize(find.byType(MainNavBar)).height, lessThan(80));
      expect(t.getTopLeft(find.byType(MainNavBar)).dy, greaterThan(550)); // no tapa la pantalla
      for (final s in ['Hoy', 'Entrenar', 'Anotar', 'Menú']) {
        expect(t.getSize(find.byKey(ValueKey(s))).height, greaterThanOrEqualTo(48));
        await t.tap(find.byKey(ValueKey(s)));
      }
      expect(taps, ['Hoy', 'Entrenar', 'Anotar', 'Menú']);
      await t.pumpWidget(bar(3));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });

    testWidgets('selector de Entrenar', (t) async {
      _size(t, const Size(320, 640));
      var on = 0;
      await t.pumpWidget(_app(
        StatefulBuilder(
          builder: (context, set) => Scaffold(
            body: Column(children: [
              SlideSwitch(
                options: const [(ValueKey('a'), Icons.directions_run, 'Deportes'), (ValueKey('b'), Icons.fitness_center, 'Gimnasio'), (ValueKey('c'), Icons.sensors, 'En vivo')],
                selected: on,
                onSelected: (i) => set(() => on = i),
              ),
            ]),
          ),
        ),
        scale: 2,
      ));
      await tap(t, 'c');
      expect(on, 2);
      expect(t.takeException(), isNull);
    });
  });

  group('Anotar', () {
    List<String> ids(List<String>? f) => [for (final o in quickAddOptions(_user(f))) o.$1];

    test('solo lo que usa la cuenta', () {
      expect(ids(null), ['log', 'gym', 'nutrition', 'water', 'body', 'coach', 'upload']);
      expect(ids(['gym']), ['gym', 'coach']);
      expect(quickAddOptions(_user(['ride'])).first.$2, 'Mi deporte');
      expect(quickAddOptions(_user(['run'])).first.$2, 'Una carrera');
      // Lo que abre una pantalla existe en la lista de lugares.
      for (final id in ids(null)) {
        if (id != 'water') expect(AppPlaces.byId(id).id, id);
      }
    });

    testWidgets('devuelve lo elegido y cabe con letra grande', (t) async {
      for (final (size, scale) in const [(Size(320, 568), 2.0), (Size(390, 800), 1.0)]) {
        _size(t, size);
        String? picked;
        await t.pumpWidget(_app(
          Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () async => picked = await showQuickAdd(context, null), child: const Text('abrir')))),
          scale: scale,
        ));
        await t.tap(find.text('abrir'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.ensureVisible(key('add-body'));
        await t.pumpAndSettle();
        await tap(t, 'add-body');
        expect(picked, 'body');
      }
    });

    testWidgets('un vaso de agua: se anota, dice cuánto va y se deshace', (t) async {
      final api = _Api(1000);
      late ScaffoldMessengerState messenger;
      await t.pumpWidget(_app(Scaffold(body: Builder(builder: (context) {
        messenger = ScaffoldMessenger.of(context);
        return const SizedBox();
      }))));
      await addWater(messenger, api: api);
      await t.pumpAndSettle();
      expect(find.text('Anotado. Hoy llevas 1,25 litros de agua'), findsOneWidget);
      await t.tap(find.text('Deshacer'));
      await t.pumpAndSettle();
      expect(api.sent, [250, -250]);
      expect(api.ml, 1000);

      api.down = true;
      await addWater(messenger, api: api);
      await t.pumpAndSettle();
      expect(find.textContaining('No se pudo anotar el agua'), findsOneWidget);
    });

    test('agua en palabras', () {
      expect([for (final ml in [500, 1000, 1250, 1500, 2000]) waterWords(ml)], ['500 ml', '1 litro', '1,25 litros', '1,5 litros', '2 litros']);
    });
  });

  testWidgets('con «reducir movimiento» todo aparece de una vez', (t) async {
    await t.pumpWidget(_app(const Scaffold(body: PressScale(child: Appear(index: 5, child: Text('hola')))), still: true));
    expect(find.byType(Opacity), findsNothing);
    expect(find.text('hola'), findsOneWidget);
    await t.pumpWidget(_app(const Scaffold(body: Appear(index: 5, child: Text('hola')))));
    await t.pumpAndSettle();
    expect(t.widget<Opacity>(find.ancestor(of: find.text('hola'), matching: find.byType(Opacity)).first).opacity, 1);
  });
}
