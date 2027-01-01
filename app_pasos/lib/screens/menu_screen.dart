import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/api.dart';
import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../providers/xp_provider.dart';
import '../widgets/league_summary_card.dart';
import '../widgets/player_avatar.dart';
import '../widgets/ui_kit.dart';
import 'dashboard/dashboard_screen.dart';
import 'body/body_screen.dart';
import 'delete_account_screen.dart';
import 'features_screen.dart';
import 'posters/posters_screen.dart';
import 'admin/club_verifications_screen.dart';
import 'run_mode_screen.dart';
import '../models/app_features.dart';
import 'nutrition/nutrition_screen.dart';
import 'games/game_hub_screen.dart';
import 'wallet/wallet_screen.dart';
import 'profile_screen.dart';
import 'theme_screen.dart';
import 'run_features/clubs_screen.dart';
import 'run_features/feed_screen.dart';
import 'social/friends_screen.dart';
import 'arena/arena_screen.dart';
import 'duels/duels_screen.dart';
import 'summit/summit_screen.dart';

/// Pestaña "Perfil": identidad y nivel, liga, y lo que no es entrenar:
/// actividad, comunidad, recompensas y cuenta. Lo de correr vive en la
/// pestaña Correr y el coach de maratón en Coach.
class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final xp = context.watch<XpProvider>();
    final user = auth.user;
    final percent = (((xp.progress['percent'] as num?)?.toDouble() ?? 0).clamp(0, 100) / 100).toDouble();
    final name = user?.displayName ?? 'Atleta';

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const PageHeader(title: 'Perfil'),
          // Identidad + nivel
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: InkWell(
              borderRadius: AppTheme.corners,
              onTap: () => pushScreen(context, const ProfileScreen()),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: AppTheme.panel(),
                child: Row(
                  children: [
                    PlayerAvatar(radius: 26, avatarType: user?.avatar, displayName: null),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.titleLarge),
                          const SizedBox(height: 2),
                          // Rango unificado: nivel y liga son lo mismo (cada 10 niveles, una liga).
                          Text(
                            'NIVEL ${xp.level} · LIGA ${xp.tierName.toUpperCase()}',
                            key: const ValueKey('rank-line'),
                            style: AppTheme.labelLarge.copyWith(color: xp.tierColor),
                          ),
                          const SizedBox(height: 10),
                          LinearProgressIndicator(value: percent, minHeight: 3, color: xp.tierColor),
                          const SizedBox(height: 6),
                          Text(
                            xp.nextTierName == null
                                ? '${(percent * 100).round()}% hacia el nivel ${xp.level + 1}'
                                : '${(percent * 100).round()}% hacia el nivel ${xp.level + 1} · ${xp.levelsToNextTier == 1 ? 'falta 1 nivel' : 'faltan ${xp.levelsToNextTier} niveles'} para ${xp.nextTierName}',
                            style: AppTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right, color: AppTheme.darkGrey),
                  ],
                ),
              ),
            ),
          ),
          const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: LeagueSummaryCard()),
          const SectionLabel('Actividad'),
          RowGroup(children: [
            NavRow(icon: Icons.space_dashboard_outlined, title: 'Mi panel', subtitle: 'Forma, récords, plan, músculos, comidas y recuperación', onTap: () => pushScreen(context, DashboardScreen.mine())),
            if (user?.uses(AppFeature.body) ?? true)
              NavRow(icon: Icons.monitor_weight_outlined, title: 'Peso y medidas', subtitle: 'Tendencia, objetivo y medidas', onTap: () => pushScreen(context, const BodyScreen())),
            if (user?.uses(AppFeature.nutrition) ?? true)
              NavRow(icon: Icons.restaurant_outlined, title: 'Nutrición', subtitle: 'Comidas, agua y plan de carrera', onTap: () => pushScreen(context, const NutritionScreen())),
            NavRow(icon: Icons.auto_awesome_outlined, title: 'Crear afiches', subtitle: 'Portadas, dibujos de ruta y videos', onTap: () => pushScreen(context, const PostersScreen())),
          ]),
          const SectionLabel('Comunidad'),
          RowGroup(children: [
            NavRow(icon: Icons.terrain_outlined, title: 'La Cumbre', subtitle: 'El cerro de la semana: súbelo entrenando, con tus amigos', onTap: () => pushScreen(context, const SummitScreen())),
            if (user?.uses(AppFeature.steps) ?? true)
              NavRow(icon: Icons.person_add_alt_1_outlined, title: 'Mis amigos', subtitle: 'Agregar, solicitudes y retos', onTap: () => pushScreen(context, const FriendsScreen())),
            NavRow(icon: Icons.people_outline, title: 'Actividad de amigos', subtitle: 'Sus carreras y reacciones', onTap: () => pushScreen(context, const FeedScreen())),
            NavRow(icon: Icons.groups_outlined, title: 'Clubes', subtitle: 'Ranking, salidas y retos solidarios', onTap: () => pushScreen(context, const ClubsScreen())),
            if (user?.uses(AppFeature.steps) ?? true)
              NavRow(icon: Icons.sports_mma_outlined, title: 'Duelos', subtitle: 'Contra alguien de tu liga, contados con la cámara', onTap: () => pushScreen(context, const DuelsScreen())),
              NavRow(icon: Icons.flag_outlined, title: 'Retos', subtitle: 'Con amigos y personales', onTap: () => pushScreen(context, const ArenaScreen())),
          ]),
          const SectionLabel('Recompensas'),
          RowGroup(children: [
            NavRow(icon: Icons.account_balance_wallet_outlined, title: 'Billetera', subtitle: 'Gasta tus pasos en la tienda', onTap: () => pushScreen(context, const WalletScreen())),
            NavRow(icon: Icons.sports_esports_outlined, title: 'Sprint', subtitle: 'Juega con tus pasos', onTap: () => pushScreen(context, const GameHubScreen())),
          ]),
          const SectionLabel('Cuenta'),
          RowGroup(children: [
            NavRow(
              key: const ValueKey('menu-themes'),
              icon: Icons.palette_outlined,
              title: 'Temas',
              subtitle: 'Cambia los colores de la app · ahora: ${user?.theme == AppPalette.weekly ? 'cambia solo' : AppPalette.byKey(user?.theme).name}',
              onTap: () => pushScreen(context, const ThemeScreen()),
            ),
            NavRow(icon: Icons.person_outline, title: 'Editar perfil', subtitle: 'Nombre, avatar y contraseña', onTap: () => pushScreen(context, const ProfileScreen())),
            NavRow(
              icon: Icons.groups_outlined,
              title: '¿Cómo corres?',
              subtitle: user?.club == null ? 'Por mi cuenta' : 'Con ${user!.club!.name}',
              onTap: () => pushScreen(context, const RunModeScreen()),
            ),
            if (user?.isAdmin ?? false)
              NavRow(
                icon: Icons.verified_outlined,
                title: 'Verificar clubes',
                subtitle: 'Solicitudes de verificación (administrador)',
                onTap: () => pushScreen(context, const ClubVerificationsScreen()),
              ),
            NavRow(icon: Icons.tune, title: 'Funciones de la app', subtitle: 'Activa o desactiva lo que usas', onTap: () => pushScreen(context, const FeaturesScreen())),
            if (ApiConfig.webUrl != null) ...[
              NavRow(icon: Icons.help_outline, title: 'Ayuda', subtitle: 'Preguntas frecuentes', onTap: () => _openWeb('#preguntas')),
              NavRow(icon: Icons.privacy_tip_outlined, title: 'Privacidad', subtitle: 'Qué datos usamos y tus derechos', onTap: () => _openWeb('privacidad.html')),
            ],
            NavRow(
              icon: Icons.logout,
              iconColor: AppTheme.error,
              title: 'Cerrar sesión',
              trailing: const SizedBox.shrink(),
              onTap: () => _logout(context),
            ),
            NavRow(
              icon: Icons.delete_outline,
              iconColor: AppTheme.error,
              title: 'Eliminar cuenta',
              subtitle: 'Borra tu cuenta y tus datos',
              onTap: () => pushScreen(context, const DeleteAccountScreen()),
            ),
          ]),
        ],
      ),
    );
  }

  static Future<void> _openWeb(String path) =>
      launchUrl(Uri.parse('${ApiConfig.webUrl}$path'), mode: LaunchMode.externalApplication);

  static Future<void> _logout(BuildContext context) async {
    final navigator = Navigator.of(context);
    await context.read<AuthProvider>().logout();
    navigator.pushNamedAndRemoveUntil('/login', (_) => false);
  }
}
