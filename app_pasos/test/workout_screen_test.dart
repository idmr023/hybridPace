import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_pasos/services/active_workout_store.dart';
import 'package:app_pasos/models/routine.dart';
import 'package:app_pasos/providers/gym_provider.dart';
import 'package:app_pasos/screens/gym/workout_screen.dart';
import 'package:app_pasos/screens/gym/routine_detail_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    // El diálogo de permisos de avisos ya se respondió (se prueba aparte).
    SharedPreferences.setMockInitialValues({'workout_alerts_asked_v1': true});
    // audioplayers (pitido) y flutter_tts tampoco: responder vacío.
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in ['xyz.luan/audioplayers.global', 'xyz.luan/audioplayers', 'flutter_tts']) {
      messenger.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
    }
    for (final ch in ['xyz.luan/audioplayers.global/events']) {
      messenger.setMockStreamHandler(EventChannel(ch), MockStreamHandler.inline(onListen: (_, __) {}));
    }
    // wakelock_plus no existe en el entorno de tests.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
  });

  testWidgets('El entrenamiento se dibuja en un celular sin errores de layout', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => GymProvider(),
      child: MaterialApp(
        home: WorkoutScreen(routineName: 'Pierna', exercises: [
          RoutineExercise(exerciseId: 'custom_sentadilla', exerciseName: 'Sentadilla', sets: 4, reps: '8-10', repsMin: 8, repsMax: 10),
        ]),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Sentadilla'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
  });

  test('Duración estimada y descanso legible', () {
    final ex = [
      RoutineExercise(exerciseId: 'a', sets: 4, reps: '8-10', restTime: 120),
      RoutineExercise(exerciseId: 'b', sets: 3, reps: '45s', restTime: 30),
    ];
    // 4×(40+120) + 3×(45+30) = 640 + 225 = 865 s ≈ 14 min
    expect(estimatedRoutineMinutes(ex), 14);
    expect(formatRest(45), '45 s');
    expect(formatRest(120), '2 min');
    expect(formatRest(90), '1:30 min');
  });

  testWidgets('El detalle de la rutina muestra los datos sin editar', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final routine = Routine(id: 'r1', name: 'Pierna', isWarmup: false, exercises: [
      RoutineExercise(exerciseId: 'custom_sentadilla', exerciseName: 'Sentadilla', sets: 4, reps: '8-10', repsMin: 8, repsMax: 10, restTime: 120),
    ]);
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => GymProvider(),
      child: MaterialApp(home: RoutineDetailScreen(routine: routine)),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Sentadilla'), findsOneWidget);
    expect(find.text('4 series × 8-10 reps · descanso 2 min'), findsOneWidget);
    expect(find.text('Sin peso: se calibra al entrenar'), findsOneWidget);
    expect(find.text('Empezar entrenamiento'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  Widget app(Widget home) => ChangeNotifierProvider(
        create: (_) => GymProvider(),
        child: MaterialApp(home: home),
      );

  test('El entrenamiento en curso se guarda y se recupera igual', () async {
    final started = DateTime.now().subtract(const Duration(minutes: 20));
    final restEnds = DateTime.now().add(const Duration(seconds: 50));
    await ActiveWorkoutStore.save(ActiveWorkout(
      routineName: 'Pierna',
      routineId: 'r1',
      exercises: [
        RoutineExercise(exerciseId: 'a', exerciseName: 'Sentadilla', sets: 3, reps: '8-10', restTime: 90),
        RoutineExercise(exerciseId: 'b', exerciseName: 'Plancha', sets: 2, reps: '45s'),
      ],
      startedAt: started,
      exerciseIndex: 0,
      currentSet: 2,
      resting: true,
      restEndsAt: restEnds,
      completedSets: {'0-0', '0-1'},
      setWeights: {'0-1': 60, '0-2': 60},
      setReps: {'0-1': 9},
      setSeconds: {'1-1': 40},
      unitByExercise: {'0': 'lb'},
      calibrated: {0},
      xp: 10,
    ));
    final w = (await ActiveWorkoutStore.load())!;
    expect(w.routineName, 'Pierna');
    expect(w.routineId, 'r1');
    expect(w.exercises.map((e) => e.exerciseId), ['a', 'b']);
    expect(w.exercises[1].isTimed, isTrue);
    expect(w.startedAt.millisecondsSinceEpoch, started.millisecondsSinceEpoch);
    expect(w.currentSet, 2);
    expect(w.resting, isTrue);
    expect(w.restEndsAt!.millisecondsSinceEpoch, restEnds.millisecondsSinceEpoch);
    expect(w.completedSets, {'0-0', '0-1'});
    expect(w.setWeights['0-2'], 60);
    expect(w.setReps['0-1'], 9);
    expect(w.setSeconds['1-1'], 40);
    expect(w.unitByExercise['0'], 'lb');
    expect(w.calibrated, {0});
    expect(w.xp, 10);
    await ActiveWorkoutStore.clear();
    expect(await ActiveWorkoutStore.load(), isNull);
  });

  test('Un entrenamiento abandonado hace más de 18 h no se ofrece', () async {
    final old = DateTime.now().subtract(const Duration(hours: 20));
    await ActiveWorkoutStore.save(ActiveWorkout(
      routineName: 'Viejo',
      exercises: [RoutineExercise(exerciseId: 'a', sets: 1, reps: '10')],
      startedAt: old,
      savedAt: old,
    ));
    expect(await ActiveWorkoutStore.load(), isNull);
  });

  testWidgets('Se guarda mientras entrenas y al retomar sigue en la misma serie', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final exercises = [
      RoutineExercise(exerciseId: 'custom_sentadilla', exerciseName: 'Sentadilla', sets: 3, reps: '10', restTime: 60),
    ];
    await tester.pumpWidget(app(WorkoutScreen(routineName: 'Pierna', exercises: exercises)));
    await tester.pump();
    await tester.tap(find.text('COMPLETAR SERIE').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    ActiveWorkout? saved = await tester.runAsync<ActiveWorkout?>(() => ActiveWorkoutStore.load());
    expect(saved, isNotNull);
    expect(saved!.completedSets, {'0-1'});
    expect(saved.resting, isTrue);
    expect(saved.restEndsAt, isNotNull);

    // Android cierra la app: se vuelve a abrir desde lo guardado.
    await tester.pumpWidget(const SizedBox());
    saved = (await tester.runAsync<ActiveWorkout?>(() => ActiveWorkoutStore.load()))!;
    await tester.pumpWidget(app(WorkoutScreen(
      routineName: saved.routineName,
      exercises: saved.exercises,
      resume: saved,
    )));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('DESCANSO'), findsOneWidget);
    expect(find.text('Serie 1 de 3'), findsOneWidget);
    await tester.tap(find.text('SALTAR DESCANSO'));
    await tester.pump();
    expect(find.text('Serie 2 de 3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Los ejercicios por tiempo tienen cuenta atrás y marcan la serie al llegar a cero', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(WorkoutScreen(routineName: 'Core', exercises: [
      RoutineExercise(exerciseId: 'custom_plancha', exerciseName: 'Plancha', sets: 2, reps: '3s', restTime: 30),
    ])));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('CUENTA ATRÁS'), findsOneWidget);
    expect(find.text('00:03'), findsOneWidget);
    await tester.ensureVisible(find.text('INICIAR'));
    await tester.tap(find.text('INICIAR'));
    await tester.pump();
    expect(find.text('PAUSAR'), findsOneWidget);
    // La cuenta atrás usa la hora real.
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 3300)));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('DESCANSO'), findsOneWidget);
    expect(find.text('CUENTA ATRÁS'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Al primer entrenamiento explica y ofrece activar los avisos del descanso', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(WorkoutScreen(routineName: 'Pierna', exercises: [
      RoutineExercise(exerciseId: 'custom_sentadilla', exerciseName: 'Sentadilla', sets: 2, reps: '10'),
    ])));
    await tester.pump();
    await tester.pump();
    expect(find.text('Avisos del descanso'), findsOneWidget);
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
    expect(find.text('Avisos del descanso'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
