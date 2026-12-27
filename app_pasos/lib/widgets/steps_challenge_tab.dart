import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../providers/challenge_provider.dart';
import '../providers/step_provider.dart';
import 'animated_counter.dart';
import 'auto_steps_card.dart';
import 'ui_kit.dart';
import '../screens/analytics_screen.dart';

/// Pestaña «Pasos» de Retos: los pasos de hoy, el contador automático y los
/// duelos de pasos con apuesta (antes estaban sueltos en Inicio).
class StepsChallengeTab extends StatefulWidget {
  const StepsChallengeTab({super.key});

  @override
  State<StepsChallengeTab> createState() => _StepsChallengeTabState();
}

class _StepsChallengeTabState extends State<StepsChallengeTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    final token = context.read<AuthProvider?>()?.token;
    if (token == null) return;
    final steps = context.read<StepProvider?>();
    final challenges = context.read<ChallengeProvider?>();
    steps?.setToken(token);
    challenges?.setToken(token);
    await Future.wait([
      if (steps != null) steps.loadTodaySteps(),
      if (challenges != null) challenges.loadChallenges(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final steps = context.watch<StepProvider?>()?.todaySteps ?? 0;
    final wagers = context.watch<ChallengeProvider?>()?.challenges ?? const [];
    final me = context.read<AuthProvider?>()?.user?.id;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Container(
            key: const ValueKey('steps-today'),
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.panel(),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('PASOS DE HOY', style: AppTheme.labelLarge),
                      const SizedBox(height: 8),
                      AnimatedCounter(value: steps, style: AppTheme.counterLarge),
                    ],
                  ),
                ),
                Text('registrados', style: AppTheme.bodySmall),
              ],
            ),
          ),
          if (context.read<StepProvider?>() != null && context.read<ChallengeProvider?>() != null) const AutoStepsCard(),
          RowGroup(children: [
            NavRow(
              icon: Icons.bar_chart,
              title: 'Tus pasos por semana y mes',
              subtitle: 'Estadísticas y tendencia',
              onTap: () => pushScreen(context, const AnalyticsScreen()),
            ),
          ]),
          SectionLabel(
            'Duelos con apuesta',
            trailing: TextButton.icon(
              onPressed: () => Navigator.pushNamed(context, '/challenge-join'),
              icon: const Icon(Icons.login, size: 18),
              label: const Text('Unirme'),
            ),
          ),
          RowGroup(children: [
            for (final w in wagers)
              NavRow(
                icon: Icons.directions_walk,
                iconColor: AppTheme.primary,
                title: '👟 ${w.code}',
                subtitle: () {
                  final other = w.creator?.id == me ? w.opponent : w.creator;
                  return other == null ? 'Esperando rival' : 'vs ${other.displayName}';
                }(),
                onTap: () => Navigator.pushNamed(context, '/challenge-room', arguments: w.id),
              ),
            NavRow(
              icon: Icons.add,
              title: 'Nuevo duelo de pasos',
              subtitle: 'Apuesta tus pasos contra un amigo',
              onTap: () => Navigator.pushNamed(context, '/challenge-create'),
            ),
          ]),
        ],
      ),
    );
  }
}
