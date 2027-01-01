import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/theme.dart';
import '../models/app_features.dart';
import '../providers/auth_provider.dart';
import '../providers/challenge_provider.dart';
import '../providers/route_provider.dart';
import '../providers/step_provider.dart';
import '../providers/xp_provider.dart';
import '../widgets/club_home_card.dart';
import '../widgets/home_challenges.dart';
import '../widgets/home_shortcuts.dart';
import '../widgets/player_avatar.dart';
import '../widgets/theme_scene.dart';
import 'main_shell.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Inicio: Plan de carrera (o Mi semana si no corre), Entrenamiento y Crear
/// afiches, más Retos si los usa (Perfil → Funciones de la app).
class _HomeScreenState extends State<HomeScreen> {
  final _challengesKey = GlobalKey<HomeChallengesState>();

  void _refreshData() {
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
    final user = auth.user;
    // «Retos entre amigos» (id steps): retos, amigos y el conteo de pasos.
    final friends = user?.uses(AppFeature.steps) ?? true;
    final runs = (user?.uses(AppFeature.run) ?? true) || (user?.uses(AppFeature.trail) ?? true);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(color: AppTheme.background),
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async => _refreshData(),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _buildHeader(user)),
                // Modo club: lo del team va primero.
                if (user?.club != null) SliverToBoxAdapter(child: ClubHomeCard(club: user!.club!)),
                // Lo principal. El coach está en el botón flotante de todas las
                // pestañas; el Rewind y los videos, en Crear afiches; los pasos,
                // en Retos → Pasos.
                SliverToBoxAdapter(
                  child: HomeShortcuts(showPlan: runs, showTraining: user?.usesSports ?? true),
                ),
                if (friends) SliverToBoxAdapter(child: HomeChallenges(key: _challengesKey)),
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
    final scene = AppTheme.palette.scene.isNotEmpty;
    final greeting = Padding(
      // Con paisaje, el saludo va en el cielo y los cerros asoman debajo.
      padding: EdgeInsets.fromLTRB(20, 20, 16, scene ? 84 : 4),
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
    if (!scene) return greeting;
    return Stack(children: [
      Positioned.fill(top: 40, child: ThemeScene(palette: AppTheme.palette)),
      greeting,
    ]);
  }
}
