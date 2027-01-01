import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api.dart';
import '../models/app_features.dart';
import '../models/user.dart';
import '../screens/arena/arena_screen.dart';
import '../screens/body/body_screen.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/duels/duels_screen.dart';
import '../screens/features_screen.dart';
import '../screens/games/game_hub_screen.dart';
import '../screens/gym/exercise_library_screen.dart';
import '../screens/gym/warmup_player_screen.dart' show WarmupsScreen;
import '../screens/leagues/league_screen.dart';
import '../screens/main_shell.dart';
import '../screens/nutrition/nutrition_screen.dart';
import '../screens/posters/posters_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/run_features/clubs_screen.dart';
import '../screens/run_features/feed_screen.dart';
import '../screens/run_features/plan_screen.dart';
import '../screens/run_features/safety_screen.dart';
import '../screens/run_features/segments_screen.dart';
import '../screens/run_features/shoes_screen.dart';
import '../screens/run_features/social_runs_screen.dart';
import '../screens/run_features/week_calendar_screen.dart';
import '../screens/run_mode_screen.dart';
import '../screens/social/friends_screen.dart';
import '../screens/summit/summit_screen.dart';
import '../screens/theme_screen.dart';
import '../screens/training/gpx_upload_screen.dart';
import '../screens/training/training_hub_screen.dart';
import '../screens/training/training_log_screen.dart';
import '../screens/wallet/wallet_screen.dart';
import '../widgets/ui_kit.dart';
import 'sport_choice.dart';

/// Grupos del Menú, en orden.
enum PlaceGroup {
  train('Entrenar'),
  body('Mi cuerpo'),
  people('Mi gente'),
  play('Jugar y compartir'),
  account('Mi cuenta');

  const PlaceGroup(this.label);
  final String label;
}

/// Un lugar de la app al que se puede ir: nombre claro, otras palabras con las
/// que alguien lo buscaría y cómo se abre. Única lista para el Menú, su buscador
/// y «Lo que más usas»: lo nuevo que se agregue a la app va aquí.
class AppPlace {
  final String id;
  final String title;

  /// Nombre de una palabra para los accesos de Inicio.
  final String short;
  final String hint;

  /// Otras palabras con las que se busca.
  final String words;
  final IconData icon;
  final PlaceGroup group;

  /// Si la cuenta lo usa (Menú → Mi cuenta → Funciones de la app); null = siempre.
  final bool Function(User? user)? when;

  final Widget Function()? screen;
  final int? tab;
  final String? route;
  final String? web;

  const AppPlace(
    this.id,
    this.group,
    this.icon,
    this.title, {
    String? short,
    required this.hint,
    this.words = '',
    this.when,
    this.screen,
    this.tab,
    this.route,
    this.web,
  }) : short = short ?? title;

  /// Abre el lugar y lo cuenta como usado. Las pestañas necesitan un [context]
  /// dentro de MainShell.
  Future<void> open(BuildContext context) async {
    PlaceUses.record(id);
    if (tab != null) {
      MainShellScope.of(context)?.goToTab(tab!);
    } else if (route != null) {
      await Navigator.pushNamed(context, route!);
    } else if (web != null) {
      await launchUrl(Uri.parse('${ApiConfig.webUrl}$web'), mode: LaunchMode.externalApplication);
    } else {
      await pushScreen(context, screen!());
    }
  }
}

bool _runs(User? u) => (u?.uses(AppFeature.run) ?? true) || (u?.uses(AppFeature.trail) ?? true);
bool _sports(User? u) => u?.usesSports ?? true;
bool _live(User? u) => SportChoice.live(u).isNotEmpty;
bool _gym(User? u) => u?.uses(AppFeature.gym) ?? true;
bool _friends(User? u) => u?.uses(AppFeature.steps) ?? true;
bool _web(User? u) => ApiConfig.webUrl != null;

