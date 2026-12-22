import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/routine.dart';
import '../../services/active_workout_store.dart';
import '../../services/workout_alerts.dart';
import 'workout_screen.dart';

/// Abre el entrenamiento guardado donde quedó.
Future<void> resumeActiveWorkout(BuildContext context, ActiveWorkout w) {
  return Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => WorkoutScreen(
        routineName: w.routineName,
        exercises: w.exercises,
        routineId: w.routineId,
        resume: w,
      ),
    ),
  );
}

bool _opening = false;

/// Tocar la notificación del entrenamiento: abrirlo directo (si no está ya abierto).
Future<void> openActiveWorkoutFromNotification(BuildContext context) async {
  if (_opening || WorkoutAlerts.screenOpen) return;
  _opening = true;
  try {
    final w = await ActiveWorkoutStore.load();
    if (w != null && context.mounted && !WorkoutAlerts.screenOpen) await resumeActiveWorkout(context, w);
  } finally {
    _opening = false;
  }
}

String _progressLabel(ActiveWorkout w) {
  final mins = DateTime.now().difference(w.startedAt).inMinutes;
  return '${w.doneSets} de ${w.totalSets} series · empezó hace ${mins < 60 ? '$mins min' : '${mins ~/ 60} h ${mins % 60} min'}';
}

/// Al abrir la app: si Android la cerró a mitad de un entrenamiento, ofrecer
/// continuarlo. Se pregunta una vez por arranque.
Future<void> promptResumeActiveWorkout(BuildContext context) async {
  if (_opening || WorkoutAlerts.screenOpen) return;
  // Si Android cerró la app, pudo quedar la notificación de la cuenta atrás.
  WorkoutAlerts.cancel();
  final w = await ActiveWorkoutStore.load();
  if (w == null || !context.mounted || _opening || WorkoutAlerts.screenOpen) return;
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Tienes un entrenamiento sin terminar'),
      content: Text('${w.routineName}\n${_progressLabel(w)}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, 'later'), child: const Text('Luego')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, 'discard'),
          child: const Text('Descartar', style: TextStyle(color: AppTheme.error)),
        ),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'resume'), child: const Text('Continuar')),
      ],
    ),
  );
  if (!context.mounted) return;
  if (choice == 'resume') {
    await resumeActiveWorkout(context, w);
  } else if (choice == 'discard') {
    await ActiveWorkoutStore.clear();
    WorkoutAlerts.cancel();
  }
}

/// Empieza un entrenamiento nuevo sin pisar uno a medias: si hay uno guardado,
/// pregunta si continuarlo o descartarlo.
Future<void> startWorkoutSafely(
  BuildContext context, {
  required String routineName,
  required List<RoutineExercise> exercises,
  String? routineId,
}) async {
  final w = await ActiveWorkoutStore.load();
  if (!context.mounted) return;
  if (w != null) {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ya tienes un entrenamiento en curso'),
        content: Text('${w.routineName}\n${_progressLabel(w)}\n\nSi empiezas otro, ese se descarta.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'new'),
            child: const Text('Empezar nuevo', style: TextStyle(color: AppTheme.error)),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'resume'), child: const Text('Continuar ese')),
        ],
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 'resume') return resumeActiveWorkout(context, w);
    await ActiveWorkoutStore.clear();
    WorkoutAlerts.cancel();
    if (!context.mounted) return;
  }
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => WorkoutScreen(routineName: routineName, exercises: exercises, routineId: routineId),
    ),
  );
}

/// Aviso "Entrenamiento en curso" arriba de Gimnasio.
class ActiveWorkoutBanner extends StatefulWidget {
  const ActiveWorkoutBanner({super.key});

  @override
  State<ActiveWorkoutBanner> createState() => _ActiveWorkoutBannerState();
}

class _ActiveWorkoutBannerState extends State<ActiveWorkoutBanner> {
  ActiveWorkout? _workout;

  @override
  void initState() {
    super.initState();
    ActiveWorkoutStore.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    ActiveWorkoutStore.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final w = await ActiveWorkoutStore.load();
    if (mounted) setState(() => _workout = w);
  }

  @override
  Widget build(BuildContext context) {
    final w = _workout;
    if (w == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppTheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.fitness_center, color: AppTheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ENTRENAMIENTO EN CURSO', style: AppTheme.labelLarge.copyWith(color: AppTheme.primary)),
                Text(w.routineName, style: AppTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(_progressLabel(w), style: AppTheme.bodySmall),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Descartar',
            icon: const Icon(Icons.close, size: 20),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('¿Descartar el entrenamiento?'),
                  content: const Text('Se pierden las series que no guardaste.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Descartar', style: TextStyle(color: AppTheme.error)),
                    ),
                  ],
                ),
              );
              if (ok == true) await ActiveWorkoutStore.clear();
            },
          ),
          FilledButton(
            onPressed: () async {
              await resumeActiveWorkout(context, w);
              _load();
            },
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
  }
}
