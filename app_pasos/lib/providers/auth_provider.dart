import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/climber_look.dart';
import '../models/user.dart';
import '../services/app_places.dart';
import '../services/summit_live.dart';
import '../services/today_live.dart';
import '../services/auth_service.dart';
import '../services/workout_draft.dart';
import '../screens/rewind/rewind_screen.dart';
import '../services/xp_service.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService = AuthService();
  static const _storage = FlutterSecureStorage();
  static const _userKey = 'auth_user';

  User? _user;
  String? _token;
  bool _isLoading = true;
  String? _error;

  User? get user => _user;
  String? get token => _token;
  bool get isLoading => _isLoading;
  bool get isAuthenticated => _token != null && _user != null;
  String? get error => _error;

  Future<void> tryAutoLogin() async {
    _isLoading = true;
    notifyListeners();

    final token = await _authService.getToken();
    final user = await _authService.getSavedUser();

    if (token != null && user != null) {
      _token = token;
      _user = user;
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> login(String username, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _authService.login(username, password);
      _token = result['token'] as String;
      _user = result['user'] as User;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Crea la cuenta con los datos del alta por pasos (ver [AuthService.register]).
  Future<bool> register(Map<String, dynamic> body) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _authService.register(body);
      _token = result['token'] as String;
      _user = result['user'] as User;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Entró por "Soy coach" con una cuenta de atleta: la marca como coach.
  Future<bool> becomeCoach() async {
    final token = _token;
    if (token == null) return false;
    if (_user?.isCoach == true) return true;
    try {
      _user = await _authService.becomeCoach(token);
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    await _authService.logout();
    // El entrenamiento a medias es de esta cuenta: no debe abrirse en otra.
    await WorkoutDraftStore.clear();
    // El Rewind guardado en memoria es de esta cuenta.
    RewindApi.clear();
    await SummitLive.instance.clear();
    await TodayLive.instance.clear();
    await PlaceUses.clear();
    _token = null;
    _user = null;
    notifyListeners();
  }

  Future<bool> updateProfile({String? displayName, String? email, String? avatar, double? weight, double? height, String? goal, List<String>? features, ClimberLook? look}) async {
    final token = _token;
    if (token == null) return false;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final user = await _authService.updateProfile(token, displayName: displayName, email: email, avatar: avatar, weight: weight, height: height, goal: goal, features: features, look: look);
      _user = user;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// «¿Cómo corres?»: null = por mi cuenta; un club mío = modo club.
  /// Devuelve null si salió bien o el mensaje de error.
  Future<String?> setPrimaryClub(String? clubId) async {
    final token = _token;
    if (token == null) return 'Inicia sesión de nuevo';
    try {
      _user = await _authService.putProfile(token, {'primaryClub': clubId});
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  /// Tema de la app (clave de `AppPalette`, o «semana»). Se guarda en la cuenta
  /// para que sea el mismo en el celular y en la web. Devuelve null si salió
  /// bien o el mensaje de error.
  Future<String?> setTheme(String theme) async {
    final token = _token;
    if (token == null) return 'Inicia sesión de nuevo';
    try {
      _user = await _authService.putProfile(token, {'theme': theme});
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<void> refreshXp() async {
    if (_token == null) return;
    try {
      final xpService = XpService(_token!);
      final data = await xpService.getXp();
      final newXp = data['xp'] as int? ?? _user?.xp ?? 0;
      final newLevel = data['level'] as int? ?? _user?.level ?? 0;
      final newTitle = data['title'] as String? ?? _user?.title ?? '';
      _user = _user?.copyWith(xp: newXp, level: newLevel, title: newTitle) ?? _user;
      await _storage.write(key: _userKey, value: jsonEncode(_user!.toStorageJson()));
      notifyListeners();
    } catch (_) {}
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// Elimina la cuenta. Devuelve null si salió bien o el mensaje de error.
  Future<String?> deleteAccount(String password) async {
    final token = _token;
    if (token == null) return 'Inicia sesión de nuevo';
    try {
      await _authService.deleteAccount(token, password);
    } on TimeoutException {
      return 'El servidor tardó demasiado. Cierra sesión y entra de nuevo: si ya no puedes, la cuenta se eliminó.';
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
    _token = null;
    _user = null;
    notifyListeners();
    return null;
  }

  Future<bool> changePassword(String currentPassword, String newPassword) async {
    final token = _token;
    if (token == null) return false;
    _error = null;
    try {
      final newToken = await _authService.changePassword(token, currentPassword, newPassword);
      _token = newToken;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<void> refreshProfile() async {
    if (_token == null) return;
    try {
      final user = await _authService.getProfile(_token!);
      _user = user;
      await _storage.write(key: _userKey, value: jsonEncode(_user!.toStorageJson()));
      notifyListeners();
    } catch (_) {}
  }
}