class AppPlaces {
  static final List<AppPlace> all = [
    // ── Entrenar ──
    AppPlace('plan', PlaceGroup.train, Icons.event_note_outlined, 'Plan de carrera',
        short: 'Mi plan', hint: 'Qué te toca cada día hasta tu carrera', words: 'maratón media 10k 5k calendario importar sesiones', when: _runs, screen: () => const PlanScreen()),
    AppPlace('live', PlaceGroup.train, Icons.sensors_outlined, 'Salir a correr en vivo',
        short: 'Correr', hint: 'Graba tu ruta con el celular', words: 'gps grabar empezar iniciar mapa trote caminar bici seguir corredor', when: _live, tab: MainShell.tabLive),
    AppPlace('gym', PlaceGroup.train, Icons.fitness_center_outlined, 'Gimnasio',
        hint: 'Tus rutinas y pesos', words: 'pesas fuerza rutina gym', when: _gym, tab: MainShell.tabGym),
    AppPlace('sports', PlaceGroup.train, Icons.directions_run_outlined, 'Deportes',
        hint: 'Correr, trail, bici y natación', words: 'nadar piscina bicicleta ciclismo', when: _sports, tab: MainShell.tabRun),
    AppPlace('week', PlaceGroup.train, Icons.calendar_today_outlined, 'Mi semana',
        hint: 'Lo hecho y lo que falta, en un calendario', words: 'calendario días agenda', screen: () => const WeekCalendarScreen()),
    AppPlace('training', PlaceGroup.train, Icons.monitor_heart_outlined, 'Entrenamiento',
        hint: 'Todo lo que ya hiciste', words: 'historial mis carreras sesiones strava ritmo carga', when: _sports, screen: () => const TrainingHubScreen()),
    AppPlace('log', PlaceGroup.train, Icons.edit_note, 'Anotar un entrenamiento',
        short: 'Anotar', hint: 'Escribe tus km y tu tiempo', words: 'registrar manual a mano kilómetros cinta', when: _sports, screen: () => TrainingLogScreen(sport: SportChoice.instance.value)),
    AppPlace('upload', PlaceGroup.train, Icons.upload_file, 'Subir de mi reloj',
        short: 'Subir', hint: 'Archivo .gpx o .fit', words: 'garmin coros polar suunto strava gpx fit importar archivo', when: _sports, screen: () => GpxUploadScreen(sport: SportChoice.instance.value)),
    AppPlace('warmups', PlaceGroup.train, Icons.local_fire_department_outlined, 'Calentamientos',
        short: 'Calentar', hint: 'Guiados, paso a paso', words: 'estirar movilidad', screen: () => const WarmupsScreen()),
    AppPlace('exercises', PlaceGroup.train, Icons.menu_book_outlined, 'Ejercicios',
        hint: 'Cómo se hace cada uno', words: 'biblioteca sentadilla press técnica músculos', when: _gym, screen: () => const ExerciseLibraryScreen()),
    AppPlace('tests', PlaceGroup.train, Icons.emoji_events_outlined, 'Pruebas personales',
        short: 'Pruebas', hint: 'Mide tu nivel y mejora tu marca', words: 'test nivel flexiones plancha marca solo', when: _friends, screen: () => const ArenaScreen(initialTab: 1)),
    AppPlace('segments', PlaceGroup.train, Icons.terrain_outlined, 'Segmentos',
        hint: 'Compite en un tramo', words: 'kom tramo subida mejor tiempo', when: _sports, screen: () => const SegmentsScreen()),
    AppPlace('shoes', PlaceGroup.train, Icons.ice_skating_outlined, 'Zapatillas',
        hint: 'Cuántos km lleva cada par', words: 'calzado tenis desgaste', when: _runs, screen: () => const ShoesScreen()),
    AppPlace('coach', PlaceGroup.train, Icons.chat_bubble_outline, 'Coach',
        hint: 'Pregúntale lo que quieras', words: 'chat ayuda consejo entrenador ia', tab: MainShell.tabCoach),
    AppPlace('safety', PlaceGroup.train, Icons.health_and_safety_outlined, 'Seguridad',
        hint: 'A quién avisar si te pasa algo', words: 'sos emergencia contactos caída', when: _live, screen: () => const SafetyScreen()),
    // ── Mi cuerpo ──
    AppPlace('nutrition', PlaceGroup.body, Icons.restaurant_outlined, 'Nutrición',
        short: 'Comida', hint: 'Comidas y agua', words: 'comida dieta proteína calorías desayuno almuerzo cena agua tomar', when: (u) => u?.uses(AppFeature.nutrition) ?? true, screen: () => const NutritionScreen()),
    AppPlace('body', PlaceGroup.body, Icons.monitor_weight_outlined, 'Peso y medidas',
        short: 'Peso', hint: 'Anota tu peso y mira cómo cambia', words: 'kilos imc cintura altura bajar subir grasa balanza', when: (u) => u?.uses(AppFeature.body) ?? true, screen: () => const BodyScreen()),
    AppPlace('dashboard', PlaceGroup.body, Icons.space_dashboard_outlined, 'Mi panel',
        short: 'Cómo estoy', hint: 'Forma, récords y recuperación', words: 'récords marcas progreso estadísticas músculos sueño cansancio cómo voy', screen: DashboardScreen.mine),
    // ── Mi gente ──
    AppPlace('duels', PlaceGroup.people, Icons.sports_mma_outlined, 'Duelos',
        hint: 'Flexiones y más, contra alguien de tu liga', words: 'flexiones sentadillas cámara pelea rival competir', when: _friends, screen: () => const DuelsScreen()),
    AppPlace('arena', PlaceGroup.people, Icons.flag_outlined, 'Retos',
        hint: 'Con amigos o contigo', words: 'competir desafío kilómetros grupo crear', when: _friends, screen: () => const ArenaScreen()),
    AppPlace('bet', PlaceGroup.people, Icons.directions_walk_outlined, 'Reto de pasos con apuesta',
        short: 'Apuesta', hint: 'Quién camina más, con algo en juego', words: 'crear apostar caminar pasos', when: _friends, route: '/challenge-create'),
    AppPlace('join', PlaceGroup.people, Icons.login, 'Unirme a un reto de pasos',
        short: 'Unirme', hint: 'Con el código que te dieron', words: 'código invitación pasos', when: _friends, route: '/challenge-join'),
    AppPlace('friends', PlaceGroup.people, Icons.person_add_alt_1_outlined, 'Mis amigos',
        short: 'Amigos', hint: 'Agregar y ver solicitudes', words: 'agregar invitar solicitudes contactos', when: _friends, screen: () => const FriendsScreen()),
    AppPlace('feed', PlaceGroup.people, Icons.people_outline, 'Actividad de amigos',
        short: 'Novedades', hint: 'Qué corrieron y darles ánimo', words: 'feed novedades reacciones me gusta', screen: () => const FeedScreen()),
    AppPlace('clubs', PlaceGroup.people, Icons.groups_outlined, 'Clubes',
        hint: 'Tu equipo y sus salidas', words: 'team equipo grupo running eventos', screen: () => const ClubsScreen()),
    AppPlace('social', PlaceGroup.people, Icons.near_me_outlined, 'Salidas y carreras cerca de ti',
        short: 'Salidas', hint: 'Para correr con más gente', words: 'social run eventos carreras calendario lima grupo', when: _runs, screen: () => const SocialRunsScreen()),
    AppPlace('league', PlaceGroup.people, Icons.leaderboard_outlined, 'Mi liga',
        short: 'Liga', hint: 'Tu puesto de la semana', words: 'ranking puntos división subir puesto', screen: () => const LeagueScreen()),
    // ── Jugar y compartir ──
    AppPlace('summit', PlaceGroup.play, Icons.terrain_outlined, 'La Expedición',
        short: 'Expedición', hint: 'Sube la montaña de la semana con tus amigos', words: 'cumbre cerro montaña subir escalar avatar competencia huascarán misti', screen: () => const SummitScreen()),
    AppPlace('posters', PlaceGroup.play, Icons.auto_awesome_outlined, 'Crear afiches',
        short: 'Afiches', hint: 'Fotos y videos para tus historias', words: 'foto video portada historia instagram compartir rewind resumen mes año', screen: () => const PostersScreen()),
    AppPlace('wallet', PlaceGroup.play, Icons.account_balance_wallet_outlined, 'Billetera',
        hint: 'Gasta tus pasos en la tienda', words: 'tienda comprar monedas pasos saldo', screen: () => const WalletScreen()),
    AppPlace('sprint', PlaceGroup.play, Icons.sports_esports_outlined, 'Sprint',
        hint: 'Juega con tus pasos', words: 'juego jugar', screen: () => const GameHubScreen()),
    AppPlace('themes', PlaceGroup.play, Icons.palette_outlined, 'Temas',
        hint: 'Cambia los colores de la app', words: 'colores apariencia oscuro claro fondo', screen: () => const ThemeScreen()),
    // ── Mi cuenta ──
    AppPlace('profile', PlaceGroup.account, Icons.person_outline, 'Editar perfil',
        short: 'Perfil', hint: 'Nombre, avatar y contraseña', words: 'cuenta clave correo foto', screen: () => const ProfileScreen()),
    AppPlace('features', PlaceGroup.account, Icons.tune, 'Funciones de la app',
        short: 'Funciones', hint: 'Muestra solo lo que usas', words: 'activar desactivar ocultar deportes ajustes configuración', screen: () => const FeaturesScreen()),
    AppPlace('runmode', PlaceGroup.account, Icons.groups_outlined, '¿Cómo corres?',
        short: 'Cómo corres', hint: 'Por tu cuenta o con un club', words: 'club principal team', screen: () => const RunModeScreen()),
    AppPlace('help', PlaceGroup.account, Icons.help_outline, 'Ayuda',
        hint: 'Preguntas frecuentes', words: 'soporte problema dudas', when: _web, web: '#preguntas'),
  ];

