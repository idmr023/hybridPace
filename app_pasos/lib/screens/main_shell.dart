import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/breakpoints.dart';
import '../config/theme.dart';
import '../models/app_features.dart';
import '../models/user.dart';
import '../widgets/desktop_side_nav.dart';
import '../widgets/coach_fab.dart';
import '../widgets/main_nav_bar.dart';
import '../widgets/quick_add_sheet.dart';
import '../providers/auth_provider.dart';
import '../providers/challenge_provider.dart';
import '../providers/step_provider.dart';
import '../providers/xp_provider.dart';
import '../providers/gym_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/route_provider.dart';
import '../providers/tracking_provider.dart';
import 'menu_screen.dart';
import 'home_screen.dart';
import 'gym/gym_screen.dart';
import 'gym/workout_screen.dart';
import '../services/workout_draft.dart';
import 'chat/chat_screen.dart';
import 'tracking/live_hub_screen.dart';
import 'sports/sports_screen.dart';
import '../services/sport_choice.dart';
import 'coach/weekly_checkin_screen.dart';
import 'panel/club_panel_screen.dart';
import 'panel/coach_panel_screen.dart';
import 'tracking/run_compare_screen.dart';
import '../services/app_places.dart';
import '../services/coach_reminders.dart';
import '../services/workout_alerts.dart';
import '../services/outing_reminders.dart';
import '../services/summit_live.dart';
import '../services/today_live.dart';
import 'summit/summit_screen.dart';
import 'run_features/outings/outing_detail_screen.dart';

class MainShell extends StatefulWidget {
  /// Pestaña inicial (p. ej. [tabCoachPanel] al entrar por "Soy coach").
  final int initialTab;
  const MainShell({super.key, this.initialTab = 0});

  /// Pide una pestaña desde una pantalla de encima, que está fuera de
  /// [MainShellScope]: después hay que cerrar esa pantalla.
  static final request = ValueNotifier<int?>(null);

  static const tabHome = 0;
  static const tabRun = 1;
  static const tabGym = 2;
  static const tabCoach = 3;
  static const tabProfile = 4;

  /// Solo en el layout de escritorio (Panel): gestión de clubes a dos
  /// columnas. En móvil los clubes están en Menú → Mi gente.
  static const tabClubs = 5;

  /// Solo en escritorio: comparar carreras (en móvil se abre desde el
  /// detalle de una carrera).
  static const tabAnalysis = 6;

  /// Solo en escritorio: panel del coach (grupos que dirijo, carga y
  /// cumplimiento de cada atleta). En móvil se abre desde el club.
  static const tabCoachPanel = 7;

  /// En vivo: grabar y seguir salidas con GPS y "Mis carreras en vivo" (antes
  /// dentro de Deportes). Índice al final para no mover los demás.
  static const tabLive = 8;

  /// Las que viven dentro de «Entrenar», en orden.
  static const train = [tabRun, tabGym, tabLive];

  /// Pantallas que usa la cuenta: Deportes y Gimnasio solo si los tiene
  /// activados (Menú → Mi cuenta → Funciones de la app); las del Panel, solo en
  /// escritorio. En el celular, [train] va junto en un botón de la barra. Los
  /// índices no cambian: una oculta se puede seguir abriendo por código (p. ej.
  /// al recuperar un entrenamiento a medias).
  static List<int> visibleTabs(User? user, {required bool wide}) => [
        MainShell.tabHome,
        if (user?.usesSports ?? true) MainShell.tabRun,
        if (user?.uses(AppFeature.gym) ?? true) MainShell.tabGym,
        if (SportChoice.live(user).isNotEmpty) MainShell.tabLive,
        // El coach no es pestaña: es el botón flotante (CoachFab).
        MainShell.tabProfile,
        if (wide) ...[MainShell.tabClubs, MainShell.tabAnalysis, MainShell.tabCoachPanel],
      ];

