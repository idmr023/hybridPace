import 'package:app_pasos/config/theme.dart';
import 'package:app_pasos/models/user.dart';
import 'package:app_pasos/services/club_directory.dart';
import 'package:app_pasos/widgets/club_home_card.dart';
import 'package:app_pasos/widgets/club_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => AppTheme.apply());

  test('acento: el del club principal; sin club o desconocido, el de la marca', () {
    expect(AppTheme.primary, AppTheme.brand);
    AppTheme.apply(clubAccent: 'blue');
    expect(AppTheme.primary, AppTheme.accents['blue']);
    expect(AppTheme.active.value, 'clasico|blue');
    expect(AppTheme.themeData.colorScheme.primary, AppTheme.accents['blue']);
    AppTheme.apply(clubAccent: 'fucsia-raro');
    expect(AppTheme.primary, AppTheme.brand);
    AppTheme.apply(clubAccent: 'teal');
    AppTheme.apply();
    expect(AppTheme.active.value, 'clasico|');
  });

  test('paleta de clubes: misma lista que el servidor (utils/clubBranding.js)', () {
    expect(AppTheme.accents.keys, ['orange', 'pink', 'purple', 'blue', 'teal', 'green']);
  });

  test('usuario: club principal se lee, se guarda en la sesión y sobrevive a copyWith', () {
    final solo = User.fromJson({'id': 'u1', 'username': 'ana'});
    expect(solo.club, isNull);
    final team = User.fromJson({'id': 'u1', 'username': 'ana', 'club': {'id': 'c1', 'name': 'Team Lima', 'accent': 'pink'}});
    expect(team.club?.name, 'Team Lima');
    expect(User.fromJson(team.toStorageJson()).club?.accent, 'pink');
    expect(team.copyWith(xp: 10).club?.id, 'c1');
    expect(User.fromJson(solo.toStorageJson()).club, isNull);
  });

  test('unirse: con código si se encontró por código; por id si salió de la lista', () {
    expect(const ClubChoice(id: 'c1', name: 'A').joinBody(), {'clubId': 'c1', 'primary': true});
    expect(const ClubChoice(id: 'c1', name: 'A', code: 'ABC123').joinBody(), {'code': 'ABC123', 'primary': true});
  });

  test('logo: dirección pública con versión; sin logo no hay dirección', () {
    expect(clubLogoUrl('c1', 0), isNull);
    expect(clubLogoUrl('', 2), isNull);
    expect(clubLogoUrl('c1', 3), endsWith('/public/clubs/c1/logo?v=3'));
    final u = User.fromJson({'id': 'u1', 'username': 'ana', 'club': {'id': 'c1', 'name': 'T', 'logoVersion': 4}});
    expect(User.fromJson(u.toStorageJson()).club?.logoVersion, 4);
    expect(ClubChoice.fromJson({'id': 'c1', 'name': 'T', 'logoVersion': 2}).logoVersion, 2);
  });

  testWidgets('insignia sin logo: iniciales, sin pedir nada a la red', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ClubBadge(name: 'Team Lima', color: Colors.blue))));
    expect(find.text('TL'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  test('insignia: iniciales del club', () {
    expect(ClubBadge.initials('Team Lima Runners'), 'TL');
    expect(ClubBadge.initials('cuy'), 'CU');
    expect(ClubBadge.initials('  '), '?');
  });

  testWidgets('Inicio en modo club: team, meta del mes y próxima salida', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ClubHomeCard(
            club: const UserClub(id: 'c1', name: 'Team Lima', accent: 'blue'),
            load: (id) async => {
              'month': {'percent': 40, 'km': 80, 'goalKm': 200},
              'live': [1, 2],
              'outings': [],
            },
          ),
        ),
      ),
    ));
    expect(find.text('Team Lima'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Este mes: 80.0 km de 200 km'), findsOneWidget);
    expect(find.text('2 compañeros corriendo en vivo'), findsOneWidget);
    expect(find.text('Sin salidas programadas'), findsOneWidget);
  });

  testWidgets('Inicio en modo club: sin red queda la cabecera, sin errores', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ClubHomeCard(
          club: const UserClub(id: 'c1', name: 'Team Lima'),
          load: (id) async => throw Exception('sin red'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Team Lima'), findsOneWidget);
    expect(find.text('PRÓXIMA SALIDA'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
