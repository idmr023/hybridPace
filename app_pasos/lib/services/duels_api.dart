import 'run_features_api.dart';

/// Duelos de repeticiones contadas con la cámara (backend: /api/duels).
class DuelsApi {
  const DuelsApi();
  RunFeaturesApi get _api => RunFeaturesApi.instance;

  Future<Map<String, dynamic>> home() => _api.get('/duels');
  Future<Map<String, dynamic>> find(String exercise) => _api.post('/duels/find', {'exercise': exercise});
  Future<Map<String, dynamic>> open(String exercise, Map<String, dynamic> set) =>
      _api.post('/duels', {'exercise': exercise, 'set': set});
  Future<Map<String, dynamic>> live(String exercise) => _api.post('/duels/live', {'exercise': exercise});
  Future<Map<String, dynamic>> get(String id) => _api.get('/duels/$id');
  Future<Map<String, dynamic>> play(String id, Map<String, dynamic> set) => _api.post('/duels/$id/play', {'set': set});
  Future<Map<String, dynamic>> cancel(String id) => _api.post('/duels/$id/cancel');
}
