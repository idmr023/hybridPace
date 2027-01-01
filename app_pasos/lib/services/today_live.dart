import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'run_features_api.dart';

/// Lo de hoy (`GET /api/coach/today`) para la tarjeta de Inicio. Guarda la
/// última respuesta del día: al abrir la app se ve al instante, aunque el
/// servidor tarde o no haya internet.
class TodayLive {
  TodayLive._();
  static final instance = TodayLive._();
  static const _key = 'today_card';

  RunFeaturesApi api = RunFeaturesApi.instance;

  /// null = todavía no se sabe.
  final state = ValueNotifier<Map<String, dynamic>?>(null);

  /// El último intento falló.
  final failed = ValueNotifier<bool>(false);

  static String dayKey(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

  int _request = 0;

  Future<void> refresh() async {
    final mine = ++_request;
    await _restore();
    try {
      final d = await api.get('/coach/today', {'tz': '${RunFeaturesApi.tzOffsetMin}'});
      if (mine == _request) await _set(d);
    } catch (e) {
      debugPrint('[TodayLive] $e');
      if (mine == _request) failed.value = true;
    }
  }

  /// Muestra lo guardado si es de hoy; lo de ayer no vale.
  Future<void> _restore() async {
    final today = dayKey(DateTime.now());
    if (state.value?['today'] == today) return;
    state.value = null;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return;
      final d = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (d['today'] == today && state.value == null) state.value = d;
    } catch (e) {
      debugPrint('[TodayLive] guardado: $e');
    }
  }

  Future<void> _set(Map<String, dynamic> d) async {
    failed.value = false;
    state.value = d;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(d));
    } catch (e) {
      debugPrint('[TodayLive] guardar: $e');
    }
  }

  /// Guarda «ya lo hice» / «hoy no puedo». Lanza si no se pudo.
  Future<void> answer(Map<String, dynamic> body) async {
    final mine = ++_request;
    final d = await api.post('/coach/today', {...body, 'tzOffsetMin': RunFeaturesApi.tzOffsetMin});
    if (mine == _request) await _set(d);
  }

  /// Borra la respuesta de hoy para cambiarla.
  Future<void> undo() async {
    await api.delete('/coach/today?tz=${RunFeaturesApi.tzOffsetMin}');
    await refresh();
  }

  /// Cambia de día una sesión del plan propio.
  Future<void> move(String sessionId, String date) async {
    await api.put('/plan/sessions/$sessionId', {'date': date});
    await refresh();
  }

  /// Al cerrar sesión: era de esa cuenta.
  Future<void> clear() async {
    _request++;
    state.value = null;
    failed.value = false;
    await (await SharedPreferences.getInstance()).remove(_key);
  }
}
