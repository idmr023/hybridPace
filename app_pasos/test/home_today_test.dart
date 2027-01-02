import 'dart:io';

import 'package:app_pasos/config/theme.dart';
import 'package:app_pasos/models/user.dart';
import 'package:app_pasos/models/summit.dart';
import 'package:app_pasos/providers/auth_provider.dart';
import 'package:app_pasos/screens/home_screen.dart';
import 'package:app_pasos/services/app_places.dart';
import 'package:app_pasos/services/run_features_api.dart';
import 'package:app_pasos/services/summit_live.dart';
import 'package:app_pasos/services/today_live.dart';
import 'package:app_pasos/utils/today_text.dart';
import 'package:app_pasos/widgets/home_places.dart';
import 'package:app_pasos/widgets/today_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

User _user(List<String>? features) => User.fromJson({'_id': 'u1', 'username': 'ana', 'displayName': 'Ana', if (features != null) 'features': features});

String _day(int n) => TodayLive.dayKey(DateTime.now().add(Duration(days: n)));

const _run = {'kind': 'run', 'type': 'easy', 'title': 'Rodaje suave', 'km': 8, 'done': false, 'source': 'plan'};

Map<String, dynamic> _today({Map? planned = _run, String stage = 'ask', Map? card, String bubble = '', List runs = const [], bool hasPlan = true}) => {
      'today': _day(0),
      'stage': stage,
      'bubble': bubble,
      'planned': planned,
      'runs': runs,
      'hasPlan': hasPlan,
      'card': {'sessionId': 's1', 'minutes': 50, 'moveTo': _day(1), 'gymDone': false, 'status': null, 'next': null, ...?card},
    };

/// Servidor de mentira: responde `/coach/today` y anota lo que le piden.
class _Api implements RunFeaturesApi {
  Map<String, dynamic> Function() today;
  final calls = <String>[];
  bool down = false;
  _Api(this.today);

  Future<Map<String, dynamic>> _reply(String call) async {
    calls.add(call);
    if (down) throw Exception('sin internet');
    return today();
  }

  @override
  Future<Map<String, dynamic>> get(String path, [Map<String, String>? q]) => _reply('GET $path');
  @override
  Future<Map<String, dynamic>> post(String path, [Object? body]) => _reply('POST $path ${(body as Map)['status']} ${body['feeling'] ?? body['reason']}');
  @override
  Future<Map<String, dynamic>> put(String path, Object body) => _reply('PUT $path ${(body as Map)['date']}');
  @override
  Future<Map<String, dynamic>> delete(String path) => _reply('DELETE ${path.split('?').first}');
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  final User? user;
  _Auth(this.user);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Widget _app(Widget child, {double scale = 1, User? user}) => ChangeNotifierProvider<AuthProvider>.value(
      value: _Auth(user),
      child: MaterialApp(
        theme: AppTheme.themeData,
        builder: (context, w) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  late _Api api;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = _Api(_today);
    TodayLive.instance.api = api;
  });
  tearDown(() async => TodayLive.instance.clear());

  Future<void> show(WidgetTester t, Map<String, dynamic> d, {double scale = 1, User? user}) async {
    api.today = () => d;
    await t.pumpWidget(_app(const TodayCard(), scale: scale, user: user));
    await TodayLive.instance.refresh();
    await t.pumpAndSettle();
  }

