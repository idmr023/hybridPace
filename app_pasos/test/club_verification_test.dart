import 'package:app_pasos/models/user.dart';
import 'package:app_pasos/screens/admin/club_verifications_screen.dart';
import 'package:app_pasos/services/club_directory.dart';
import 'package:app_pasos/widgets/club_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _club(String status) => {
      'id': 'c1',
      'name': 'Team Lima',
      'accent': 'blue',
      'logoVersion': 0,
      'code': 'ABC123',
      'membersCount': 12,
      'createdAt': '2026-12-01T12:00:00Z',
      'verification': {'status': status, 'evidence': 'Instagram @teamlima, soy el capitán', 'note': ''},
      'owner': {'id': 'u1', 'name': 'Ana', 'username': 'ana', 'email': 'ana@correo.pe', 'phone': '987654321', 'since': '2026-11-01T12:00:00Z'},
    };

void main() {
  test('administrador: solo con role admin (el coach no lo es)', () {
    expect(User.fromJson({'id': 'u1', 'role': 'admin'}).isAdmin, isTrue);
    expect(User.fromJson({'id': 'u1', 'role': 'user', 'accountType': 'coach'}).isAdmin, isFalse);
    expect(User.fromJson({'id': 'u1'}).isAdmin, isFalse);
  });

  test('verificado: se lee del servidor y se guarda en la sesión', () {
    final u = User.fromJson({'id': 'u1', 'club': {'id': 'c1', 'name': 'T', 'verified': true}});
    expect(u.club?.verified, isTrue);
    expect(User.fromJson(u.toStorageJson()).club?.verified, isTrue);
    expect(ClubChoice.fromJson({'id': 'c1', 'name': 'T'}).verified, isFalse);
  });

  testWidgets('lista: marca de verificado; por código sin verificar se avisa', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          ClubChoiceTile(club: const ClubChoice(id: 'c1', name: 'Team Lima', verified: true, membersCount: 3), selected: false, onTap: null),
          ClubChoiceTile(club: const ClubChoice(id: 'c2', name: 'Copia Lima', membersCount: 1, code: 'ZZZ111'), selected: false, onTap: null),
        ]),
      ),
    ));
    expect(find.byIcon(Icons.verified), findsOneWidget);
    expect(find.text('1 miembro · sin verificar'), findsOneWidget);
  });

  testWidgets('admin: ve la evidencia y el contacto; verificar y rechazar con motivo', (tester) async {
    final reviews = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: ClubVerificationsScreen(
        load: (status) async => {'clubs': status == 'pending' ? [_club('pending')] : []},
        review: (id, status, note) async => reviews.add('$id:$status:$note'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Instagram @teamlima, soy el capitán'), findsOneWidget);
    expect(find.textContaining('ana@correo.pe'), findsOneWidget);

    await tester.tap(find.text('Verificar'));
    await tester.pumpAndSettle();
    expect(reviews, ['c1:approved:']);

    // Rechazar sin motivo no se envía.
    await tester.tap(find.text('Rechazar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Rechazar'));
    await tester.pumpAndSettle();
    expect(reviews.length, 1);

    await tester.tap(find.text('Rechazar').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'No coincide con el Instagram');
    await tester.tap(find.widgetWithText(FilledButton, 'Rechazar'));
    await tester.pumpAndSettle();
    expect(reviews.last, 'c1:rejected:No coincide con el Instagram');
  });
}
