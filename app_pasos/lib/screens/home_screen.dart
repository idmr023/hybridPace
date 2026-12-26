import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/theme.dart';
import '../models/app_features.dart';
import '../providers/auth_provider.dart';
import '../providers/challenge_provider.dart';
import '../providers/route_provider.dart';
import '../providers/step_provider.dart';
import '../providers/xp_provider.dart';
import '../services/sport_choice.dart';
import '../widgets/animated_counter.dart';
import '../widgets/auto_steps_card.dart';
import '../widgets/club_home_card.dart';
import '../widgets/coach_companion_card.dart';
import '../widgets/home_challenges.dart';
import '../widgets/home_shortcuts.dart';
import '../widgets/player_avatar.dart';
import 'main_shell.dart';
import 'rewind/rewind_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Inicio: solo lo que la cuenta usa (Perfil → Funciones de la app). Quien
/// solo hace gimnasio no ve pasos, portadas de rutas ni social runs.
class _HomeScreenState extends State<HomeScreen> {
  final _coachKey = GlobalKey<CoachCompanionCardState>();
  final _challengesKey = GlobalKey<HomeChallengesState>();

  void _refreshData() {
    _coachKey.currentState?.reload();
    _challengesKey.currentState?.reload();
    final auth = context.read<AuthProvider>();
    if (auth.token == null) return;

    final token = auth.token!;
    context.read<ChallengeProvider>().setToken(token);
    context.read<ChallengeProvider>().loadChallenges();
    context.read<ChallengeProvider>().loadFinishedChallenges();
    context.read<StepProvider>().setToken(token);
    context.read<StepProvider>().loadTodaySteps();
    context.read<XpProvider>().setToken(token);
    context.read<XpProvider>().loadXp();
    context.read<RouteProvider>().setToken(token);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final stepProv = context.watch<StepProvider>();
    final user = auth.user;
    // «Retos entre amigos» (id steps): retos, amigos y el conteo de pasos.
    final friends = user?.uses(AppFeature.steps) ?? true;
    final runs = (user?.uses(AppFeature.run) ?? true) || (user?.uses(AppFeature.trail) ?? true);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(color: AppTheme.background),
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async => _refreshData(),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _buildHeader(user)),
                // Diciembre y enero: «Tu Rewind» del año (solo si hubo actividad).
                const SliverToBoxAdapter(child: RewindEntry()),
                // Modo club: lo del team va primero.
                if (user?.club != null) SliverToBoxAdapter(child: ClubHomeCard(club: user!.club!)),
                SliverToBoxAdapter(child: CoachCompanionCard(key: _coachKey)),
                SliverToBoxAdapter(
                  child: HomeShortcuts(
                    // «Salir a correr» abre En vivo: solo si hay un deporte con GPS.
                    showSports: SportChoice.live(user).isNotEmpty,
                    showSocialRuns: runs,
                    showCovers: runs,
                  ),
                ),
                if (friends) ...[
                  SliverToBoxAdapter(child: _buildTodaySteps(stepProv.todaySteps)),
                  const SliverToBoxAdapter(child: AutoStepsCard()),
                  SliverToBoxAdapter(child: HomeChallenges(key: _challengesKey)),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(user) {
    const days = ['LUNES', 'MARTES', 'MIÉRCOLES', 'JUEVES', 'VIERNES', 'SÁBADO', 'DOMINGO'];
    const months = ['ENE', 'FEB', 'MAR', 'ABR', 'MAY', 'JUN', 'JUL', 'AGO', 'SEP', 'OCT', 'NOV', 'DIC'];
    final now = DateTime.now();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 16, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${days[now.weekday - 1]} ${now.day} ${months[now.month - 1]}', style: AppTheme.labelLarge),
                const SizedBox(height: 4),
                Text('Hola, ${user?.displayName ?? 'atleta'}', style: AppTheme.displayMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          GestureDetector(
            onTap: () => MainShellScope.of(context)?.goToTab(MainShell.tabProfile),
            child: PlayerAvatar(radius: 20, avatarType: user?.avatar ?? 'runner', displayName: null),
          ),
        ],
      ),
    );
  }

  Widget _buildTodaySteps(int steps) {
    return Container(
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
    );
  }
}
