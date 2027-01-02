import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../screens/training/run_workouts_screen.dart';
import '../utils/day_exercises.dart';

/// Los ejercicios de un día, uno por línea y numerados, con sus series y
/// metros. Así nadie tiene que buscar dónde quedaron. Ver docs/PANEL.md.
class DayExercises extends StatelessWidget {
  final List<Map> routines;

  /// Abrir la rutina (progreso, registrar, editar). null = no se ofrece.
  final void Function(String id)? onOpen;
  const DayExercises({super.key, required this.routines, this.onOpen});

  @override
  Widget build(BuildContext context) {
    var n = 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final r in routines) ...[
        if (routines.length > 1) Padding(padding: const EdgeInsets.only(top: 10), child: Text('${r['name']}', style: AppTheme.bodyMedium.copyWith(color: AppTheme.grey, fontWeight: FontWeight.w600))),
        for (final x in itemsIn(r)) _ExerciseRow(item: x, number: x['kind'] == 'drill' ? ++n : null),
        if (onOpen != null && r['id'] != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 4)),
              onPressed: () => onOpen!('${r['id']}'),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(routines.length > 1 ? 'Abrir ${r['name']}' : 'Abrir la rutina'),
            ),
          ),
      ],
    ]);
  }
}

class _ExerciseRow extends StatelessWidget {
  final Map item;
  final int? number;
  const _ExerciseRow({required this.item, this.number});

  @override
  Widget build(BuildContext context) {
    final detail = '${item['detail'] ?? ''}'.trim();
    final icon = switch (item['kind']) { 'warmup' => Icons.self_improvement, 'cooldown' => Icons.air, 'interval' => Icons.speed, _ => Icons.directions_run };
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 30),
            child: number == null
                ? Align(alignment: Alignment.centerLeft, child: Icon(icon, size: 20, color: AppTheme.grey))
                : Text('$number', style: AppTheme.bodyLarge.copyWith(color: AppTheme.primary, fontWeight: FontWeight.w700)),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${item['title']}', style: AppTheme.bodyLarge.copyWith(fontWeight: FontWeight.w600)),
              if (detail.isNotEmpty) Text(detail, style: AppTheme.bodyMedium.copyWith(color: AppTheme.grey)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// La lista en una hoja, desde la tarjeta de hoy.
Future<void> showDayExercises(BuildContext context, List<Map> routines) {
  final words = drillsWords(routines);
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(4))),
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.85),
        child: SingleChildScrollView(
          key: const ValueKey('day-exercises'),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(header: true, child: Text(words.isEmpty ? 'Paso a paso' : words, style: AppTheme.titleLarge)),
            const SizedBox(height: 8),
            DayExercises(
              routines: routines,
              onOpen: (id) {
                Navigator.pop(sheet);
                Navigator.push(context, MaterialPageRoute(builder: (_) => RunWorkoutDetailScreen(workoutId: id)));
              },
            ),
          ]),
        ),
      ),
    ),
  );
}
