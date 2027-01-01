import 'package:app_pasos/config/theme.dart';
import 'package:app_pasos/models/user.dart';
import 'package:app_pasos/providers/auth_provider.dart';
import 'package:app_pasos/screens/theme_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeAuth extends AuthProvider {
  User _me;
  final String? fails;
  final saved = <String>[];
  _FakeAuth({String? theme, UserClub? club, this.fails})
      : _me = User(id: 'u1', username: 'ana', displayName: 'Ana', role: 'user', avatar: 'runner', theme: theme, club: club);

  @override
  User? get user => _me;

  @override
  Future<String?> setTheme(String theme) async {
    saved.add(theme);
    if (fails != null) return fails;
    _me = _me.copyWith(theme: theme);
    notifyListeners();
    return null;
  }
}

Future<void> _open(WidgetTester tester, _FakeAuth auth, {Size size = const Size(400, 1500), double text = 1}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
    value: auth,
    child: ValueListenableBuilder<String>(
      valueListenable: AppTheme.active,
      builder: (_, _, _) => MaterialApp(
        theme: AppTheme.themeData,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)), child: child!),
        home: const ThemeScreen(),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(AppTheme.apply);

  testWidgets('tocar un tema cambia la app al momento y lo guarda en la cuenta', (tester) async {
    final auth = _FakeAuth();
    await _open(tester, auth);
    expect(find.byIcon(Icons.check_circle), findsOneWidget); // el clásico
    await tester.tap(find.byKey(const ValueKey('theme-desierto')));
    await tester.pumpAndSettle();
    expect(auth.saved, ['desierto']);
    expect(AppTheme.palette, AppPalette.desierto);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, AppPalette.desierto.background);
    // Tocar el que ya está no vuelve a guardar.
    await tester.tap(find.byKey(const ValueKey('theme-desierto')));
    await tester.pumpAndSettle();
    expect(auth.saved, ['desierto']);
  });

  testWidgets('«Cambia solo» pone el de la montaña de la semana y dice cuál es', (tester) async {
    final auth = _FakeAuth();
    await _open(tester, auth);
    final now = DateTime.now();
    expect(find.textContaining('Ahora: ${AppPalette.mountainNames[AppPalette.mountainIndex(now)]}'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('theme-semana')));
    await tester.pumpAndSettle();
    expect(auth.saved, ['semana']);
    expect(AppTheme.palette, AppPalette.ofWeek(now));
  });

  testWidgets('si no se pudo guardar, vuelve al de antes y avisa', (tester) async {
    AppTheme.apply(theme: 'selva');
    final auth = _FakeAuth(theme: 'selva', fails: 'Sin conexión');
    await _open(tester, auth);
    await tester.tap(find.byKey(const ValueKey('theme-noche')));
    await tester.pumpAndSettle();
    expect(AppTheme.palette, AppPalette.selva);
    expect(find.textContaining('No se pudo guardar el tema: Sin conexión'), findsOneWidget);
  });

  testWidgets('con club, el tema de serie lleva su color', (tester) async {
    final auth = _FakeAuth(club: const UserClub(id: 'c1', name: 'Team Norte', accent: 'blue'));
    await _open(tester, auth);
    expect(find.textContaining('con el color de Team Norte'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('theme-volcan')));
    await tester.pumpAndSettle();
    expect(AppTheme.primary, AppPalette.volcan.primary);
    await tester.tap(find.byKey(const ValueKey('theme-clasico')));
    await tester.pumpAndSettle();
    expect(AppTheme.primary, AppTheme.accents['blue']);
  });

  testWidgets('cabe en 320 px con letra al 200 %', (tester) async {
    await _open(tester, _FakeAuth(), size: const Size(320, 3200), text: 2);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('theme-noche')), findsOneWidget);
  });

  test('el tema viaja en el usuario y se guarda en la sesión', () {
    final u = User.fromJson({'id': 'u1', 'username': 'ana', 'theme': 'noche'});
    expect(u.theme, 'noche');
    expect(User.fromJson(u.toStorageJson()).theme, 'noche');
    expect(u.copyWith(xp: 5).theme, 'noche');
    expect(User.fromJson({'id': 'u1', 'username': 'ana', 'theme': null}).theme, isNull);
  });
}
