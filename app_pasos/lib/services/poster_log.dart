import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cuándo se compartió o guardó el último afiche en este celular. El servidor no
/// guarda afiches: así La Expedición sabe que la tarea «Crea un afiche» está hecha.
class PosterLog {
  static const _key = 'poster_made_at';

  static Future<void> made() async {
    try {
      await (await SharedPreferences.getInstance()).setInt(_key, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('[PosterLog] $e');
    }
  }

  static Future<bool> since(DateTime from) async {
    try {
      return ((await SharedPreferences.getInstance()).getInt(_key) ?? 0) >= from.millisecondsSinceEpoch;
    } catch (_) {
      return false;
    }
  }
}
