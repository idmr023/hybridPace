import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../data/warmups.dart';
import '../../utils/day_exercises.dart';
import '../../widgets/day_exercises.dart';
import '../gym/warmup_player_screen.dart';
import '../training/run_workouts_screen.dart';
import 'rf_common.dart';

const planTypeLabel = {
  'easy': 'Rodaje suave',
  'long': 'Fondo',
  'tempo': 'Tempo',
  'intervals': 'Series',
  'quality': 'Calidad',
  'technique': 'Técnica',
  'recovery': 'Recuperación',
  'race': 'Carrera',
  'rest': 'Descanso',
};

const _weekdayLong = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

/// Pregunta cuántos km hizo de verdad en una sesión del plan (por defecto, lo
/// planificado; si el plan no trae km exactos, vacío). null = canceló.
Future<double?> askDoneKm(BuildContext context, Map s) {
  final estimated = s['kmEstimated'] == true;
  final planned = (s['doneKm'] ?? (estimated ? null : s['distanceKm'])) as num?;
  final ctrl = TextEditingController(text: planned == null ? '' : '${planned % 1 == 0 ? planned.toInt() : planned}');
  return showDialog<double>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final km = double.tryParse(ctrl.text.trim().replaceAll(',', '.'));
        final valid = km != null && km >= 0.1 && km <= 300;
        return AlertDialog(
          title: const Text('¿Cuántos km hiciste?'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                estimated
                    ? 'Esta sesión no tiene km exactos${planKm(s, prefix: ' (')}${planKm(s).isEmpty ? '' : ')'}. Pon lo que marcó tu reloj o la app: tu coach lo verá.'
                    : 'El plan decía ${s['distanceKm'] ?? '-'} km. Si no pudiste completarlo, pon lo que hiciste: tu coach lo verá.',
                style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Kilómetros hechos', suffixText: 'km'),
              onChanged: (_) => setState(() {}),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(onPressed: valid ? () => Navigator.pop(ctx, km) : null, child: const Text('Guardar')),
          ],
        );
      },
    ),
  ).whenComplete(ctrl.dispose);
}