  /// ¿La pantalla de entrenar pone su título? En el celular ya lo dice el
  /// selector de arriba.
  static bool showsTrainTitle(BuildContext context) =>
      Breakpoints.isWide(context) || visibleTabs(context.watch<AuthProvider?>()?.user, wide: false).where(train.contains).length < 2;

  @override
  State<MainShell> createState() => _MainShellState();
}

class MainShellScope extends InheritedWidget {
  final void Function(int) goToTab;

  const MainShellScope({
    super.key,
    required this.goToTab,
    required super.child,
  });

  static MainShellScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MainShellScope>();

  @override
  bool updateShouldNotify(MainShellScope oldWidget) =>
      goToTab != oldWidget.goToTab;
}

class _MainShellState extends State<MainShell>
    with SingleTickerProviderStateMixin {
  late int _currentIndex = widget.initialTab;

  // Al cambiar de tab, la nueva entra desde su lado de la barra. Se anima el
  // IndexedStack completo (no reconstruye hijos) para conservar cada tab.
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );

  /// De qué lado entra: 1 = desde la derecha.
  double _side = 1;

  /// Orden de izquierda a derecha, para saber el lado.
  static const _order = [MainShell.tabHome, MainShell.tabRun, MainShell.tabGym, MainShell.tabLive, MainShell.tabCoach, MainShell.tabProfile, MainShell.tabClubs, MainShell.tabAnalysis, MainShell.tabCoachPanel];

  /// Última pantalla de «Entrenar» que usó, para volver a ella.
  int? _lastTrain;
  static const _trainKey = 'last_train_tab';

  // Tabs ya abiertos al menos una vez. Antes el IndexedStack construía los
  // 5 tabs al iniciar y cada uno pedía sus datos a la vez (~13 peticiones
  // simultáneas a un Render gratis con muy poca CPU): todo se sentía lento.
  // Ahora cada tab se construye al visitarlo y luego conserva su estado.
  late final Set<int> _visited = {0, widget.initialTab};

  void _goToTab(int index) {
    // «Ir al coach» abre su pestañita, sin salir de donde estás.
    if (index == MainShell.tabCoach) {
      _openCoach();
      return;
    }
    // El Menú siempre abre con sus cuatro grupos.
    if (index == MainShell.tabProfile) MenuScreen.open.value = null;
    if (index == _currentIndex) return;
    _side = _order.indexOf(index) > _order.indexOf(_currentIndex) ? 1 : -1;
    setState(() {
      _currentIndex = index;
      _visited.add(index);
      if (MainShell.train.contains(index)) _lastTrain = index;
    });
    if (MainShell.train.contains(index)) SharedPreferences.getInstance().then((p) => p.setInt(_trainKey, index)).ignore();
    if (!MediaQuery.disableAnimationsOf(context)) _fade.forward(from: 0);
    // Al volver a Inicio (después de correr o del gimnasio), lo de hoy al día.
    if (index == MainShell.tabHome) TodayLive.instance.refresh();
  }

  /// «Anotar»: elige qué y lleva justo ahí.
  Future<void> _openAdd() async {
    final user = context.read<AuthProvider>().user;
    final messenger = ScaffoldMessenger.of(context);
    final id = await showQuickAdd(context, user);
    if (id == null || !mounted) return;
    if (id == 'water') return addWater(messenger);
    if (id == 'coach') return _openCoach();
    if (id == 'gym') return _goToTab(MainShell.tabGym);
    await AppPlaces.byId(id).open(context);
    TodayLive.instance.refresh();
    SummitLive.instance.refresh();
  }

  /// Botón «atrás» del celular: cierra el grupo del Menú y, si no, vuelve a Hoy.
  void _back() {
    if (_currentIndex == MainShell.tabProfile && MenuScreen.open.value != null) {
      MenuScreen.open.value = null;
    } else {
      _goToTab(MainShell.tabHome);
    }
  }

  bool _coachOpen = false;

  Future<void> _openCoach() async {
    if (_coachOpen) return;
    _coachOpen = true;
    await showCoachSheet(
      context,
      wrap: (ctx, child) => MainShellScope(
        goToTab: (t) {
          if (t == MainShell.tabCoach) return; // ya está en el coach
          Navigator.pop(ctx);
          _goToTab(t);
        },
        child: child,
      ),
    );
    _coachOpen = false;
    TodayLive.instance.refresh(); // pudo contarle cómo le fue
  }

  /// El contenido de las pestañas con el botón del coach a la derecha, por
  /// encima del botón flotante de cada pantalla (que queda a 16 px del borde).
  Widget _withCoach(Widget child) {
    final keyboard = MediaQuery.of(context).viewInsets.bottom > 0;
    return Stack(children: [
      Positioned.fill(child: child),
      if (!keyboard && context.watch<AuthProvider>().user != null)
        // En Hoy y en el Menú no hay otro botón flotante: va abajo del todo.
        AnimatedPositioned(
          duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 300),
          curve: Curves.easeOutCubic,
          right: 12,
          bottom: _currentIndex == MainShell.tabHome || _currentIndex == MainShell.tabProfile ? 12 : 88,
          child: CoachFab(onTap: _openCoach),
        ),
    ]);
  }

  @override
  void dispose() {
    MainShell.request.removeListener(_onRequest);
    CoachReminders.instance.tapped.removeListener(_onReminderTap);
    _fade.dispose();
    super.dispose();
  }

  // Esta lista va por índice (MainShell.tab*).
  final List<Widget> _screens = const [
    HomeScreen(),
    SportsScreen(),
    GymScreen(),
    ChatScreen(),
    MenuScreen(),
    ClubPanelScreen(),
    RunCompareScreen(embedded: true),
    CoachHomeScreen(embedded: true),
    LiveHubScreen(),
  ];

  /// Pestañas que se ven a pantalla completa en escritorio (las demás están
  /// diseñadas para móvil y se centran con un ancho máximo).
  static const Set<int> _fullWidthTabs = {MainShell.tabClubs, MainShell.tabAnalysis, MainShell.tabCoachPanel};

  static const List<SideNavItem> _sideNavItems = [
    SideNavItem(icon: Icons.home_outlined, selectedIcon: Icons.home, label: 'Hoy'),
    SideNavItem(icon: Icons.directions_run_outlined, selectedIcon: Icons.directions_run, label: 'Deportes'),
    SideNavItem(icon: Icons.fitness_center_outlined, selectedIcon: Icons.fitness_center, label: 'Gimnasio'),
    SideNavItem(icon: Icons.chat_bubble_outline, selectedIcon: Icons.chat_bubble, label: 'Coach'),
    SideNavItem(icon: Icons.grid_view_outlined, selectedIcon: Icons.grid_view_rounded, label: 'Menú'),
    SideNavItem(icon: Icons.groups_outlined, selectedIcon: Icons.groups, label: 'Clubes', section: 'Panel'),
    SideNavItem(icon: Icons.insights_outlined, selectedIcon: Icons.insights, label: 'Comparar carreras'),
    SideNavItem(icon: Icons.assignment_ind_outlined, selectedIcon: Icons.assignment_ind, label: 'Panel del coach'),
    SideNavItem(icon: Icons.sensors_outlined, selectedIcon: Icons.sensors, label: 'En vivo'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initProviders();
      _onReminderTap(); // la app pudo abrirse desde una notificación
      _resumeWorkout();
    });
    SharedPreferences.getInstance().then((p) => _lastTrain ??= p.getInt(_trainKey)).ignore();
    CoachReminders.instance.tapped.addListener(_onReminderTap);
    MainShell.request.addListener(_onRequest);
  }

  void _onRequest() {
    final tab = MainShell.request.value;
    if (tab == null || !mounted) return;
    MainShell.request.value = null;
    _goToTab(tab);
  }

  /// Tocar un recordatorio del coach: su pestañita (donde pregunta "¿cómo te
  /// fue?") o el check-in del domingo. Uno de salida abre su detalle.
  void _onReminderTap() {
    final payload = CoachReminders.instance.tapped.value;
    if (payload == null || !mounted) return;
    CoachReminders.instance.tapped.value = null;
    if (payload == WorkoutAlerts.payload) {
      // Aviso del descanso: volver al entrenamiento (si Android lo cerró, se reabre).
      _resumeWorkout();
      return;
    }
    if (payload.startsWith('outing:')) {
      // 'outing:<clubId>:<outingId>' → detalle de la salida (para marcar "Llegué").
      final parts = payload.split(':');
      if (parts.length == 3) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => OutingDetailScreen(clubId: parts[1], outingId: parts[2])));
      }
      return;
    }
    if (payload == SummitLive.payload) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SummitScreen()));
      return;
    }
    _goToTab(MainShell.tabHome);
    if (payload == 'weekly') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeeklyCheckinScreen()));
    } else {
      _openCoach();
    }
  }

  /// Entrenamiento de gimnasio que quedó a medias (Android cerró la app en
  /// segundo plano): se reabre donde estaba, con sus series y su reloj.
  Future<void> _resumeWorkout() async {
    if (context.read<AuthProvider>().token == null || WorkoutScreen.isOpen) return;
    // Si Android cerró la app, pudo quedar la cuenta atrás en la barra.
    WorkoutAlerts.cancel();
    final draft = await WorkoutDraftStore.load();
    if (draft == null || !mounted || WorkoutScreen.isOpen) return;
    final screen = WorkoutScreen.fromDraft(draft);
    if (screen == null) {
      WorkoutDraftStore.clear();
      return;
    }
    _goToTab(MainShell.tabGym);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Recuperamos tu entrenamiento sin terminar')),
    );
  }

  void _initProviders() {
    final auth = context.read<AuthProvider>();
    if (auth.token == null) return;

    final token = auth.token!;
    context.read<ChallengeProvider>().setToken(token);
    context.read<ChallengeProvider>().loadChallenges();
    context.read<StepProvider>().setToken(token);
    context.read<StepProvider>().loadTodaySteps();
    context.read<XpProvider>().setToken(token);
    context.read<XpProvider>().loadXp();
    context.read<GymProvider>().setToken(token);
    context.read<ChatProvider>().setToken(token);
    context.read<ChatProvider>().loadHistory();
    context.read<RouteProvider>().setToken(token);
    // Puntos de carreras que quedaron guardados en el celular (antes se
    // subían al construir la pestaña Tracking, que ahora es diferida).
    context.read<TrackingProvider>().uploadSavedLocations();
    // Avisos de las salidas grupales a las que dije "voy" (solo móvil).
    OutingReminders.instance.sync();
    // Lo de hoy, para la tarjeta de Inicio.
    TodayLive.instance.refresh();
    // La montaña: avance en Inicio y aviso antes de que el avatar baje.
    SummitLive.instance.refresh();
    // La cuenta pudo cambiar en otro aparato (tema, club principal).
    auth.refreshProfile().then((_) {
      AppTheme.apply(theme: auth.user?.theme, clubAccent: auth.user?.club?.accent);
    });
  }

  static const _trainOptions = <int, (Key, IconData, String)>{
    MainShell.tabRun: (ValueKey('bottomNavSports'), Icons.directions_run, 'Deportes'),
    MainShell.tabGym: (ValueKey('trainGym'), Icons.fitness_center, 'Gimnasio'),
    MainShell.tabLive: (ValueKey('bottomNavTracking'), Icons.sensors, 'En vivo'),
  };

  Widget _tabStack({required bool wide}) {
    return AnimatedBuilder(
      animation: _fade,
      builder: (context, child) {
        final v = Curves.easeOutCubic.transform(_fade.value);
        return Opacity(opacity: v.clamp(0.0, 1.0), child: FractionalTranslation(translation: Offset(0.07 * _side * (1 - v), 0), child: child));
      },
      child: IndexedStack(
        index: _currentIndex,
        children: [
          for (var i = 0; i < _screens.length; i++)
            if (!_visited.contains(i))
              const SizedBox.shrink()
            else if (wide && !_fullWidthTabs.contains(i))
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: Breakpoints.content),
                  child: _screens[i],
                ),
              )
            else
              _screens[i],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = Breakpoints.isWide(context);
    // Si la ventana se achica estando en una pestaña solo de escritorio,
    // volvemos a Perfil (donde viven los clubes en móvil).
    if (!wide && _fullWidthTabs.contains(_currentIndex)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _goToTab(MainShell.tabProfile);
      });
    }
    final tabs = MainShell.visibleTabs(context.watch<AuthProvider>().user, wide: wide);
    return PopScope(
      canPop: _currentIndex == MainShell.tabHome,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: MainShellScope(
        goToTab: _goToTab,
        child: wide ? _buildWide(tabs) : _buildNarrow(tabs),
      ),
    );
  }

  /// Escritorio / Panel: menú lateral + contenido.
  Widget _buildWide(List<int> tabs) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Row(
          children: [
            DesktopSideNav(
              items: [for (final t in tabs) _sideNavItems[t]],
              selectedIndex: tabs.indexOf(_currentIndex),
              onSelected: (i) => _goToTab(tabs[i]),
            ),
            Expanded(child: _withCoach(_tabStack(wide: true))),
          ],
        ),
      ),
    );
  }

  /// Celular: Hoy, Entrenar, Anotar y Menú. Entrenar junta Deportes, Gimnasio y
  /// En vivo, con un selector arriba (si la cuenta usa más de una).
  Widget _buildNarrow(List<int> tabs) {
    final train = [for (final t in MainShell.train) if (tabs.contains(t)) t];
    final training = MainShell.train.contains(_currentIndex);
    final current = train.indexOf(_currentIndex);
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(children: [
          if (training && train.length > 1 && current >= 0)
            SlideSwitch(options: [for (final t in train) _trainOptions[t]!], selected: current, onSelected: (i) => _goToTab(train[i])),
          Expanded(key: const ValueKey('tabs'), child: _withCoach(_tabStack(wide: false))),
        ]),
      ),
      bottomNavigationBar: MainNavBar(
        // Una pantalla oculta (abierta por código) marca Hoy.
        selected: switch (_currentIndex) {
          MainShell.tabProfile => train.isEmpty ? 2 : 3,
          _ when training && train.isNotEmpty => 1,
          _ => 0,
        },
        items: [
          NavItem(key: const ValueKey('nav-today'), icon: Icons.home_outlined, selectedIcon: Icons.home, label: 'Hoy', onTap: () => _goToTab(MainShell.tabHome)),
          if (train.isNotEmpty)
            NavItem(
              key: const ValueKey('nav-train'),
              icon: Icons.directions_run_outlined,
              selectedIcon: Icons.directions_run,
              label: 'Entrenar',
              onTap: () {
                if (!training) _goToTab(train.contains(_lastTrain) ? _lastTrain! : train.first);
              },
            ),
          NavItem(key: const ValueKey('nav-add'), icon: Icons.add, selectedIcon: Icons.add, label: 'Anotar', action: true, onTap: _openAdd),
          NavItem(key: const ValueKey('nav-menu'), icon: Icons.grid_view_outlined, selectedIcon: Icons.grid_view_rounded, label: 'Menú', onTap: () => _goToTab(MainShell.tabProfile)),
        ],
      ),
    );
  }
}