  group('palabras', () {
    String line(String type, {num km = 8, bool approx = false}) => todayHeadline({'kind': 'run', 'type': type, 'km': km, 'kmEstimated': approx});

    test('qué toca, sin jerga', () {
      expect(line('easy'), 'Correr 8 km, suave');
      expect(line('long', km: 16.5), 'Correr 16,5 km, sin apuro');
      expect(line('recovery', km: 5.4, approx: true), 'Correr unos 5,4 km, muy suave');
      expect(line('tempo', km: 0), 'Correr, a buen ritmo');
      expect(line('intervals'), 'Correr por series');
      expect(line('race', km: 21.1), '¡Hoy es tu carrera! 21,1 km');
      expect(todayHeadline({'kind': 'gym', 'gym': 'Día 3 - Viernes - Pierna'}), 'Gimnasio: Pierna');
      expect(todayHeadline({'kind': 'gym', 'title': 'Gym'}), 'Ir al gimnasio');
      expect(todayHeadline({'kind': 'cross', 'title': 'Natación'}), 'Natación');
    });

    test('nombres de rutina sin la etiqueta del día', () {
      expect(routineShortName('Día 1 - Lunes'), '');
      expect(routineShortName('Pierna (lunes y jueves)'), 'Pierna');
      expect(routineShortName('Empuje pesado'), 'Empuje pesado');
      expect(routineShortName('Gym: Espalda y bíceps'), 'Espalda y bíceps');
    });

    test('cómo hacerlo: lo del plan o una explicación corta', () {
      expect(todayDetail(_run, minutes: 50), 'Unos 50 minutos. A un paso en el que puedas conversar.');
      expect(todayDetail({..._run, 'description': '8 km suaves: debes poder conversar.'}), 'A un paso en el que puedas conversar.');
      expect(todayDetail({..._run, 'description': 'Con 6 rectas al final'}), 'Con 6 rectas al final.');
      expect(todayDetail({'kind': 'run', 'type': 'intervals', 'title': '6x800', 'description': "15' suave + 6x800 a 4:30"}), "15' suave + 6x800 a 4:30.");
      expect(todayDetail({'kind': 'run', 'type': 'intervals', 'title': 'Series en pista', 'description': '6 de 800 m'}), 'Series en pista: 6 de 800 m.');
      expect(durationWords(120), 'Cerca de 2 horas.');
      expect(durationWords(100), 'Cerca de 1 hora y 40 minutos.');
    });

    test('qué viene después', () {
      final friday = DateTime(2027, 1, 1, 22);
      expect(nextWords({..._run, 'date': '2027-01-02'}, friday), 'Mañana toca: correr 8 km, suave');
      expect(nextWords({'kind': 'run', 'type': 'race', 'km': 10, 'date': '2027-01-03'}, friday), 'El domingo toca: ¡tu carrera!');
      expect(nextWords(null, friday), isNull);
    });

    test('qué muestra la tarjeta', () {
      expect(todayView(_today()), TodayView.start);
      expect(todayView(_today(planned: {..._run, 'done': true})), TodayView.how);
      expect(todayView(_today(stage: 'how')), TodayView.how);
      expect(todayView(_today(stage: 'rest', planned: {'kind': 'rest'})), TodayView.rest);
      expect(todayView(_today(stage: 'answered', card: {'status': 'done'})), TodayView.done);
      expect(todayView(_today(stage: 'answered', card: {'status': 'skipped'})), TodayView.skipped);
      expect(todayView(_today(stage: 'intro', planned: null)), TodayView.empty);
      expect(todayView({'stage': 'ask', 'planned': _run}), TodayView.start); // servidor sin `card`
    });
  });

