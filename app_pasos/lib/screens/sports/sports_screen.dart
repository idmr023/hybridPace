import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../data/warmups.dart';
import '../../providers/auth_provider.dart';
import '../../services/sport_choice.dart';
import '../../utils/run_workout_format.dart';
import '../../widgets/today_plan_card.dart';
import '../../widgets/ui_kit.dart';
import '../../widgets/weather_card.dart';
import '../gym/warmup_player_screen.dart';
import '../run_features/clubs_screen.dart';
import '../run_features/plan_screen.dart';
import '../run_features/safety_screen.dart';
import '../run_features/segments_screen.dart';
import '../run_features/shoes_screen.dart';
import '../run_features/social_runs_screen.dart';
import '../training/gpx_upload_screen.dart';
import '../training/training_hub_screen.dart';
import '../training/training_log_screen.dart';

const sportIcons = {'run': Icons.directions_run, 'trail': Icons.terrain, 'ride': Icons.directions_bike, 'swim': Icons.pool};

/// Fila de chips para elegir deporte (compartida con En vivo).
class SportChips extends StatelessWidget {
  final List<String> sports;
  const SportChips({super.key, required this.sports});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: SportChoice.instance,
      builder: (context, sport, _) {
        if (sports.isNotEmpty && !sports.contains(sport)) {
          // Se apagó el deporte elegido (o no aplica aquí): pasa al primero.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!sports.contains(SportChoice.instance.value)) SportChoice.instance.set(sports.first);
          });
        }
        if (sports.length < 2) return const SizedBox.shrink();
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(children: [
            for (final id in sports)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  key: ValueKey('sport-$id'),
                  avatar: Icon(sportIcons[id], size: 16),
                  label: Text(runWorkoutSports[id] ?? id),
                  selected: sport == id,
                  onSelected: (_) => SportChoice.instance.set(id),
                ),
              ),
          ]),
        );
      },
    );
  }
}

/// Pestaña Deportes: clima, plan de hoy, correr con otros y entrenar. Lo de
/// grabar en vivo está en su propia pestaña (En vivo, junto a Gimnasio) y subir
/// una actividad va en el botón de abajo a la derecha.
class SportsScreen extends StatefulWidget {
  const SportsScreen({super.key});

  @override
  State<SportsScreen> createState() => _SportsScreenState();
}

class _SportsScreenState extends State<SportsScreen> {
  @override
  void initState() {
    super.initState();
    SportChoice.instance.load();
  }

  void _openUpload(String sport) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(4))),
      builder: (sheet) {
        void go(Widget screen) {
          Navigator.pop(sheet);
          pushScreen(context, screen);
        }

        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 8),
            ListTile(
              key: const ValueKey('uploadGpx'),
              leading: Icon(Icons.upload_file, color: AppTheme.primary),
              title: const Text('Subir archivo .gpx o .fit'),
              subtitle: const Text('De tu reloj, Strava, Garmin o Coros'),
              onTap: () => go(GpxUploadScreen(sport: sport)),
            ),
            ListTile(
              key: const ValueKey('uploadManual'),
              leading: const Icon(Icons.edit_note, color: AppTheme.secondary),
              title: const Text('Registrar a mano'),
              subtitle: const Text('Tiempo, distancia y sensación'),
              onTap: () => go(TrainingLogScreen(sport: sport)),
            ),
            const SizedBox(height: 8),
          ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sports = SportChoice.enabled(context.watch<AuthProvider>().user);
    return ValueListenableBuilder<String>(
      valueListenable: SportChoice.instance,
      builder: (context, sport, _) {
        final running = sport == 'run' || sport == 'trail';
        final swim = sport == 'swim';
        final warmup = warmupForSport(sport);
        return Scaffold(
          backgroundColor: AppTheme.background,
          floatingActionButton: FloatingActionButton(
            key: const ValueKey('uploadActivityFab'),
            tooltip: 'Subir actividad',
            onPressed: () => _openUpload(sport),
            child: const Icon(Icons.upload),
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              const PageHeader(title: 'Deportes', subtitle: 'Correr, trail, bici y natación'),
              SportChips(sports: sports),
              if (!swim) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: WeatherCard()),
              if (running) const TodayPlanCard(),
              const SectionLabel('Entrenar'),
              RowGroup(children: [
                if (running)
                  NavRow(
                    icon: Icons.event_note_outlined,
                    title: 'Plan de carrera',
                    subtitle: '5K a maratón: toca un día para ver qué toca',
                    onTap: () => pushScreen(context, const PlanScreen()),
                  ),
                NavRow(
                  icon: Icons.monitor_heart_outlined,
                  title: 'Entrenamiento',
                  subtitle: 'Carga, ritmos y todas tus sesiones (Strava incluido)',
                  onTap: () => pushScreen(context, const TrainingHubScreen()),
                ),
                NavRow(
                  icon: Icons.self_improvement,
                  title: 'Calentamiento',
                  subtitle: '${warmup.title} · ~${warmup.minutes} min',
                  onTap: () => pushScreen(context, WarmupPlayerScreen(warmup: warmup)),
                ),
                if (!swim)
                  NavRow(
                    icon: Icons.terrain_outlined,
                    title: 'Segmentos',
                    subtitle: 'Rey de la montaña',
                    onTap: () => pushScreen(context, const SegmentsScreen()),
                  ),
                if (running)
                  NavRow(
                    icon: Icons.do_not_step,
                    title: 'Zapatillas',
                    subtitle: 'Km y cuándo cambiarlas',
                    onTap: () => pushScreen(context, const ShoesScreen()),
                  ),
                if (!swim)
                  NavRow(
                    icon: Icons.health_and_safety_outlined,
                    title: 'Seguridad SOS',
                    subtitle: 'Contactos y detección de caídas',
                    onTap: () => pushScreen(context, const SafetyScreen()),
                  ),
              ]),
              if (running) ...[
                const SectionLabel('Correr con otros'),
                RowGroup(children: [
                  NavRow(
                    icon: Icons.near_me_outlined,
                    title: 'Social runs cerca de ti',
                    subtitle: 'Salidas grupales y carreras',
                    onTap: () => pushScreen(context, const SocialRunsScreen()),
                  ),
                  NavRow(
                    icon: Icons.groups_outlined,
                    title: 'Clubes',
                    subtitle: 'Ranking, salidas y retos solidarios',
                    onTap: () => pushScreen(context, const ClubsScreen()),
                  ),
                ]),
              ],
            ],
          ),
        );
      },
    );
  }
}
