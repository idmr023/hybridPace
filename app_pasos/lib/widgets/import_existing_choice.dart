import 'package:flutter/material.dart';
import '../config/theme.dart';

/// "Ya tienes algo con ese nombre": reemplazarlo o guardar una copia.
/// Al reemplazar se conserva la misma rutina (su historial y progresión).
class ImportExistingChoice extends StatelessWidget {
  final int count;
  final bool replace;
  final ValueChanged<bool> onChanged;
  /// Qué pasa si no se reemplaza ("se guarda como «(2)»", "se omite"…).
  final String keepLabel;

  const ImportExistingChoice({
    super.key,
    required this.count,
    required this.replace,
    required this.onChanged,
    this.keepLabel = 'Guardar copia',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.gold.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          count == 1 ? 'Ya tienes 1 con el mismo nombre' : 'Ya tienes $count con el mismo nombre',
          style: AppTheme.bodyMedium.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: [
            const ButtonSegment(value: true, icon: Icon(Icons.swap_horiz, size: 18), label: Text('Reemplazar')),
            ButtonSegment(value: false, icon: const Icon(Icons.copy_all, size: 18), label: Text(keepLabel)),
          ],
          selected: {replace},
          showSelectedIcon: false,
          onSelectionChanged: (s) => onChanged(s.first),
        ),
        const SizedBox(height: 6),
        Text(
          replace
              ? 'Se actualiza la que ya tienes: conserva su historial y tus pesos.'
              : 'La que ya tienes no cambia.',
          style: AppTheme.bodySmall,
        ),
      ]),
    );
  }
}
