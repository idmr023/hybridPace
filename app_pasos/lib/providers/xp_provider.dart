import 'package:flutter/material.dart';
import '../services/xp_service.dart';

class XpProvider extends ChangeNotifier {
  XpService? _service;

  int _xp = 0;
  int _level = 0;
  String _title = '';
  // Rango unificado: la liga es el tramo de niveles (Bronce 0-9, Plata 10-19…).
  String _tierName = 'Bronce';
  Color _tierColor = const Color(0xFFCD7F32);
  String? _nextTierName;
  int _levelsToNextTier = 0;
  Map<String, dynamic> _progress = {};
  List<Map<String, dynamic>> _rewards = [];
  bool _isLoading = false;
  String? _error;

  int get xp => _xp;
  int get level => _level;
  String get title => _title;
  String get tierName => _tierName;
  Color get tierColor => _tierColor;
  String? get nextTierName => _nextTierName;
  int get levelsToNextTier => _levelsToNextTier;
  Map<String, dynamic> get progress => _progress;
  List<Map<String, dynamic>> get rewards => _rewards;
  bool get isLoading => _isLoading;
  String? get error => _error;

  void setToken(String token) {
    _service = XpService(token);
  }

  Future<void> loadXp() async {
    if (_service == null) return;
    _isLoading = true;
    notifyListeners();

    try {
      final data = await _service!.getXp();
      _xp = data['xp'] as int;
      _level = data['level'] as int;
      _title = data['title'] as String? ?? '';
      final tier = data['tier'];
      if (tier is Map) {
        _tierName = tier['name']?.toString() ?? 'Bronce';
        final hex = tier['color']?.toString().replaceFirst('#', '');
        final v = int.tryParse(hex ?? '', radix: 16);
        if (v != null) _tierColor = Color(0xFF000000 | v);
      }
      final next = data['nextTier'];
      _nextTierName = next is Map ? next['name']?.toString() : null;
      _levelsToNextTier = next is Map ? ((next['levelsLeft'] as num?)?.toInt() ?? 0) : 0;
      _progress = data['progress'] as Map<String, dynamic>? ?? {};
      _rewards = (data['rewards'] as List?)
              ?.map((r) => r as Map<String, dynamic>)
              .toList() ??
          [];
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> claimReward(String rewardKey) async {
    if (_service == null) return false;
    try {
      await _service!.claimReward(rewardKey);
      await loadXp();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}