import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../widgets/theme_scene.dart';

/// Menú → Jugar y compartir → Temas: cada persona elige cómo se ve la app. El cambio se aplica
/// al tocar, sin botón de guardar, y queda en la cuenta.
class ThemeScreen extends StatefulWidget {
  const ThemeScreen({super.key});

  @override
  State<ThemeScreen> createState() => _ThemeScreenState();
}

class _ThemeScreenState extends State<ThemeScreen> {
  /// Lo que se está guardando (se marca al tocar, sin esperar al servidor).
  String? _pending;

  Future<void> _choose(String key) async {
    final auth = context.read<AuthProvider>();
    final before = auth.user?.theme;
    if ((_pending ?? before ?? AppPalette.classic.key) == key) return;
    void show(String? theme) => AppTheme.apply(theme: theme, clubAccent: auth.user?.club?.accent);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _pending = key);
    show(key);
    final error = await auth.setTheme(key);
    // Si mientras tanto tocó otro, manda el último toque.
    if (_pending != key) return;
    if (mounted) {
      setState(() => _pending = null);
    } else {
      _pending = null;
    }
    if (error == null) return;
    show(before);
    messenger.showSnackBar(SnackBar(content: Text('No se pudo guardar el tema: $error')));
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final selected = _pending ?? user?.theme ?? AppPalette.classic.key;
    final now = DateTime.now();
    final week = AppPalette.ofWeek(now);
    final club = user?.club;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Temas')),
      body: LayoutBuilder(builder: (context, box) {
        final big = MediaQuery.textScalerOf(context).scale(14) > 19;
        final columns = (box.maxWidth / (big ? 320 : 170)).floor().clamp(1, 4);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Text('Toca uno y la app cambia al momento.', style: AppTheme.bodyMedium),
            const SizedBox(height: 16),
            _ThemeCard(
              key: const ValueKey('theme-semana'),
              palette: week,
              name: 'Cambia solo',
              description: 'Cada lunes, el de la montaña de la semana. Ahora: ${AppPalette.mountainNames[AppPalette.mountainIndex(now)]}',
              selected: selected == AppPalette.weekly,
              onTap: () => _choose(AppPalette.weekly),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < AppPalette.all.length; i += columns)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      for (var j = i; j < i + columns; j++)
                        Expanded(
                          child: j >= AppPalette.all.length
                              ? const SizedBox()
                              : _card(AppPalette.all[j], selected, clubName: club?.name, clubColor: AppTheme.accents[club?.accent]),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }

  Widget _card(AppPalette p, String selected, {String? clubName, Color? clubColor}) {
    final mine = p.key == AppPalette.classic.key && clubName != null;
    return _ThemeCard(
      key: ValueKey('theme-${p.key}'),
      palette: p,
      accent: mine ? clubColor : null,
      name: p.name,
      description: mine ? 'Negro, con el color de $clubName' : p.description,
      selected: selected == p.key,
      onTap: () => _choose(p.key),
    );
  }
}

/// Muestra de un tema pintada con sus propios colores.
class _ThemeCard extends StatelessWidget {
  final AppPalette palette;
  final Color? accent;
  final String name;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeCard({
    super.key,
    required this.palette,
    this.accent,
    required this.name,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final main = accent ?? p.primary;
    return Semantics(
      button: true,
      selected: selected,
      label: '$name. $description',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: p.background,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppTheme.corners,
          side: BorderSide(color: selected ? AppTheme.primary : AppTheme.border, width: selected ? 3 : 1),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 84,
              child: p.scene.isEmpty ? _SampleBars(main: main, palette: p) : ThemeScene(palette: p),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(name, style: AppTheme.titleMedium.copyWith(color: p.text))),
                  if (selected) Icon(Icons.check_circle, size: 20, color: main) else _Dot(main),
                ]),
                const SizedBox(height: 4),
                Text(description, style: AppTheme.bodySmall.copyWith(color: p.textSoft)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  const _Dot(this.color);

  @override
  Widget build(BuildContext context) =>
      Container(width: 14, height: 14, margin: const EdgeInsets.all(3), decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// El clásico no tiene paisaje: se enseñan sus bloques.
class _SampleBars extends StatelessWidget {
  final Color main;
  final AppPalette palette;
  const _SampleBars({required this.main, required this.palette});

  @override
  Widget build(BuildContext context) {
    Widget bar(Color c, double w, double h) => FractionallySizedBox(
          widthFactor: w,
          child: Container(height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(AppTheme.radiusSmall))),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
        bar(palette.text, .55, 10),
        bar(palette.surfaceAlt, 1, 22),
        bar(main, .4, 16),
      ]),
    );
  }
}
