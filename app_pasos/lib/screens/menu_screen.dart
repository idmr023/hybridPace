import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api.dart';
import '../config/theme.dart';
import '../models/user.dart';
import '../providers/auth_provider.dart';
import '../providers/xp_provider.dart';
import '../services/app_places.dart';
import '../widgets/motion.dart';
import '../widgets/player_avatar.dart';
import '../widgets/ui_kit.dart';
import 'admin/club_verifications_screen.dart';
import 'delete_account_screen.dart';

/// Cómo se ve cada grupo en el Menú.
extension PlaceGroupLook on PlaceGroup {
  IconData get icon => switch (this) {
        PlaceGroup.train => Icons.directions_run,
        PlaceGroup.body => Icons.favorite_outline,
        PlaceGroup.people => Icons.groups_outlined,
        PlaceGroup.play => Icons.auto_awesome_outlined,
        PlaceGroup.account => Icons.settings_outlined,
      };

  /// Un color por grupo, para reconocerlo de un vistazo.
  Color get color => switch (this) {
        PlaceGroup.train => AppTheme.primary,
        PlaceGroup.body => AppTheme.info,
        PlaceGroup.people => AppTheme.special,
        PlaceGroup.play => AppTheme.gold,
        PlaceGroup.account => AppTheme.grey,
      };

  String get short => this == PlaceGroup.play ? 'Jugar' : label;

  String get hint => switch (this) {
        PlaceGroup.train => 'Tu plan, gimnasio y carreras',
        PlaceGroup.body => 'Peso, comida y cómo estás',
        PlaceGroup.people => 'Amigos, clubes y duelos',
        PlaceGroup.play => 'Expedición, afiches y temas',
        PlaceGroup.account => 'Perfil, ayuda y salir',
      };
}

