import '../models/summit.dart';
import 'run_features_api.dart';

/// La Cumbre: el cerro de la semana (backend: /api/summit). Ver docs/CUMBRE.md.
class SummitApi {
  const SummitApi();
  RunFeaturesApi get _api => RunFeaturesApi.instance;

  Future<SummitState> current() async => SummitState.fromJson(await _api.get('/summit'));

  /// Cobra el premio por hacer cumbre esta semana. Devuelve los pasos ganados.
  Future<int> claim() async => ((await _api.post('/summit/claim'))['reward'] as num?)?.toInt() ?? 0;

  /// Anima a alguien de mi cerro (una vez al día por persona).
  Future<void> cheer(String userId) => _api.post('/summit/cheer', {'userId': userId});
}
