import 'package:flutter_test/flutter_test.dart';
import 'package:app_pasos/models/routine.dart';
import 'package:app_pasos/utils/routine_warmup.dart';

void main() {
  final routine = Routine(id: 'r1', name: 'Día 1 - Lunes', exercises: [
    RoutineExercise(exerciseId: 'c1', exerciseName: 'Calentamiento: bici estática', sets: 1, reps: '5 min'),
    RoutineExercise(exerciseId: 'c2', exerciseName: 'Movilidad de cadera', sets: 1, reps: '10'),
    RoutineExercise(exerciseId: 'b', exerciseName: 'Press de banca', sets: 4, reps: '8'),
  ]);

  test('el calentamiento de la rutina se separa del entrenamiento', () {
    expect(routine.exercises.where(isWarmupExercise).length, 2);
    expect(isWarmupExercise(routine.exercises[2]), isFalse);
    final w = routineWarmup(routine)!;
    expect(w.title, 'Bici estática y Movilidad de cadera');
    expect(w.moves.first.seconds, 300);
    expect(w.moves[1].reps, 10);
    expect(routineWarmup(Routine(id: 'x', name: 'x', exercises: [routine.exercises[2]])), isNull);
  });
}
