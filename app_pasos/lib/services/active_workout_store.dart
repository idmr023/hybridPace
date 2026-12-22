import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/routine.dart';

/// Foto de un entrenamiento de gym en curso. Se guarda en el teléfono con cada
/// cambio para que, si Android cierra la app en segundo plano, se pueda
/// continuar donde quedó. Los tiempos se guardan como horas reales (epoch),
/// así el reloj total, el descanso y la cuenta atrás siguen bien al volver.
class ActiveWorkout {
  final String routineName;
  final String? routineId;
  final List<RoutineExercise> exercises;
  final DateTime startedAt;
  final DateTime savedAt;
  final int exerciseIndex;
  final int currentSet;
  final bool resting;
  /// Fin del descanso en curso (null si está en pausa o no hay descanso).
  final DateTime? restEndsAt;
  /// Segundos que faltaban si el descanso quedó en pausa.
  final int? restPausedRemaining;
  /// Cuenta atrás de un ejercicio por tiempo: clave de la serie, fin o pausa.
  final String? timedKey;
  final DateTime? timedEndsAt;
  final int? timedPausedRemaining;
  final Set<String> completedSets;
  final Map<String, double> setWeights;
  final Map<String, int> setReps;
  final Map<String, int> setRir;
  final Map<String, int> setSeconds;
  final Set<String> touchedWeights;
  final Map<String, String> unitByExercise;
  final Set<int> calibrated;
  final int xp;

  ActiveWorkout({
    required this.routineName,
    this.routineId,
    required this.exercises,
    required this.startedAt,
    DateTime? savedAt,
    this.exerciseIndex = 0,
    this.currentSet = 1,
    this.resting = false,
    this.restEndsAt,
    this.restPausedRemaining,
    this.timedKey,
    this.timedEndsAt,
    this.timedPausedRemaining,
    this.completedSets = const {},
    this.setWeights = const {},
    this.setReps = const {},
    this.setRir = const {},
    this.setSeconds = const {},
    this.touchedWeights = const {},
    this.unitByExercise = const {},
    this.calibrated = const {},
    this.xp = 0,
  }) : savedAt = savedAt ?? DateTime.now();

  int get totalSets => exercises.fold(0, (s, e) => s + e.sets);
  int get doneSets => completedSets.length;

  /// Un entrenamiento abandonado hace más de 18 h ya no se ofrece.
  bool isStale(DateTime now) => now.difference(savedAt) > const Duration(hours: 18);

  static int? _ms(DateTime? d) => d?.millisecondsSinceEpoch;
  static DateTime? _date(Object? v) => v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;

  Map<String, dynamic> toJson() => {
        'v': 1,
        'routineName': routineName,
        'routineId': routineId,
        // RoutineExercise.fromJson lee el id en "exercise".
        'exercises': exercises.map((e) => {...e.toJson(), 'exercise': e.exerciseId}).toList(),
        'startedAt': _ms(startedAt),
        'savedAt': _ms(savedAt),
        'index': exerciseIndex,
        'set': currentSet,
        'resting': resting,
        'restEndsAt': _ms(restEndsAt),
        'restPaused': restPausedRemaining,
        'timedKey': timedKey,
        'timedEndsAt': _ms(timedEndsAt),
        'timedPaused': timedPausedRemaining,
        'completed': completedSets.toList(),
        'weights': setWeights,
        'reps': setReps,
        'rir': setRir,
        'seconds': setSeconds,
        'touched': touchedWeights.toList(),
        'units': unitByExercise,
        'calibrated': calibrated.toList(),
        'xp': xp,
      };

  static Map<String, T> _map<T>(Object? v, T Function(Object?) conv) =>
      v is Map ? {for (final e in v.entries) e.key.toString(): conv(e.value)} : <String, T>{};

  /// null si el JSON no es un entrenamiento válido.
  static ActiveWorkout? fromJson(Map<String, dynamic> j) {
    try {
      final exercises = (j['exercises'] as List? ?? const [])
          .map((e) => RoutineExercise.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((e) => e.exerciseId.isNotEmpty)
          .toList();
      final startedAt = _date(j['startedAt']);
      if (exercises.isEmpty || startedAt == null) return null;
      final index = ((j['index'] as num?)?.toInt() ?? 0).clamp(0, exercises.length - 1);
      return ActiveWorkout(
        routineName: (j['routineName'] as String?) ?? 'Rutina',
        routineId: j['routineId'] as String?,
        exercises: exercises,
        startedAt: startedAt,
        savedAt: _date(j['savedAt']),
        exerciseIndex: index,
        currentSet: ((j['set'] as num?)?.toInt() ?? 1).clamp(1, exercises[index].sets.clamp(1, 99)),
        resting: j['resting'] == true,
        restEndsAt: _date(j['restEndsAt']),
        restPausedRemaining: (j['restPaused'] as num?)?.toInt(),
        timedKey: j['timedKey'] as String?,
        timedEndsAt: _date(j['timedEndsAt']),
        timedPausedRemaining: (j['timedPaused'] as num?)?.toInt(),
        completedSets: {...(j['completed'] as List? ?? const []).map((e) => e.toString())},
        setWeights: _map(j['weights'], (v) => (v as num?)?.toDouble() ?? 0),
        setReps: _map(j['reps'], (v) => (v as num?)?.toInt() ?? 0),
        setRir: _map(j['rir'], (v) => (v as num?)?.toInt() ?? 0),
        setSeconds: _map(j['seconds'], (v) => (v as num?)?.toInt() ?? 0),
        touchedWeights: {...(j['touched'] as List? ?? const []).map((e) => e.toString())},
        unitByExercise: _map(j['units'], (v) => v == 'lb' ? 'lb' : 'kg'),
        calibrated: {...(j['calibrated'] as List? ?? const []).whereType<num>().map((e) => e.toInt())},
        xp: (j['xp'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Guarda el entrenamiento en curso en SharedPreferences (uno a la vez).
class ActiveWorkoutStore {
  ActiveWorkoutStore._();
  static const _key = 'gym_active_workout_v1';

  /// Avisa cuando cambia (para el aviso "Entrenamiento en curso").
  static final changes = ValueNotifier<int>(0);

  static Future<ActiveWorkout?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return null;
      final w = ActiveWorkout.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
      if (w == null || w.isStale(DateTime.now())) {
        await prefs.remove(_key);
        return null;
      }
      return w;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(ActiveWorkout w) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final had = prefs.containsKey(_key);
      await prefs.setString(_key, jsonEncode(w.toJson()));
      if (!had) changes.value++;
    } catch (e) {
      debugPrint('[ActiveWorkoutStore] save: $e');
    }
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
      changes.value++;
    } catch (_) {}
  }
}
