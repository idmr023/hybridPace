import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/theme.dart';
import '../models/app_features.dart';
import '../models/user.dart';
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
import '../widgets/summit_hero.dart';
import '../widgets/today_card.dart';
import '../widgets/ui_kit.dart';
import '../services/app_places.dart';
import 'main_shell.dart';
import 'menu_screen.dart';
import 'panel/coach_panel_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// «Hoy»: la montaña de portada y, enseguida, lo que te hace subirla: qué toca
/// entrenar hoy. Debajo, tus atletas (si eres coach), tu club y lo que más usas;
/// lo demás está en Menú. Ver docs/INICIO.md.
class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _challengesKey = GlobalKey<HomeChallengesState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SummitLive.instance.loadRivals();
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
                SliverToBoxAdapter(child: SummitHero(header: (_, ink) => _buildHeader(user, ink))),
                // A un toque, siempre: qué toca entrenar hoy.
                const SliverToBoxAdapter(child: TodayCard()),
                if (user?.isCoach ?? false) SliverToBoxAdapter(child: Appear(index: 1, child: _coachRow())),
                // Modo club: lo del team, enseguida.
                if (user?.club != null) SliverToBoxAdapter(child: Appear(index: 1, child: ClubHomeCard(club: user!.club!))),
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

  /// Quien entrena a otros: su panel, sin buscarlo en el Menú.
  Widget _coachRow() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: RowGroup(children: [
          NavRow(
            key: const ValueKey('home-coach'),
            icon: Icons.assignment_ind_outlined,
            title: 'Mis atletas',
            subtitle: 'Sus planes, su carga y qué cumplieron',
            onTap: () => pushScreen(context, const CoachHomeScreen()),
          ),
        ]),
      );

  Widget _buildHeader(User? user, Color ink) {
    const days = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
    const months = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
    final now = DateTime.now();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Hola, ${user?.displayName ?? 'atleta'}', style: AppTheme.headlineLarge.copyWith(color: ink), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${days[now.weekday - 1]} ${now.day} de ${months[now.month - 1]}', style: AppTheme.bodyMedium.copyWith(color: ink)),
          ]),
        ),
        Semantics(
          button: true,
          label: 'Mi cuenta',
          child: InkResponse(
            onTap: () {
              MainShellScope.of(context)?.goToTab(MainShell.tabProfile);
              MenuScreen.open.value = PlaceGroup.account;
            },
            child: Padding(padding: const EdgeInsets.all(4), child: DecoratedBox(
              // El avatar es traslúcido: un fondo lo separa del cielo.
              decoration: BoxDecoration(shape: BoxShape.circle, color: AppTheme.surface),
              child: PlayerAvatar(radius: 22, avatarType: user?.avatar ?? 'runner', displayName: null),
            )),
          ),
        ),
      ]),
    );
  }
}