/// Ficha de un día del plan: qué toca (descripción completa, distancia,
/// ritmo objetivo, gimnasio del día) y lo que se puede hacer con él. Se abre
/// al tocar una sesión en Plan de carrera. [onToggle] con km marca la sesión
/// como hecha con esos km (los que de verdad hizo); sin km, la alterna.
/// [onEdit] cambia lo que toca ese día (solo en planes propios).
Future<void> showPlanSessionSheet(
  BuildContext context,
  Map s, {
  required String today,
  required String icon,
  Future<void> Function(Map s, [double? km])? onToggle,
  Future<void> Function(String? date, String title)? onComments,
  Future<void> Function(Map s)? onRequestChange,
  Future<void> Function(Map s)? onEdit,
  bool changePending = false,
}) {
  final date = s['date'] as String;
  final day = DateTime.parse(date);
  final done = s['done'] == true;
  final canToggle = onToggle != null && date.compareTo(today) <= 0;
  final canChange = onRequestChange != null && !done && date.compareTo(today) >= 0;
  final when = date == today ? 'Hoy' : '${_weekdayLong[day.weekday - 1]} ${fmtDay(date)}';
  final title = '${s['title'] ?? planTypeLabel[s['type']] ?? 'Sesión'}';
  final routines = routinesIn(s['runRoutines']);
  final description = dayNotes(s['description']?.toString(), routines);
  final gym = s['gymRoutine']?.toString() ?? '';

  Widget fact(IconData i, String label, String value, {VoidCallback? onTap}) => Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: AppTheme.corners,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(i, size: 18, color: AppTheme.primary),
              if (onTap != null) ...[const SizedBox(width: 6), Icon(Icons.edit, size: 14, color: AppTheme.grey)],
            ]),
            const SizedBox(height: 4),
            Text(value, style: AppTheme.titleMedium),
            Text(label, style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
          ]),
        ),
      );

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(4))),
    builder: (sheet) {
      Future<void> run(Future<void> Function() action) async {
        Navigator.pop(sheet);
        await action();
      }

      // Tocar los km: poner los que de verdad hizo (marca la sesión como hecha).
      Future<void> editKm() async {
        final km = await askDoneKm(sheet, s);
        if (km == null || !sheet.mounted) return;
        await run(() => onToggle!(s, km));
      }

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(icon, style: const TextStyle(fontSize: 30)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: AppTheme.titleLarge),
                  Text(
                    [when, if (planTypeLabel[s['type']] != null && planTypeLabel[s['type']] != title) planTypeLabel[s['type']]!].join(' · '),
                    style: AppTheme.bodySmall.copyWith(color: date == today ? AppTheme.secondary : AppTheme.grey),
                  ),
                ]),
              ),
              if (done) Icon(Icons.check_circle, color: AppTheme.tertiary),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              fact(Icons.straighten, done ? 'Plan' : (canToggle ? 'Distancia · toca para poner lo que hiciste' : 'Distancia'), planKm(s).isEmpty ? 'Sin km fijos' : planKm(s), onTap: canToggle && !done ? editKm : null),
              if (s['pace'] != null) fact(Icons.speed, 'Ritmo objetivo', '${s['pace']}'),
              if (done) fact(Icons.check, canToggle ? 'Hiciste · toca para corregir' : 'Hiciste', s['doneKm'] != null ? '${s['doneKm']} km' : planKm(s).isEmpty ? '✔' : planKm(s), onTap: canToggle ? editKm : null),
            ]),
            if (s['type'] != 'rest') ...[
              const SizedBox(height: 16),
              Text('QUÉ TOCA', style: AppTheme.labelLarge),
              const SizedBox(height: 4),
              // Primero el calentamiento, como parte de la sesión.
              WarmupStepRow(
                warmup: warmupForSport('run'),
                onOpen: () => run(() => Navigator.push(context, MaterialPageRoute(builder: (_) => WarmupPlayerScreen(warmup: warmupForSport('run'))))),
              ),
              if (description.isNotEmpty) Text(description, style: AppTheme.bodyLarge),
              // Los ejercicios del día, todos y aquí mismo.
              if (routines.isNotEmpty) ...[
                const SizedBox(height: 12),
                if (drillsWords(routines).isNotEmpty) Text(drillsWords(routines).toUpperCase(), style: AppTheme.labelLarge),
                DayExercises(
                  routines: routines,
                  onOpen: (id) => run(() => Navigator.push(context, MaterialPageRoute(builder: (_) => RunWorkoutDetailScreen(workoutId: id)))),
                ),
              ],
            ],
            if (gym.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(children: [
                Icon(Icons.fitness_center, size: 18, color: AppTheme.secondary),
                const SizedBox(width: 8),
                Expanded(child: Text('Además, gimnasio: $gym', style: AppTheme.bodyMedium)),
              ]),
            ],
            if (s['custom'] == true) ...[
              const SizedBox(height: 12),
              Text('✏️ Tu coach ajustó esta sesión para ti.', style: AppTheme.bodySmall),
            ],
            const SizedBox(height: 20),
            if (onComments != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.comment_outlined),
                title: const Text('Comentar con tu coach'),
                onTap: () => run(() => onComments(date, '${_weekdayLong[day.weekday - 1].substring(0, 3)} ${fmtDay(date)} · $title')),
              ),
            if (onEdit != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.edit_note),
                title: const Text('Editar esta sesión'),
                subtitle: const Text('Tipo, km, detalle o día'),
                onTap: () => run(() => onEdit(s)),
              ),
            if (canChange)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(changePending ? Icons.hourglass_top : Icons.swap_horiz),
                title: Text(changePending ? 'Cambio pedido: verlo o retirarlo' : 'Pedir un cambio a tu coach'),
                onTap: () => run(() => onRequestChange(s)),
              ),
            if (canToggle) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: done
                    ? OutlinedButton.icon(onPressed: () => run(() => onToggle(s)), icon: const Icon(Icons.undo), label: const Text('Marcar como no hecha'))
                    : ElevatedButton.icon(onPressed: () => run(() => onToggle(s)), icon: const Icon(Icons.check), label: const Text('Marcar como hecha')),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(onPressed: editKm, icon: const Icon(Icons.edit), label: Text(done ? 'Corregir km hechos' : 'Hice otra distancia')),
              ),
            ],
          ]),
        ),
      );
    },
  );
}
