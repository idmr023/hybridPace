import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/theme.dart';
import '../models/app_features.dart';
import '../providers/auth_provider.dart';
import '../providers/challenge_provider.dart';
import '../providers/route_provider.dart';
import '../providers/step_provider.dart';
import '../providers/xp_provider.dart';
import '../services/summit_live.dart';
import '../services/today_live.dart';
import '../widgets/club_home_card.dart';
import '../widgets/home_challenges.dart';
import '../widgets/home_places.dart';
import '../widgets/motion.dart';
import '../widgets/player_avatar.dart';
import '../widgets/summit_home_card.dart';
import '../widgets/theme_scene.dart';
import '../widgets/today_card.dart';
import '../services/app_places.dart';
import 'main_shell.dart';
import 'menu_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// «Hoy» tiene un solo trabajo: decirte qué toca y dejarte empezar. Debajo, tu
/// club, la expedición y lo que más usas; lo demás está en Menú. Ver
/// docs/INICIO.md.
class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _challengesKey = GlobalKey<HomeChallengesState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Al volver a la app (después de correr, o al día siguiente) lo de hoy se
  /// pone al día.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && context.read<AuthProvider>().token != null) {
      TodayLive.instance.refresh();
      SummitLive.instance.refresh();
    }
  }

  void _refreshData() {
    _challengesKey.currentState?.reload();
    TodayLive.instance.refresh();
    SummitLive.instance.refresh();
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
                // Lo primero: qué toca hoy.
                const SliverToBoxAdapter(child: TodayCard()),
                // Modo club: lo del team, enseguida.
                if (user?.club != null) SliverToBoxAdapter(child: Appear(index: 1, child: ClubHomeCard(club: user!.club!))),
                const SliverToBoxAdapter(child: Appear(index: 2, child: SummitHomeCard())),
                if (friends) SliverToBoxAdapter(child: HomeChallenges(key: _challengesKey)),
                const SliverToBoxAdapter(child: Appear(index: 3, child: HomePlaces())),
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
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
      // Con paisaje, el saludo va en el cielo y las montañas asoman debajo.
      padding: EdgeInsets.fromLTRB(20, 20, 16, scene ? 64 : 4),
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
          Semantics(
            button: true,
            label: 'Mi cuenta',
            child: InkResponse(
              onTap: () {
                MainShellScope.of(context)?.goToTab(MainShell.tabProfile);
                MenuScreen.open.value = PlaceGroup.account;
              },
              child: Padding(padding: const EdgeInsets.all(4), child: PlayerAvatar(radius: 22, avatarType: user?.avatar ?? 'runner', displayName: null)),
            ),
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
