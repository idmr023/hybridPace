import '../models/summit.dart';
import 'run_features_api.dart';

/// La Expedición: la montaña de la semana (backend: /api/summit). Ver docs/EXPEDICION.md.
class SummitApi {
  const SummitApi();
  RunFeaturesApi get _api => RunFeaturesApi.instance;

  Future<SummitState> current() async => SummitState.fromJson(await _api.get('/summit'));

  /// Cobra el premio por hacer cumbre esta semana o, con [lastWeek], el que
  /// quedó pendiente de la pasada. Devuelve los pasos ganados.
  Future<int> claim({bool lastWeek = false}) async =>
      ((await _api.post('/summit/claim', {if (lastWeek) 'week': 'last'}))['reward'] as num?)?.toInt() ?? 0;

  /// Anima a alguien de mi montaña (una vez al día por persona).
  Future<void> cheer(String userId) => _api.post('/summit/cheer', {'userId': userId});
}
