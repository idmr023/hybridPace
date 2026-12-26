// Calentamiento que viene dentro de una rutina de gimnasio (al importar se
// guarda como «Calentamiento: …», o el nombre ya lo dice: movilidad,
// activación…). Se hace antes, en «Calentar primero», y no cuenta como
// entrenamiento: ni series, ni récords, ni progresión de carga.

import 'package:flutter/material.dart';

import '../data/warmups.dart';
import '../models/routine.dart';

final _warmupRe = RegExp(r'\b(calentamiento|calentar|warm ?up|movilidad|activacion|entrada en calor)\b');

String _plain(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[áà]'), 'a')
    .replaceAll(RegExp('[éè]'), 'e')
    .replaceAll(RegExp('[íì]'), 'i')
    .replaceAll(RegExp('[óò]'), 'o')
    .replaceAll(RegExp('[úùü]'), 'u');

bool isWarmupExercise(RoutineExercise e) => _warmupRe.hasMatch(_plain(e.exerciseName));

/// Nombre sin el «Calentamiento:» del principio.
String warmupMoveName(String name) {
  final m = RegExp(r'^\s*calentamiento\s*[:\-–·]\s*', caseSensitive: false).firstMatch(name);
  final rest = m == null ? name : name.substring(m.end);
  return rest.isEmpty ? name : rest[0].toUpperCase() + rest.substring(1);
}

/// El calentamiento propio de la rutina como un calentamiento guiado
/// (null si no trae).
Warmup? routineWarmup(Routine routine) {
  final list = routine.exercises.where(isWarmupExercise).toList();
  if (list.isEmpty) return null;
  final names = list.map((e) => warmupMoveName(e.exerciseName)).toList();
  final title = names.length <= 2
      ? names.join(' y ')
      : '${names.take(2).join(', ')} y ${names.length - 2} más';
  return Warmup(
    id: 'routine-${routine.id}',
    title: title,
    subtitle: routine.name,
    group: 'body',
    icon: Icons.self_improvement,
    moves: [
      for (final e in list)
        () {
          final min = RegExp(r'(\d+)\s*min', caseSensitive: false).firstMatch(e.reps);
          final name = warmupMoveName(e.exerciseName);
          final sets = e.sets > 1 ? '${e.sets} series · ' : '';
          if (min != null) return WarmupMove(name, 'A ritmo suave.', seconds: int.parse(min.group(1)!) * 60);
          if (e.isTimed) return WarmupMove(name, '${sets}Suave, sin llegar al cansancio.', seconds: e.targetSeconds * (e.sets < 1 ? 1 : e.sets));
          final reps = int.tryParse(RegExp(r'^(\d+)').firstMatch(e.reps.trim())?.group(1) ?? '');
          if (reps != null && e.sets <= 1) return WarmupMove(name, 'Controlado, sin peso o con poco.', reps: reps);
          return WarmupMove(name, 'Controlado, sin peso o con poco.', detail: e.sets > 1 ? '${e.sets} × ${e.reps}' : e.reps);
        }(),
    ],
  );
}
