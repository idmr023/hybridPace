import 'package:flutter/material.dart';

import '../config/theme.dart';

/// Un botón de la barra de abajo.
class NavItem {
  final Key? key;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final VoidCallback onTap;

  /// Botón de acción («Anotar»): va relleno y no se queda marcado.
  final bool action;
  const NavItem({this.key, required this.icon, required this.selectedIcon, required this.label, required this.onTap, this.action = false});
}

/// Barra de abajo: pocos destinos, con palabra, y una marca que se desliza
/// hasta el que tocas. Ver docs/NAVIGATION.md.
class MainNavBar extends StatelessWidget {
  final List<NavItem> items;
  final int selected;
  const MainNavBar({super.key, required this.items, required this.selected});

  @override
  Widget build(BuildContext context) {
    final time = Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 320);
    final n = items.length;
    return Material(
      color: AppTheme.background,
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: AppTheme.border))),
        child: SafeArea(
          top: false,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Stack(children: [
              Positioned.fill(
                child: AnimatedAlign(
                  duration: time,
                  curve: Curves.easeOutCubic,
                  alignment: Alignment(n < 2 ? 0 : selected * 2 / (n - 1) - 1, -1),
                  child: FractionallySizedBox(
                    widthFactor: 1 / n,
                    child: Center(
                      heightFactor: 1,
                      child: Container(width: 36, height: 3, decoration: BoxDecoration(color: AppTheme.primary, borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppTheme.radiusSmall)))),
                    ),
                  ),
                ),
              ),
              Row(children: [for (final (i, it) in items.indexed) Expanded(child: _button(it, i == selected, time))]),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _button(NavItem it, bool on, Duration time) {
    final color = on ? AppTheme.primary : AppTheme.grey;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        key: it.key,
        onTap: it.onTap,
        child: SizedBox(
          height: 66,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (it.action)
              Container(
                width: 44,
                height: 30,
                decoration: BoxDecoration(color: AppTheme.primary, borderRadius: AppTheme.corners),
                child: Icon(it.icon, size: 24, color: AppTheme.inkOn(AppTheme.primary)),
              )
            else
              SizedBox(
                height: 30,
                child: AnimatedScale(
                  scale: on ? 1.12 : 1,
                  duration: time,
                  curve: Curves.easeOutBack,
                  child: Icon(on ? it.selectedIcon : it.icon, size: 25, color: color),
                ),
              ),
            const SizedBox(height: 3),
            Text(
              it.label,
              maxLines: 1,
              style: TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 13, height: 1.2, fontWeight: on ? FontWeight.w700 : FontWeight.w600, color: on ? AppTheme.white : AppTheme.grey),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Opciones en fila con un fondo que se desliza hasta la elegida (dentro de
/// «Entrenar»: Deportes, Gimnasio, En vivo).
class SlideSwitch extends StatelessWidget {
  final List<(Key, IconData, String)> options;
  final int selected;
  final ValueChanged<int> onSelected;
  const SlideSwitch({super.key, required this.options, required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final n = options.length;
    final still = MediaQuery.disableAnimationsOf(context);
    final ink = AppTheme.inkOn(AppTheme.primary);
    return Container(
      height: 50,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: AppTheme.panel(),
      clipBehavior: Clip.antiAlias,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Stack(children: [
          AnimatedAlign(
            duration: Duration(milliseconds: still ? 0 : 300),
            curve: Curves.easeOutCubic,
            alignment: Alignment(n < 2 ? 0 : selected.clamp(0, n - 1) * 2 / (n - 1) - 1, 0),
            child: FractionallySizedBox(widthFactor: 1 / n, heightFactor: 1, child: ColoredBox(color: AppTheme.primary)),
          ),
          Material(
            color: Colors.transparent,
            child: Row(children: [
              for (final (i, (key, icon, label)) in options.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    child: InkWell(
                      key: key,
                      onTap: () => onSelected(i),
                      child: SizedBox.expand(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(icon, size: 19, color: i == selected ? ink : AppTheme.grey),
                              const SizedBox(width: 6),
                              Text(label, style: TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 15.5, fontWeight: FontWeight.w700, color: i == selected ? ink : AppTheme.white)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