  testWidgets('dice qué toca y «Ya lo hice» pregunta cómo te fue', (t) async {
    await show(t, _today());
    expect(find.text('Correr 8 km, suave'), findsOneWidget);
    expect(find.text('Empezar'), findsOneWidget);
    await t.tap(find.text('Ya lo hice'));
    await t.pumpAndSettle();
    expect(find.text('¿Cómo te fue?'), findsOneWidget);
    await t.tap(find.text('Volver'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ya lo hice'));
    await t.pumpAndSettle();
    api.today = () => _today(stage: 'answered', bubble: '¡Bien ahí!', card: {'status': 'done', 'next': {..._run, 'date': _day(1)}});
    await t.tap(find.text('Bien'));
    await t.pumpAndSettle();
    expect(api.calls.last, 'POST /coach/today done 4');
    expect(find.text('Listo por hoy'), findsOneWidget);
    expect(find.text('¡Bien ahí!'), findsOneWidget);
    expect(find.text('Mañana toca: correr 8 km, suave'), findsOneWidget);
    expect(find.text('Anotar mis km para la expedición'), findsOneWidget); // sin carrera grabada

    api.today = _today;
    await t.tap(find.text('Cambiar respuesta'));
    await t.pumpAndSettle();
    expect(api.calls, contains('DELETE /coach/today'));
    expect(find.text('Empezar'), findsOneWidget);
  });

  testWidgets('después de correr pregunta sola, y recuerda el gimnasio', (t) async {
    await show(t, _today(stage: 'how', planned: {..._run, 'done': true, 'gym': 'Día 2 - Pierna'}, runs: [{'km': 8.24}]));
    expect(find.text('Vimos tu carrera de 8,2 km.'), findsOneWidget);
    expect(find.text('Volver'), findsNothing);
    await show(t, _today(stage: 'answered', planned: {..._run, 'done': true, 'gym': 'Día 2 - Pierna'}, runs: [{'km': 8.24}], card: {'status': 'done'}));
    expect(find.text('Carrera lista'), findsOneWidget); // aún falta el gimnasio
    expect(find.text('Ahora, gimnasio: Pierna'), findsOneWidget);
    expect(find.text('Anotar mis km para la expedición'), findsNothing);
  });

  testWidgets('día de técnica: un botón abre todos los ejercicios', (t) async {
    final names = ['Skipping A', 'Talones', 'Carioca', 'Multisaltos'];
    final routines = [{'id': 'r1', 'name': 'Técnica jueves', 'drills': 4, 'items': [for (final n in names) {'title': n, 'detail': '3 × 30 m', 'kind': 'drill'}]}];
    final tech = {'kind': 'run', 'type': 'technique', 'title': 'Técnica', 'km': 2, 'kmEstimated': true, 'description': 'Rutina: Técnica jueves', 'source': 'plan', 'gym': 'Día 2 - Pierna'};
    for (final scale in [1.0, 2.0]) {
      await show(t, _today(planned: tech, card: {'runRoutines': routines}), scale: scale);
      expect(find.textContaining('Rutina:'), findsNothing);
      expect(find.text('Ver los 4 ejercicios'), findsOneWidget);
      expect(find.byKey(const ValueKey('today-go-gym')), findsOneWidget, reason: 'el gimnasio sigue ahí');
      await t.ensureVisible(find.byKey(const ValueKey('today-exercises')));
      await t.tap(find.byKey(const ValueKey('today-exercises')));
      await t.pumpAndSettle();
      for (final n in names) {
        expect(find.text(n), findsOneWidget, reason: n);
      }
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
    }
    await show(t, _today());
    expect(find.byKey(const ValueKey('today-exercises')), findsNothing);
  });

  testWidgets('correr y gimnasio el mismo día: se ven los dos y se empieza por cualquiera', (t) async {
    final both = {..._run, 'gym': 'Día 2 - Pierna'};
    await show(t, _today(planned: both));
    expect(find.text('Hoy te tocan dos'), findsOneWidget);
    expect(find.text('Correr 8 km, suave'), findsOneWidget);
    expect(find.text('Gimnasio: Pierna'), findsOneWidget);
    expect(find.byKey(const ValueKey('today-go')), findsOneWidget);
    expect(find.byKey(const ValueKey('today-go-gym')), findsOneWidget);
    expect(find.text('Ya corrí'), findsOneWidget);
    // El gimnasio ya está: queda con su visto y solo falta correr.
    await show(t, _today(planned: both, card: {'gymDone': true}));
    expect(find.text('Gimnasio: Pierna'), findsOneWidget);
    expect(find.text('Ya lo hiciste'), findsOneWidget);
    expect(find.byKey(const ValueKey('today-go-gym')), findsNothing);
    expect(find.text('Empezar'), findsOneWidget);
    // Un solo entreno: como siempre.
    await show(t, _today());
    expect(find.text('Hoy te toca'), findsOneWidget);
    expect(find.byKey(const ValueKey('today-gym')), findsNothing);
    // Otro deporte + gimnasio también.
    await show(t, _today(planned: {'kind': 'cross', 'title': 'Natación', 'gym': 'Torso'}));
    expect(find.text('Natación'), findsOneWidget);
    expect(find.text('Gimnasio: Torso'), findsOneWidget);
  });

  test('lo que viene también nombra el gimnasio', () {
    final now = DateTime(2027, 3, 8);
    expect(nextWords({..._run, 'date': '2027-03-09', 'gym': 'Pierna'}, now), 'Mañana toca: correr 8 km, suave, y gimnasio');
    expect(nextWords({..._run, 'date': '2027-03-09'}, now), 'Mañana toca: correr 8 km, suave');
    expect(alsoGym({'kind': 'gym', 'gym': 'Pierna'}), isNull);
    expect(alsoGym({..._run, 'gym': 'Gimnasio'}), 'Ir al gimnasio');
  });

  testWidgets('«Hoy no puedo»: pasarlo a mañana, con deshacer', (t) async {
    await show(t, _today());
    await t.tap(find.text('Hoy no puedo'));
    await t.pumpAndSettle();
    api.today = () => _today(stage: 'rest', planned: {'kind': 'rest'}, card: {'next': {..._run, 'date': _day(1)}});
    await t.tap(find.text('Pasarlo a mañana'));
    await t.pumpAndSettle();
    expect(api.calls, contains('PUT /plan/sessions/s1 ${_day(1)}'));
    expect(find.text('Hoy descansas'), findsOneWidget);
    await t.tap(find.text('Deshacer'));
    await t.pumpAndSettle();
    expect(api.calls, contains('PUT /plan/sessions/s1 ${_day(0)}'));
  });

  testWidgets('sin mañana libre solo pide el motivo', (t) async {
    await show(t, _today(card: {'moveTo': null}));
    await t.tap(find.text('Hoy no puedo'));
    await t.pumpAndSettle();
    expect(find.text('Pasarlo a mañana'), findsNothing);
    api.today = () => _today(stage: 'answered', bubble: 'Pasa.', card: {'status': 'skipped'});
    await t.tap(find.text('No tengo tiempo'));
    await t.pumpAndSettle();
    expect(api.calls.last, 'POST /coach/today skipped time');
    expect(find.text('Hoy lo dejamos ir'), findsOneWidget);
  });

  testWidgets('sin internet: avisa y no pierde la respuesta', (t) async {
    await show(t, _today());
    api.down = true;
    await t.tap(find.text('Ya lo hice'));
    await t.pumpAndSettle();
    await t.tap(find.text('Normal'));
    await t.pumpAndSettle();
    expect(find.textContaining('No se pudo guardar'), findsOneWidget);
    expect(find.text('¿Cómo te fue?'), findsOneWidget);
  });

  testWidgets('al abrir sin internet muestra lo guardado de hoy; lo de ayer no', (t) async {
    await TodayLive.instance.refresh();
    TodayLive.instance.state.value = null; // se cerró la app
    api.down = true;
    await TodayLive.instance.refresh();
    expect(TodayLive.instance.state.value?['planned'], _run);

    api
      ..down = false
      ..today = () => {..._today(), 'today': _day(-1)};
    await TodayLive.instance.refresh();
    api.down = true;
    await t.pumpWidget(_app(const TodayCard()));
    await TodayLive.instance.refresh();
    await t.pumpAndSettle();
    expect(TodayLive.instance.state.value, isNull);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.text('Salir a correr'), findsOneWidget); // se puede entrenar igual
  });

  testWidgets('sin plan ofrece qué hacer según lo que usa la cuenta', (t) async {
    final none = _today(stage: 'intro', planned: null, hasPlan: false);
    await show(t, none, user: _user(['run', 'gym']));
    expect(find.text('Salir a correr'), findsOneWidget);
    expect(find.text('Ir al gimnasio'), findsOneWidget);
    expect(find.text('Armar mi plan'), findsOneWidget);
    await show(t, none, user: _user(['gym']));
    expect(find.text('Salir a correr'), findsNothing);
    expect(find.text('Armar mi plan'), findsNothing);
    await show(t, none, user: _user(['nutrition']));
    expect(find.text('¿Qué quieres hacer hoy?'), findsNothing);
  });

  testWidgets('todo cabe en 320 px con la letra al 200 %', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final next = {..._run, 'date': _day(1)};
    for (final d in [
      _today(planned: {..._run, 'gym': 'Día 2 - Pierna y glúteos'}),
      _today(stage: 'how', runs: [{'km': 8.2}]),
      _today(stage: 'answered', bubble: '¡Bien ahí!', card: {'status': 'done', 'next': next}),
      _today(stage: 'rest', planned: {'kind': 'rest'}, card: {'next': next}),
      _today(stage: 'intro', planned: null),
    ]) {
      await show(t, d, scale: 2);
      expect(t.takeException(), isNull);
    }
    await show(t, _today(), scale: 2);
    await t.ensureVisible(find.text('Hoy no puedo'));
    await t.tap(find.text('Hoy no puedo'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.pumpWidget(_app(const HomePlaces(), scale: 2));
    await t.pumpAndSettle();
    expect(find.text('Afiches'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('el texto sobre el color del tema se lee en todos los temas', () {
    double ratio(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
    }

    for (final c in [for (final p in AppPalette.all) p.primary, ...AppTheme.accents.values]) {
      expect(ratio(AppTheme.inkOn(c), c), greaterThanOrEqualTo(4.5), reason: '$c');
      expect(ratio(AppTheme.inkOn(AppTheme.inkOn(c)), AppTheme.inkOn(c)), greaterThanOrEqualTo(4.5));
    }
  });

  group('Hoy completo', () {
    SummitState mountain({bool gate = false}) => SummitState.fromJson({
          'mountain': {'key': 'misti', 'name': 'Misti', 'kind': 'volcan', 'baseM': 3400, 'summitM': 5822},
          'me': {'id': 'u1', 'isMe': true, 'frac': 0.3, 'altitudeM': 4127, if (gate) 'stop': {'index': 0, 'title': 'La roca', 'game': 'jump', 'goal': 8}},
          'climbers': [{'id': 'u1', 'name': 'Ana', 'isMe': true, 'frac': 0.3, 'altitudeM': 4127}],
          'rules': {'fullDayPoints': 150, 'dayCap': 0.2},
        });
    tearDown(() => SummitLive.instance.state.value = null);

    // La letra de las pruebas es más ancha que la real y aquí importa qué cabe.
    setUpAll(() async {
      final inter = FontLoader('InterTight');
      for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.contains('Inter'))) {
        inter.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      }
      await inter.load();
    });

    Future<void> home(WidgetTester t, {Size size = const Size(360, 700), bool coach = false}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final user = User.fromJson({'_id': 'u1', 'username': 'ana', 'displayName': 'Ana', 'features': ['run'], if (coach) 'accountType': 'coach'});
      SummitLive.instance.state.value = mountain();
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(value: _Auth(user), child: MaterialApp(theme: AppTheme.themeData, home: const HomeScreen())));
      await TodayLive.instance.refresh();
      await t.pumpAndSettle();
    }

    testWidgets('la montaña de portada y «Empezar» a la vista, sin deslizar', (t) async {
      for (final size in const [Size(320, 568), Size(360, 640), Size(360, 720), Size(360, 780), Size(412, 890)]) {
        await t.pumpWidget(const SizedBox());
        await home(t, size: size);
        expect(find.text('Expedición Misti'), findsOneWidget);
        expect(t.takeException(), isNull);
        // Por encima de la barra de abajo (65 px).
        if (size.height >= 700) expect(t.getBottomLeft(find.byKey(const ValueKey('today-go'))).dy, lessThanOrEqualTo(size.height - 65), reason: '$size');
      }
      expect(find.byKey(const ValueKey('home-coach')), findsNothing);
    });

    testWidgets('quien entrena a otros tiene sus atletas a un toque', (t) async {
      await home(t, size: const Size(360, 1400), coach: true);
      expect(find.byKey(const ValueKey('home-coach')), findsOneWidget);
    });

    testWidgets('lo de hoy dice cuánto me sube; con una parada pendiente no promete', (t) async {
      SummitLive.instance.state.value = mountain();
      await show(t, _today(planned: {..._run, 'km': 5}));
      expect(find.text('Hacerlo te sube unos 400 m.'), findsOneWidget);
      SummitLive.instance.state.value = mountain(gate: true);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('today-climb')), findsNothing);
      SummitLive.instance.state.value = null;
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('today-climb')), findsNothing);
    });
  });

  group('encontrar las cosas', () {
    List<String> ids(String q, [User? u]) => [for (final p in AppPlaces.search(q, u)) p.id];

    test('con las palabras de cada quien', () {
      for (final (q, id) in [
        ('kilos', 'body'), ('dieta', 'nutrition'), ('agua', 'nutrition'), ('colores', 'themes'), ('maratón', 'plan'), ('MARATON', 'plan'), ('garmin', 'upload'),
        ('amigos', 'friends'), ('video', 'posters'), ('montaña', 'summit'), ('expedición', 'summit'), ('cumbre', 'summit'), ('cerro', 'summit'), ('competencia', 'summit'), ('tienda', 'wallet'), ('pesas', 'gym'), ('récords', 'dashboard'),
        ('quiero anotar mi peso', 'body'), ('contraseña', 'profile'), ('emergencia', 'safety'), ('estirar', 'warmups'), ('ranking', 'summit'), ('liga', 'summit'), ('juego', 'summit'), ('zapatillas', 'shoes'),
        ('apuesta', 'bet'), ('pruebas', 'tests'), ('nadar', 'sports'), ('retos', 'arena'), ('código', 'join'), ('correr', 'live'), ('entrenamientos', 'training'),
      ]) {
        expect(ids(q), isNotEmpty, reason: q);
        expect(ids(q).first, id, reason: q);
      }
      expect(ids('flexiones'), containsAll(['duels', 'tests']));
      expect(ids('xyz'), isEmpty);
      expect(ids('de la'), isEmpty);
    });

    test('solo lo que usa la cuenta', () {
      final gymOnly = _user(['gym']);
      expect(ids('maratón', gymOnly), isEmpty);
      expect(AppPlaces.visible(gymOnly).map((p) => p.id), isNot(contains('duels')));
      expect(AppPlaces.visible(gymOnly).map((p) => p.id), containsAll(['gym', 'summit', 'themes']));
      expect({for (final p in AppPlaces.all) p.id}.length, AppPlaces.all.length); // sin repetidos
    });

    test('lo que más usas: entra a la tercera vez y no repite la barra de abajo', () {
      List<String> top(List<String> uses, {User? u, Set<String> hidden = const {'gym', 'live'}}) => [for (final p in PlaceUses.top(uses, u, hidden: hidden)) p.id];
      expect(top([]), ['duels', 'training', 'posters']);
      expect(top(['wallet', 'wallet']), ['duels', 'training', 'posters']);
      expect(top(['wallet', 'wallet', 'wallet', 'gym', 'gym', 'gym']), ['wallet', 'duels', 'training']);
      expect(top([...List.filled(3, 'wallet'), ...List.filled(5, 'plan'), ...List.filled(3, 'clubs')]), ['plan', 'clubs', 'wallet']);
      expect(top([], u: _user(['gym'])), ['posters', 'week', 'clubs']);
    });

    test('se recuerda lo que abres, hasta 40', () async {
      for (var i = 0; i < 45; i++) {
        await PlaceUses.record(i < 5 ? 'viejo' : 'plan');
      }
      final uses = await PlaceUses.load();
      expect(uses.length, 40);
      expect(uses, isNot(contains('viejo')));
    });
  });
}
