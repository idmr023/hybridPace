import 'run_features_api.dart';

/// Retos entre amigos (10 tipos, 1 vs 1 o grupo) y pruebas personales con
/// niveles. Ver docs/FRIENDS.md. Las pantallas aceptan otra instancia en
/// tests.
class ArenaApi {
  const ArenaApi();
  RunFeaturesApi get _api => RunFeaturesApi.instance;
  static String get _tz => '${RunFeaturesApi.tzOffsetMin}';

  Future<Map<String, dynamic>> types() => _api.get('/arena/types');
  Future<Map<String, dynamic>> list() => _api.get('/arena');
  Future<Map<String, dynamic>> create({
    required String type,
    required String mode,
    required int durationDays,
    String title = '',
    List<String> invite = const [],
  }) =>
      _api.post('/arena', {'type': type, 'mode': mode, 'durationDays': durationDays, 'title': title, 'invite': invite});
  Future<Map<String, dynamic>> join(String code) => _api.post('/arena/join', {'code': code});
  Future<Map<String, dynamic>> answerInvite(String id, {required bool accept}) =>
      _api.post('/arena/$id/${accept ? 'accept' : 'decline'}');
  Future<Map<String, dynamic>> detail(String id) => _api.get('/arena/$id', {'tz': _tz});
  Future<Map<String, dynamic>> log(String id, num amount) =>
      _api.post('/arena/$id/log', {'amount': amount, 'tz': RunFeaturesApi.tzOffsetMin});
  Future<Map<String, dynamic>> undo(String id, String logId) => _api.delete('/arena/$id/logs/$logId?tz=$_tz');
  Future<Map<String, dynamic>> invite(String id, List<String> userIds) => _api.post('/arena/$id/invite', {'userIds': userIds});
  Future<Map<String, dynamic>> leave(String id) => _api.post('/arena/$id/leave');

  Future<Map<String, dynamic>> skills() => _api.get('/arena/skills/me');
  Future<Map<String, dynamic>> skillHistory(String test) => _api.get('/arena/skills/$test/history');
  Future<Map<String, dynamic>> saveAttempt(String test, int value) => _api.post('/arena/skills/$test', {'value': value});

  Future<Map<String, dynamic>> friends() => _api.friends();
}

/// Color de un nivel (Bronce → Leyenda) desde "#RRGGBB".
int tierColorValue(Object? hex) {
  final s = (hex ?? '#CD7F32').toString().replaceFirst('#', '');
  return int.tryParse('FF$s', radix: 16) ?? 0xFFCD7F32;
}
