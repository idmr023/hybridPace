import 'package:app_pasos/screens/social/friends_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeApi extends FriendsApi {
  final calls = <String>[];
  Map<String, dynamic> state = {
    'success': true,
    'enabled': true,
    'friends': [
      {'id': 'f1', 'user': {'_id': 'u1', 'username': 'beto99', 'name': 'Beto', 'avatar': 'runner'}},
    ],
    'incoming': [
      {'id': 'r1', 'user': {'_id': 'u2', 'username': 'carla', 'name': 'Carla', 'avatar': 'runner'}},
    ],
    'outgoing': <Map>[],
  };

  @override
  Future<Map<String, dynamic>> list() async => state;
  @override
  Future<Map<String, dynamic>> search(String q) async {
    calls.add('search:$q');
    return {
      'users': [
        {'_id': 'u3', 'username': 'dani', 'name': 'Dani', 'avatar': 'runner', 'relation': 'none'},
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> request(String userId) async {
    calls.add('request:$userId');
    return {'relation': 'outgoing'};
  }

  @override
  Future<Map<String, dynamic>> accept(String id) async {
    calls.add('accept:$id');
    state = {
      ...state,
      'incoming': <Map>[],
      'friends': [...state['friends'] as List, {'id': id, 'user': {'_id': 'u2', 'username': 'carla', 'name': 'Carla'}}],
    };
    return {'relation': 'friends'};
  }

  @override
  Future<Map<String, dynamic>> remove(String id) async {
    calls.add('remove:$id');
    return {'relation': 'none'};
  }
}

void main() {
  testWidgets('amigos: lista, aceptar solicitud y agregar desde la búsqueda', (tester) async {
    final api = _FakeApi();
    await tester.pumpWidget(MaterialApp(home: FriendsScreen(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('Beto'), findsOneWidget);
    expect(find.text('Solicitudes (1)'), findsOneWidget);
    expect(find.text('Amigos (1)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('accept_r1')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('accept:r1'));
    expect(find.text('Amigos (2)'), findsOneWidget);
    expect(find.textContaining('Solicitudes'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('friendSearch')), 'da');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(api.calls, contains('search:da'));
    expect(find.text('Dani'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('addFriend_u3')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('request:u3'));
    expect(find.text('Enviada'), findsOneWidget);
  });
}
