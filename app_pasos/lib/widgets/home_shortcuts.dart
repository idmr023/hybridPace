import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../screens/posters/posters_screen.dart';
import '../screens/run_features/plan_screen.dart';
import '../screens/run_features/week_calendar_screen.dart';
import '../screens/summit/summit_screen.dart';
import '../screens/training/training_hub_screen.dart';
import '../services/summit_live.dart';
import 'ui_kit.dart';

/// Lo principal de Inicio: Plan de carrera, Entrenamiento y Crear afiches.
/// Quien no corre ve «Mi semana» en lugar del plan; sin deportes, no ve
/// Entrenamiento.
class HomeShortcuts extends StatelessWidget {
  /// Corre o hace trail: plan de carrera.
  final bool showPlan;

  /// Usa algún deporte (correr, trail, bici, natación): Entrenamiento.
  final bool showTraining;

  const HomeShortcuts({super.key, this.showPlan = true, this.showTraining = true});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        spacing: 8,
        children: [
          if (showPlan)
            _MainCard(
              key: const ValueKey('home-plan'),
              icon: Icons.event_note_outlined,
              title: 'Plan de carrera',
              subtitle: 'Lo que te toca cada día hasta tu carrera',
              onTap: () => pushScreen(context, const PlanScreen()),
            )
          else
            _MainCard(
              key: const ValueKey('home-week'),
              icon: Icons.calendar_today_outlined,
              title: 'Mi semana',
              subtitle: 'Tus entrenamientos en un calendario',
              onTap: () => pushScreen(context, const WeekCalendarScreen()),
            ),
          if (showTraining)
            _MainCard(
              key: const ValueKey('home-training'),
              icon: Icons.monitor_heart_outlined,
              title: 'Entrenamiento',
              subtitle: 'Lo que ya hiciste: carga, ritmos y sesiones',
              onTap: () => pushScreen(context, const TrainingHubScreen()),
            ),
          // Con el avance de esta semana en cuanto se conoce.
          ValueListenableBuilder(
            valueListenable: SummitLive.instance.state,
            builder: (context, summit, _) => _MainCard(
              key: const ValueKey('home-summit'),
              icon: Icons.terrain_outlined,
              title: 'La Cumbre',
              subtitle: summit == null ? 'El cerro de la semana: súbelo entrenando, con tus amigos' : summitProgressText(summit),
              progress: summit?.me?.frac,
              onTap: () => pushScreen(context, const SummitScreen()),
            ),
          ),
          _MainCard(
            key: const ValueKey('home-posters'),
            icon: Icons.auto_awesome_outlined,
            title: 'Crear afiches',
            subtitle: 'Portadas, dibujos de ruta y videos de tu mes o año',
            onTap: () => pushScreen(context, const PostersScreen()),
          ),
        ],
      ),
    );
  }
}

class _MainCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// 0..1: barra de avance bajo el texto.
  final double? progress;
  const _MainCard({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap, this.progress});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: AppTheme.corners, side: BorderSide(color: AppTheme.border)),
        child: InkWell(
          borderRadius: AppTheme.corners,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.15), borderRadius: AppTheme.corners),
                  child: Icon(icon, color: AppTheme.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(subtitle, style: AppTheme.bodySmall),
                      if (progress != null) ...[
                        const SizedBox(height: 8),
                        // El texto ya dice el avance: la barra no se lee aparte.
                        ExcludeSemantics(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                            child: LinearProgressIndicator(value: progress, minHeight: 5, backgroundColor: AppTheme.border, color: AppTheme.primary),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: AppTheme.darkGrey),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
