import '../models/summit.dart';
import 'run_features_api.dart';

/// La Expedición: la montaña de la semana (backend: /api/summit). Ver docs/EXPEDICION.md.
class SummitApi {
  const SummitApi();
  RunFeaturesApi get _api => RunFeaturesApi.instance;

  Future<SummitState> current() async => SummitState.fromJson(await _api.get('/summit', {'stops': '1'}));

  /// Planta la bandera y cobra: esta semana o, con [lastWeek], lo que quedó
  /// pendiente de la pasada.
  Future<SummitPrize> claim({bool lastWeek = false}) async => SummitPrize.fromJson(await _api.post('/summit/claim', {if (lastWeek) 'week': 'last'}));

  /// Pasa la parada [stop]: `how` es 'game' o el id de su tarea.
  Future<SummitState> passStop(int stop, String how) async => SummitState.fromJson(await _api.post('/summit/stop', {'stop': stop, 'how': how}));

  /// Ya vio cómo quedó la semana [week].
  Future<void> seenResult(String week) => _api.post('/leagues/ack-result', {'week': week});

  /// Anima a alguien de mi montaña (una vez al día por persona).
  Future<void> cheer(String userId) => _api.post('/summit/cheer', {'userId': userId});
}

/// Lo que se cobra al plantar la bandera.
class SummitPrize {
  final int reward;
  final int bonus; // parte del premio que es por el puesto
  final int position;
  final int racers;
  const SummitPrize({this.reward = 0, this.bonus = 0, this.position = 0, this.racers = 0});

  factory SummitPrize.fromJson(Map<String, dynamic> j) {
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    return SummitPrize(reward: n('reward'), bonus: n('bonus'), position: n('position'), racers: n('racers'));
  }
}
