import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/app_features.dart';

/// Un uso de la app que se activa o desactiva con un toque (alta de la
/// cuenta y Menú → Mi cuenta → Funciones de la app).
class FeatureTile extends StatelessWidget {
  final AppFeature feature;
  final bool selected;
  final ValueChanged<bool>? onChanged;

  const FeatureTile({super.key, required this.feature, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          key: ValueKey('feature-${feature.id}'),
          color: selected ? AppTheme.primary.withValues(alpha: 0.10) : AppTheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: AppTheme.corners,
            side: BorderSide(color: selected ? AppTheme.primary : AppTheme.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onChanged == null ? null : () => onChanged!(!selected),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(feature.icon, size: 22, color: selected ? AppTheme.primary : AppTheme.grey),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(feature.label, style: AppTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(feature.description, style: AppTheme.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    selected ? Icons.check_box : Icons.check_box_outline_blank,
                    size: 22,
                    color: selected ? AppTheme.primary : AppTheme.darkGrey,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
