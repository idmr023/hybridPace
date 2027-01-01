import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user.dart';
import '../utils/run_workout_format.dart';

/// Deporte elegido arriba en Deportes y En vivo (correr, trail, bici, nadar).
/// Compartido por las dos pestañas y recordado entre aperturas.
class SportChoice extends ValueNotifier<String> {
  SportChoice._() : super('run');
  static final SportChoice instance = SportChoice._();

  static const _prefKey = 'sports_hub_sport';
  bool _loaded = false;

  /// Deportes que usa la cuenta (Menú → Mi cuenta → Funciones de la app).
  static List<String> enabled(User? user) => [
        for (final id in runWorkoutSports.keys)
          if (user?.uses(id) ?? true) id,
      ];

  /// Los que se pueden hacer en vivo (con GPS): todos menos nadar.
  static List<String> live(User? user) => enabled(user).where((s) => s != 'swim').toList();

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final s = (await SharedPreferences.getInstance()).getString(_prefKey);
    if (s != null && runWorkoutSports.containsKey(s)) value = s;
  }

  Future<void> set(String s) async {
    value = s;
    await (await SharedPreferences.getInstance()).setString(_prefKey, s);
  }
}