/// Pestaña «Menú»: todo lo que no es de hoy, en cuatro grupos grandes y una
/// caja para buscar con tus palabras. Al tocar un grupo, los cuatro se achican
/// arriba y aparece lo que tiene. Tu cuenta se abre desde tu nombre.
class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  /// Grupo abierto (null = los cuatro en grande). Lo cambian la barra de abajo
  /// y el avatar de Inicio.
  static final open = ValueNotifier<PlaceGroup?>(null);

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    MenuScreen.open.addListener(_onOpen);
  }

  @override
  void dispose() {
    MenuScreen.open.removeListener(_onOpen);
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onOpen() {
    if (!mounted) return;
    setState(_text.clear);
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_scroll.hasClients || _scroll.offset == 0) return;
    MediaQuery.disableAnimationsOf(context) ? _scroll.jumpTo(0) : _scroll.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  void _toggle(PlaceGroup g) => MenuScreen.open.value = MenuScreen.open.value == g ? null : g;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider?>()?.user;
    final query = _text.text.trim();
    final searching = query.length > 1;
    final found = AppPlaces.search(query, user);
    final group = MenuScreen.open.value;
    final still = MediaQuery.disableAnimationsOf(context);
    final big = MediaQuery.textScalerOf(context).scale(16) > 21 || MediaQuery.sizeOf(context).width < 340;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: ListView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          _Identity(user: user, open: group == PlaceGroup.account, onTap: () => _toggle(PlaceGroup.account)),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('search-box'),
            controller: _text,
            textInputAction: TextInputAction.search,
            style: TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 18, color: AppTheme.white),
            decoration: InputDecoration(
              hintText: 'Buscar: kilos, amigos, video',
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              prefixIcon: Icon(Icons.search, size: 26, color: AppTheme.primary),
              suffixIcon: query.isEmpty ? null : IconButton(tooltip: 'Borrar', icon: const Icon(Icons.close), onPressed: () => setState(_text.clear)),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (found.length == 1) found.first.open(context);
            },
          ),
          if (searching)
            ..._results(query, found)
          else ...[
            const SizedBox(height: 12),
            _Groups(open: group, big: big, onTap: _toggle),
            AnimatedSwitcher(
              duration: Duration(milliseconds: still ? 0 : 200),
              reverseDuration: Duration.zero,
              layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
              child: group == null
                  ? const SizedBox(key: ValueKey('group-none'), width: double.infinity)
                  : Column(
                      key: ValueKey('group-${group.name}'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 20, bottom: 10),
                          child: Semantics(header: true, child: Text(group.label, style: AppTheme.headlineMedium)),
                        ),
                        for (final (i, row) in _rows(group, user).indexed) Padding(padding: const EdgeInsets.only(bottom: 8), child: Appear(index: i, child: row)),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _results(String query, List<AppPlace> found) {
    if (found.isNotEmpty) {
      return [const SizedBox(height: 12), for (final p in found) Padding(padding: const EdgeInsets.only(bottom: 8), child: _place(p, search: true))];
    }
    return [
      const SizedBox(height: 24),
      Text('No encontramos «$query».', style: AppTheme.headlineMedium),
      const SizedBox(height: 6),
      Text('Prueba con otra palabra, o pregúntale al coach.', style: AppTheme.bodyLarge.copyWith(fontSize: 17)),
      const SizedBox(height: 16),
      _place(AppPlaces.byId('coach'), search: true),
    ];
  }

  Widget _place(AppPlace p, {bool search = false}) => _MenuRow(
        key: ValueKey('${search ? 'result' : 'place'}-${p.id}'),
        icon: p.icon,
        color: p.group.color,
        title: p.title,
        hint: p.hint,
        onTap: () => p.open(context),
      );

  List<Widget> _rows(PlaceGroup g, User? user) => [
        for (final p in AppPlaces.visible(user))
          if (p.group == g) _place(p),
        if (g == PlaceGroup.account) ...[
          if (user?.isAdmin ?? false)
            _MenuRow(
              icon: Icons.verified_outlined,
              color: AppTheme.grey,
              title: 'Verificar clubes',
              hint: 'Solicitudes de verificación (administrador)',
              onTap: () => pushScreen(context, const ClubVerificationsScreen()),
            ),
          if (ApiConfig.webUrl != null)
            _MenuRow(
              icon: Icons.privacy_tip_outlined,
              color: AppTheme.grey,
              title: 'Privacidad',
              hint: 'Qué datos usamos y tus derechos',
              onTap: () => launchUrl(Uri.parse('${ApiConfig.webUrl}privacidad.html'), mode: LaunchMode.externalApplication),
            ),
          _MenuRow(key: const ValueKey('menu-logout'), icon: Icons.logout, color: AppTheme.error, title: 'Cerrar sesión', hint: 'Podrás volver a entrar cuando quieras', onTap: () => _logout(context)),
          _MenuRow(
            icon: Icons.delete_outline,
            color: AppTheme.error,
            title: 'Eliminar cuenta',
            hint: 'Borra tu cuenta y tus datos',
            onTap: () => pushScreen(context, const DeleteAccountScreen()),
          ),
        ],
      ];

  static Future<void> _logout(BuildContext context) async {
    final navigator = Navigator.of(context);
    await context.read<AuthProvider>().logout();
    MenuScreen.open.value = null;
    navigator.pushNamedAndRemoveUntil('/login', (_) => false);
  }
}

/// Quién soy y mi nivel. Tocarlo abre «Mi cuenta».
class _Identity extends StatelessWidget {
  final User? user;
  final bool open;
  final VoidCallback onTap;
  const _Identity({required this.user, required this.open, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final xp = context.watch<XpProvider?>();
    final percent = (((xp?.progress['percent'] as num?)?.toDouble() ?? 0).clamp(0, 100) / 100).toDouble();
    return PressScale(
      child: Semantics(
        button: true,
        child: Material(
          key: const ValueKey('menu-account'),
          color: AppTheme.surface,
          shape: RoundedRectangleBorder(borderRadius: AppTheme.corners, side: BorderSide(color: open ? AppTheme.primary : AppTheme.border)),
          child: InkWell(
            borderRadius: AppTheme.corners,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                PlayerAvatar(radius: 24, avatarType: user?.avatar, displayName: null),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(user?.displayName ?? 'Atleta', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.titleLarge),
                    if (xp != null) ...[
                      const SizedBox(height: 2),
                      Text('Nivel ${xp.level} · Liga ${xp.tierName}', key: const ValueKey('rank-line'), style: AppTheme.bodyMedium.copyWith(color: AppTheme.grey, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(value: percent, minHeight: 4, color: xp.tierColor, borderRadius: BorderRadius.circular(AppTheme.radiusSmall)),
                    ],
                  ]),
                ),
                const SizedBox(width: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 84),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.settings_outlined, size: 24, color: AppTheme.white),
                      const SizedBox(height: 2),
                      Text('Mi cuenta', style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Los cuatro grupos: en grande (2 × 2) hasta que eliges uno; entonces se
/// achican en una fila y dejan sitio a lo que tiene.
class _Groups extends StatelessWidget {
  final PlaceGroup? open;
  final bool big;
  final ValueChanged<PlaceGroup> onTap;
  const _Groups({required this.open, required this.big, required this.onTap});

  static const _shown = [PlaceGroup.train, PlaceGroup.body, PlaceGroup.people, PlaceGroup.play];

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final time = Duration(milliseconds: still ? 0 : 340);
    const curve = Curves.easeOutCubic;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    const gap = 10.0;
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final row = open != null;
      if (big) {
        // Letra muy grande: una columna de botones. Con uno abierto queda solo
        // ese, para que lo suyo no quede debajo de todo; tocarlo lo cierra.
        return Column(children: [
          for (final g in _shown)
            if (open == null || open == g || open == PlaceGroup.account)
            Padding(padding: const EdgeInsets.only(bottom: gap), child: SizedBox(height: 36 + 34 * scale, child: _tile(g, time, wide: Size(w, 36 + 34 * scale), small: Size(w, 36 + 34 * scale), row: false, flat: true))),
        ]);
      }
      final large = Size((w - gap) / 2, 74 + 62 * scale);
      final small = Size((w - gap * 3) / 4, 50 + 20 * scale);
      return AnimatedContainer(
        duration: time,
        curve: curve,
        height: row ? small.height : large.height * 2 + gap,
        child: Stack(clipBehavior: Clip.none, children: [
          for (final (i, g) in _shown.indexed)
            AnimatedPositioned(
              key: ValueKey(g),
              duration: time,
              curve: curve,
              left: row ? i * (small.width + gap) : (i % 2) * (large.width + gap),
              top: row ? 0 : (i ~/ 2) * (large.height + gap),
              width: row ? small.width : large.width,
              height: row ? small.height : large.height,
              child: _tile(g, time, wide: large, small: small, row: row),
            ),
        ]),
      );
    });
  }

  Widget _tile(PlaceGroup g, Duration time, {required Size wide, required Size small, required bool row, bool flat = false}) {
    final on = open == g;
    final badge = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: g.color.withValues(alpha: 0.16), borderRadius: AppTheme.corners),
      child: Icon(g.icon, size: 24, color: g.color),
    );
    final title = Text(g.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.titleLarge);
    final Widget large = flat
        ? Row(children: [badge, const SizedBox(width: 14), Expanded(child: title), if (on) Icon(Icons.close, size: 28, color: AppTheme.white)])
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            badge,
            const Spacer(),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: title),
            const SizedBox(height: 2),
            Text(g.hint, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.bodySmall.copyWith(fontSize: 13.5, color: AppTheme.grey, height: 1.25)),
          ]);
    final tiny = Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(g.icon, size: 24, color: g.color),
      const SizedBox(height: 4),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(g.short, maxLines: 1, style: TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 13.5, height: 1.2, fontWeight: FontWeight.w700, color: AppTheme.white)),
      ),
    ]);
    // Cada forma se dibuja a su tamaño final y se funde: el texto no se deforma.
    Widget face(Widget child, Size size, bool visible, EdgeInsets padding) => IgnorePointer(
          child: ExcludeSemantics(
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: time,
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: size.width,
                maxWidth: size.width,
                minHeight: size.height,
                maxHeight: size.height,
                child: Padding(padding: padding, child: child),
              ),
            ),
          ),
        );
    return PressScale(
      child: Semantics(
        button: true,
        selected: on,
        label: '${g.label}. ${g.hint}',
        child: Material(
          key: ValueKey('group-tile-${g.name}'),
          color: on ? g.color.withValues(alpha: 0.14) : AppTheme.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: AppTheme.corners, side: BorderSide(color: on ? g.color : AppTheme.border, width: on ? 1.5 : 1)),
          child: InkWell(
            onTap: () => onTap(g),
            child: Stack(children: [
              Positioned.fill(child: face(large, wide, !row, const EdgeInsets.all(14))),
              if (!flat) Positioned.fill(child: face(tiny, small, row, const EdgeInsets.symmetric(horizontal: 4, vertical: 6))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Una fila del Menú: ícono del color de su grupo, nombre y para qué sirve.
class _MenuRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String hint;
  final VoidCallback onTap;
  const _MenuRow({super.key, required this.icon, required this.color, required this.title, required this.hint, required this.onTap});

  @override
  Widget build(BuildContext context) => PressScale(
        child: Semantics(
          button: true,
          child: Material(
            color: AppTheme.surface,
            shape: RoundedRectangleBorder(borderRadius: AppTheme.corners, side: BorderSide(color: AppTheme.border)),
            child: InkWell(
              borderRadius: AppTheme.corners,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Icon(icon, size: 26, color: color),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: AppTheme.titleLarge.copyWith(fontSize: 17)),
                      const SizedBox(height: 2),
                      Text(hint, style: AppTheme.bodyMedium.copyWith(color: AppTheme.grey)),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right, color: AppTheme.darkGrey),
                ]),
              ),
            ),
          ),
        ),
      );
}
