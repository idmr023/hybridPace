import 'run_features_api.dart';

/// «Mi panel» (plan, mapa muscular, carrera, nutrición y recuperación) y el
/// mismo panel de un atleta para su coach (sin Strava). Ver docs/DASHBOARD.md.
class DashboardApi {
  const DashboardApi();
  RunFeaturesApi get _api => RunFeaturesApi.instance;
  static String get _tz => '${RunFeaturesApi.tzOffsetMin}';

  Future<Map<String, dynamic>> mine() => _api.get('/dashboard', {'tz': _tz});
  Future<Map<String, dynamic>> setShare(bool share) => _api.put('/dashboard/share', {'shareWithCoach': share});
  Future<Map<String, dynamic>> athlete(String clubId, String groupId, String userId) =>
      _api.get('/clubs/$clubId/groups/$groupId/athletes/$userId/dashboard', {'tz': _tz});
}
