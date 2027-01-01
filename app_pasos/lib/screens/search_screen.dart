import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../services/app_places.dart';

/// Todo lo que hay en la app, en grupos, y una caja para escribir lo que
/// buscas con tus palabras («kilos», «dieta», «colores»). Devuelve el
/// [AppPlace] elegido: lo abre quien la llamó, que sí está dentro de las
/// pestañas.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _pick(AppPlace p) => Navigator.pop(context, p);

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider?>()?.user;
    final query = _text.text.trim();
    final found = AppPlaces.search(query, user);
    return Scaffold(
      appBar: AppBar(title: const Text('¿Qué buscas?')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          TextField(
            key: const ValueKey('search-box'),
            controller: _text,
            textInputAction: TextInputAction.search,
            style: TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 19, color: AppTheme.white),
            decoration: InputDecoration(
              hintText: 'Escribe: kilos, amigos, video',
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              prefixIcon: Icon(Icons.search, size: 26, color: AppTheme.primary),
              suffixIcon: query.isEmpty ? null : IconButton(tooltip: 'Borrar', icon: const Icon(Icons.close), onPressed: () => setState(_text.clear)),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (found.length == 1) _pick(found.first);
            },
          ),
          const SizedBox(height: 8),
          if (query.length < 2)
            for (final g in PlaceGroup.values) ..._group(g, [for (final p in AppPlaces.visible(user)) if (p.group == g) p])
          else if (found.isNotEmpty)
            for (final p in found) Padding(padding: const EdgeInsets.only(top: 10), child: _result(p))
          else ...[
            const SizedBox(height: 16),
            Text('No encontramos «$query».', style: AppTheme.headlineMedium),
            const SizedBox(height: 6),
            Text('Prueba con otra palabra, o pregúntale al coach.', style: AppTheme.bodyLarge.copyWith(fontSize: 17)),
            const SizedBox(height: 16),
            _result(AppPlaces.byId('coach')),
          ],
        ],
      ),
    );
  }

  List<Widget> _group(PlaceGroup g, List<AppPlace> places) {
    if (places.isEmpty) return const [];
    final columns = MediaQuery.textScalerOf(context).scale(16) > 21 || MediaQuery.sizeOf(context).width < 340 ? 1 : 2;
    return [
      Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Semantics(header: true, child: Text(g.label, style: AppTheme.headlineMedium)),
      ),
      for (var i = 0; i < places.length; i += columns)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var j = i; j < i + columns; j++) ...[
                if (j > i) const SizedBox(width: 8),
                Expanded(child: j < places.length ? _tile(places[j]) : const SizedBox()),
              ],
            ]),
          ),
        ),
    ];
  }

  Widget _tile(AppPlace p) => OutlinedButton(
        key: ValueKey('place-${p.id}'),
        style: OutlinedButton.styleFrom(
          backgroundColor: AppTheme.surface,
          side: BorderSide(color: AppTheme.border),
          minimumSize: const Size(48, 60),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          textStyle: const TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 16, height: 1.2, fontWeight: FontWeight.w600),
        ),
        onPressed: () => _pick(p),
        child: Row(children: [
          Icon(p.icon, size: 22, color: AppTheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(p.title)),
        ]),
      );

  Widget _result(AppPlace p) {
    return Semantics(
      button: true,
      child: Material(
        key: ValueKey('result-${p.id}'),
        color: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: AppTheme.corners, side: BorderSide(color: AppTheme.border)),
        child: InkWell(
          borderRadius: AppTheme.corners,
          onTap: () => _pick(p),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Icon(p.icon, size: 28, color: AppTheme.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.title, style: AppTheme.titleLarge.copyWith(fontSize: 18)),
                  const SizedBox(height: 2),
                  Text(p.hint, style: AppTheme.bodyLarge),
                ]),
              ),
              Icon(Icons.chevron_right, color: AppTheme.darkGrey),
            ]),
          ),
        ),
      ),
    );
  }
}
