import 'package:app_pasos/data/peru_locations.dart';
import 'package:app_pasos/models/app_features.dart';
import 'package:app_pasos/models/user.dart';
import 'package:app_pasos/providers/auth_provider.dart';
import 'package:app_pasos/screens/main_shell.dart';
import 'package:app_pasos/screens/register_screen.dart';
import 'package:app_pasos/services/club_directory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Clubes de mentira: uno en la lista pública y otro solo por código.
class _FakeDirectory extends ClubDirectory {
  const _FakeDirectory();

  @override
  Future<List<ClubChoice>> search([String query = '']) async =>
      const [ClubChoice(id: 'c1', name: 'Team Lima', accent: 'blue', membersCount: 12)];

  @override
  Future<ClubChoice> byCode(String code) async {
    if (code.toUpperCase() != 'ABC123') throw Exception('No existe un club con ese código');
    return const ClubChoice(id: 'c2', name: 'Cuy Runners', accent: 'green', membersCount: 3, code: 'ABC123');
  }
}

User _user(List<String>? features) =>
    User.fromJson({'id': 'u1', 'username': 'ana', 'role': 'user', 'avatar': 'runner', 'features': features});

void main() {
  test('Perú: 25 departamentos y 196 provincias, sin repetir dentro de cada uno', () {
    expect(peruProvinces.length, 25);
    expect(peruProvinces.values.fold<int>(0, (n, list) => n + list.length), 196);
    for (final list in peruProvinces.values) {
      expect(list.toSet().length, list.length);
    }
  });

  test('cuenta sin usos guardados: todo activo; con usos: solo esos', () {
    final old = _user(null);
    expect(old.features, isNull);
    expect(old.uses(AppFeature.gym), isTrue);
    expect(old.usesSports, isTrue);
    expect(_user([]).features, isNull);

    final gymOnly = _user(['gym', 'otro']);
    expect(gymOnly.features, ['gym']);
    expect(gymOnly.uses(AppFeature.run), isFalse);
    expect(gymOnly.usesSports, isFalse);
    // Se conserva al guardar y leer la sesión.
    expect(User.fromJson(gymOnly.toStorageJson()).features, ['gym']);
    expect(User.fromJson(old.toStorageJson()).features, isNull);
  });

  test('pestañas visibles según los usos de la cuenta', () {
    const all = [MainShell.tabHome, MainShell.tabRun, MainShell.tabGym, MainShell.tabLive, MainShell.tabCoach, MainShell.tabProfile];
    expect(MainShell.visibleTabs(null, wide: false), all);
    expect(MainShell.visibleTabs(_user(null), wide: false), all);
    expect(MainShell.visibleTabs(_user(['gym']), wide: false), [MainShell.tabHome, MainShell.tabGym, MainShell.tabCoach, MainShell.tabProfile]);
    // Nadar no va en vivo: sin pestaña En vivo.
    expect(MainShell.visibleTabs(_user(['swim', 'steps']), wide: false), [MainShell.tabHome, MainShell.tabRun, MainShell.tabCoach, MainShell.tabProfile]);
    expect(MainShell.visibleTabs(_user(['ride']), wide: false), [MainShell.tabHome, MainShell.tabRun, MainShell.tabLive, MainShell.tabCoach, MainShell.tabProfile]);
    expect(MainShell.visibleTabs(_user(['steps']), wide: false), [MainShell.tabHome, MainShell.tabCoach, MainShell.tabProfile]);
    expect(MainShell.visibleTabs(_user(['steps']), wide: true).last, MainShell.tabCoachPanel);
  });

  test('pestaña inicial según lo elegido', () {
    expect(RegisterScreen.tabFor(['gym', 'swim']), MainShell.tabRun);
    expect(RegisterScreen.tabFor(['gym', 'nutrition']), MainShell.tabGym);
    expect(RegisterScreen.tabFor(['steps']), MainShell.tabHome);
  });

  group('alta por pasos', () {
    Widget wrap(Widget w) => ChangeNotifierProvider(create: (_) => AuthProvider(), child: MaterialApp(home: w));

    Future<void> next(WidgetTester tester) async {
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
    }

    Future<void> pick(WidgetTester tester, Key field, String option) async {
      await tester.tap(find.byKey(field));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    /// Llena las seis primeras pantallas y deja la app en "¿Para qué vas a usar la app?".
    Future<void> fillUntilFeatures(WidgetTester tester) async {
      await tester.enterText(find.widgetWithText(TextFormField, 'Tu nombre'), 'Ana Pérez');
      await tester.enterText(find.widgetWithText(TextFormField, 'Tu edad'), '29');
      await next(tester);
      expect(find.text('Ana, ¿dónde vives?'), findsOneWidget);
      await pick(tester, const ValueKey('department'), 'Arequipa');
      await pick(tester, const ValueKey('province-Arequipa'), 'Islay');
      await next(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'Celular (opcional)'), '987654321');
      await tester.enterText(find.widgetWithText(TextFormField, 'Correo electrónico'), 'Ana@Correo.pe');
      await next(tester);
      expect(find.text('Crea tu acceso'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'Contraseña'), 'secreta1');
      await next(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'Peso (opcional)'), '61,5');
      await next(tester);
      await tester.tap(find.text('Ganar músculo'));
      await tester.tap(find.byKey(const ValueKey('days-5')));
      await next(tester);
      expect(find.text('¿Para qué vas a usar la app?'), findsOneWidget);
    }

    /// Elige correr y llega a "¿Cómo corres?" (solo aparece si corre).
    Future<void> fillUntilRunMode(WidgetTester tester) async {
      await fillUntilFeatures(tester);
      await tester.tap(find.text('Correr'));
      await tester.pump();
      expect(find.text('Paso 7 de 8'), findsOneWidget);
      await next(tester);
      expect(find.text('¿Cómo corres?'), findsOneWidget);
      // Sin elegir cómo corre no se avanza.
      await tester.tap(find.text('Crear cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('¿Cómo corres?'), findsOneWidget);
    }

    testWidgets('no avanza con datos inválidos', (tester) async {
      await tester.pumpWidget(wrap(const RegisterScreen()));
      await tester.enterText(find.widgetWithText(TextFormField, 'Tu nombre'), 'A');
      await tester.enterText(find.widgetWithText(TextFormField, 'Tu edad'), '9');
      await next(tester);
      expect(find.text('Paso 1 de 7'), findsOneWidget);
      expect(find.text('Entre 13 y 100 años'), findsOneWidget);
    });

    testWidgets('sin correr: siete pantallas, no pregunta por el team y crea la cuenta', (tester) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Map<String, dynamic>? body;
      int? days;
      int? tab;
      ClubChoice? club = const ClubChoice(id: 'x', name: 'x');
      await tester.pumpWidget(wrap(RegisterScreen(
        directory: const _FakeDirectory(),
        submit: (b, d, c) async {
          body = b;
          days = d;
          club = c;
          return null;
        },
        onDone: (t) => tab = t,
      )));
      await fillUntilFeatures(tester);
      expect(find.textContaining('Esto activa o desactiva funciones en la app'), findsOneWidget);

      // Sin elegir nada no se puede crear la cuenta.
      await tester.tap(find.text('Crear cuenta'));
      await tester.pumpAndSettle();
      expect(body, isNull);

      await tester.tap(find.text('Nadar'));
      await tester.tap(find.text('Entrenar en gimnasio'));
      await tester.pump();
      expect(find.text('Paso 7 de 7'), findsOneWidget);
      await tester.tap(find.text('Crear cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('¿Cómo corres?'), findsNothing);

      expect(body, {
        'email': 'ana@correo.pe',
        'password': 'secreta1',
        'displayName': 'Ana Pérez',
        'age': 29,
        'country': 'Perú',
        'department': 'Arequipa',
        'province': 'Islay',
        'phone': '987654321',
        'weight': 61.5,
        'goal': 'gain_muscle',
        'features': ['swim', 'gym'],
        'accountType': 'athlete',
        'avatar': 'runner',
      });
      expect(days, 5);
      expect(club, isNull); // por mi cuenta
      expect(tab, MainShell.tabRun);
    });

    testWidgets('correo repetido: vuelve a la pantalla del acceso con el aviso', (tester) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var done = false;
      await tester.pumpWidget(wrap(RegisterScreen(
        directory: const _FakeDirectory(),
        submit: (_, _, _) async => 'Ese correo ya tiene una cuenta. Inicia sesión.',
        onDone: (_) => done = true,
      )));
      await fillUntilRunMode(tester);
      await tester.tap(find.text('Por mi cuenta'));
      await tester.pump();
      await tester.tap(find.text('Crear cuenta'));
      await tester.pumpAndSettle();
      expect(done, isFalse);
      expect(find.text('Crea tu acceso'), findsOneWidget);
      expect(find.text('Ese correo ya tiene una cuenta. Inicia sesión.'), findsOneWidget);
    });

    testWidgets('con un team: elige uno de la lista, cambia por código y entra en modo club', (tester) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      ClubChoice? club;
      int? tab;
      await tester.pumpWidget(wrap(RegisterScreen(
        directory: const _FakeDirectory(),
        submit: (_, _, c) async {
          club = c;
          return null;
        },
        onDone: (t) => tab = t,
      )));
      await fillUntilRunMode(tester);
      await tester.tap(find.text('Con un team running'));
      await tester.pumpAndSettle();
      // Con team pero sin club elegido no se avanza.
      await tester.tap(find.text('Crear cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('¿Cómo corres?'), findsOneWidget);

      await tester.tap(find.text('Team Lima'));
      await tester.pumpAndSettle();
      expect(find.text('Tu team'), findsOneWidget);
      await tester.tap(find.text('Elegir otro'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('club-code')), 'zzz999');
      await tester.tap(find.text('Buscar'));
      await tester.pumpAndSettle();
      expect(find.text('No existe un club con ese código'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('club-code')), 'abc123');
      await tester.tap(find.text('Buscar'));
      await tester.pumpAndSettle();
      expect(find.text('Cuy Runners'), findsOneWidget);

      await tester.tap(find.text('Crear cuenta'));
      await tester.pumpAndSettle();
      expect(club?.id, 'c2');
      expect(club?.joinBody(), {'code': 'ABC123', 'primary': true});
      // En modo club se empieza en Inicio (donde está lo del team).
      expect(tab, MainShell.tabHome);
    });
  });
}