  static AppPlace byId(String id) => all.firstWhere((p) => p.id == id);

  static List<AppPlace> visible(User? user) => [for (final p in all) if (p.when?.call(user) ?? true) p];

  /// Lo que coincide con lo que escribió la persona, lo más parecido primero.
  /// Sin tildes ni mayúsculas, y vale con el comienzo de la palabra.
  static List<AppPlace> search(String query, User? user) {
    final asked = [for (final w in plainText(query).split(RegExp(r'[^a-z0-9ñ]+'))) if (w.length > 1 && !_filler.contains(w)) w];
    if (asked.isEmpty) return const [];
    final found = <(AppPlace, int)>[];
    for (final p in visible(user)) {
      final title = plainText('${p.title} ${p.short}').split(' ');
      final rest = plainText('${p.words} ${p.hint} ${p.group.label}').split(RegExp(r'[^a-z0-9ñ]+'));
      var score = 0;
      var every = true;
      for (final w in asked) {
        if (title.any((t) => t.startsWith(w))) {
          score += 3;
        } else if (rest.any((t) => t.startsWith(w))) {
          score += 2;
        } else if ([...title, ...rest].any((t) => t.length > 3 && w.startsWith(t) && w.length - t.length <= 2)) {
          score += 1; // plurales: «rutinas» encuentra «rutina»
        } else {
          every = false;
        }
      }
      if (score > 0) found.add((p, score + (every ? 10 : 0)));
    }
    // Si algo tiene todas las palabras, lo demás sobra.
    final best = found.any((f) => f.$2 >= 10) ? found.where((f) => f.$2 >= 10) : found;
    final sorted = best.toList()..sort((a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : all.indexOf(a.$1).compareTo(all.indexOf(b.$1)));
    return [for (final f in sorted) f.$1];
  }

  static const _filler = {'de', 'la', 'el', 'mi', 'mis', 'un', 'una', 'los', 'las', 'en', 'con', 'para', 'por', 'que', 'quiero', 'ver', 'como', 'donde', 'esta', 'hacer', 'ir', 'al', 'del', 'lo'};
}

String plainText(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[áàä]'), 'a')
    .replaceAll(RegExp('[éèë]'), 'e')
    .replaceAll(RegExp('[íìï]'), 'i')
    .replaceAll(RegExp('[óòö]'), 'o')
    .replaceAll(RegExp('[úùü]'), 'u');

/// Qué lugares abre más esta persona, en este celular.
class PlaceUses {
  static const _key = 'place_uses';
  static const _keep = 40;

  static Future<void> record(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uses = [...?prefs.getStringList(_key), id];
      await prefs.setStringList(_key, uses.length > _keep ? uses.sublist(uses.length - _keep) : uses);
    } catch (e) {
      debugPrint('[PlaceUses] $e');
    }
  }

  static Future<List<String>> load() async {
    try {
      return (await SharedPreferences.getInstance()).getStringList(_key) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_key);

  /// Con qué se llena mientras no hay costumbre.
  static const _defaults = ['duels', 'training', 'posters', 'nutrition', 'body', 'week', 'clubs', 'dashboard'];

  /// Los [n] accesos de Inicio. Hace falta abrir algo 3 veces para que entre:
  /// así no cambian de sitio por curiosear. Las pestañas de la barra de abajo
  /// ([hidden]) no se repiten.
  static List<AppPlace> top(List<String> uses, User? user, {int n = 3, Set<String> hidden = const {}}) {
    final visible = {for (final p in AppPlaces.visible(user)) if (!hidden.contains(p.id)) p.id: p};
    final count = <String, int>{};
    for (final id in uses) {
      if (visible.containsKey(id)) count[id] = (count[id] ?? 0) + 1;
    }
    final often = count.keys.where((id) => count[id]! >= 3).toList()
      ..sort((a, b) {
        final c = count[b]!.compareTo(count[a]!);
        return c != 0 ? c : uses.lastIndexOf(b).compareTo(uses.lastIndexOf(a));
      });
    return [for (final id in {...often, ..._defaults}) if (visible.containsKey(id)) visible[id]!].take(n).toList();
  }
}
