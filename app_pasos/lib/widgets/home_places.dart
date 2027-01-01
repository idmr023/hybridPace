import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../screens/main_shell.dart';
import '../screens/search_screen.dart';
import '../services/app_places.dart';
import '../services/summit_live.dart';
import '../services/today_live.dart';

/// «Lo que más usas» (se llena solo, con lo que abres en este celular) y el
/// botón para buscar todo lo demás.
class HomePlaces extends StatefulWidget {
  const HomePlaces({super.key});

  @override
  State<HomePlaces> createState() => _HomePlacesState();
}

class _HomePlacesState extends State<HomePlaces> {
  // Se lee una vez por apertura: los botones no cambian de sitio en uso.
  List<String> _uses = const [];

  @override
  void initState() {
    super.initState();
    PlaceUses.load().then((u) {
      if (mounted) setState(() => _uses = u);
    });
  }

  Future<void> _open(AppPlace p) async {
    await p.open(context);
    TodayLive.instance.refresh();
    SummitLive.instance.refresh();
  }

  Future<void> _search() async {
    final p = await Navigator.of(context).push<AppPlace>(MaterialPageRoute(builder: (_) => const SearchScreen()));
    if (p != null && mounted) await _open(p);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider?>()?.user;
    final tabs = MainShell.visibleTabs(user, wide: false);
    final places = PlaceUses.top(_uses, user, hidden: {
      'summit', // ya tiene su tarjeta
      'coach', // su botón está en todas las pestañas
      for (final p in AppPlaces.all) if (p.tab != null && tabs.contains(p.tab)) p.id,
    });
    final rows = MediaQuery.textScalerOf(context).scale(16) > 21 || MediaQuery.sizeOf(context).width < 340;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (places.isNotEmpty) ...[
          Semantics(header: true, child: Text(_uses.length < 3 ? 'Accesos rápidos' : 'Lo que más usas', style: AppTheme.titleLarge)),
          const SizedBox(height: 10),
          if (rows)
            for (final p in places) Padding(padding: const EdgeInsets.only(bottom: 10), child: _tile(p, row: true))
          else
            Row(children: [
              for (final (i, p) in places.indexed) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: _tile(p))],
            ]),
          SizedBox(height: rows ? 0 : 10),
        ],
        OutlinedButton.icon(
          key: const ValueKey('home-search'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(60),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            textStyle: const TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 18, fontWeight: FontWeight.w600),
          ),
          onPressed: _search,
          icon: Icon(Icons.search, size: 26, color: AppTheme.primary),
          label: const Text('Buscar otra cosa'),
        ),
      ]),
    );
  }

  Widget _tile(AppPlace p, {bool row = false}) {
    final icon = Icon(p.icon, size: 30, color: AppTheme.primary);
    const style = TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 16, fontWeight: FontWeight.w600);
    return OutlinedButton(
      key: ValueKey('home-place-${p.id}'),
      style: OutlinedButton.styleFrom(
        backgroundColor: AppTheme.surface,
        side: BorderSide(color: AppTheme.border),
        minimumSize: Size.fromHeight(row ? 60 : 96),
        padding: EdgeInsets.symmetric(horizontal: row ? 18 : 4, vertical: 12),
        textStyle: style,
      ),
      onPressed: () => _open(p),
      child: row
          ? Row(children: [icon, const SizedBox(width: 14), Expanded(child: Text(p.short))])
          : Column(mainAxisSize: MainAxisSize.min, children: [
              icon,
              const SizedBox(height: 10),
              FittedBox(fit: BoxFit.scaleDown, child: Text(p.short, maxLines: 1)),
            ]),
    );
  }
}
