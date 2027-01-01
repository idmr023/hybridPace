import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/app_features.dart';
import '../models/user.dart';
import '../services/run_features_api.dart';
import '../services/today_live.dart';
import 'motion.dart';

/// Qué se puede anotar desde la barra: la palabra que usaría cualquiera y el
/// lugar de [AppPlaces] que abre. «Agua» no abre nada: se anota al tocarla.
const _options = <(String, String, IconData)>[
  ('log', 'Una carrera', Icons.directions_run),
  ('gym', 'Gimnasio', Icons.fitness_center),
  ('nutrition', 'Comida', Icons.restaurant),
  ('water', 'Un vaso de agua', Icons.local_drink_outlined),
  ('body', 'Mi peso', Icons.monitor_weight_outlined),
  ('coach', 'Cómo me siento', Icons.sentiment_satisfied_alt_outlined),
  ('upload', 'De mi reloj', Icons.watch_outlined),
];

List<(String, String, IconData)> quickAddOptions(User? user) => [
      for (final o in _options)
        if (switch (o.$1) {
          'log' || 'upload' => user?.usesSports ?? true,
          'gym' => user?.uses(AppFeature.gym) ?? true,
          'nutrition' || 'water' => user?.uses(AppFeature.nutrition) ?? true,
          'body' => user?.uses(AppFeature.body) ?? true,
          _ => true,
        })
          // Quien solo va en bici o nada no anota «una carrera».
          if (o.$1 == 'log' && !(user?.uses(AppFeature.run) ?? true) && !(user?.uses(AppFeature.trail) ?? true)) (o.$1, 'Mi deporte', Icons.timer_outlined) else o,
    ];

/// «Anotar»: lo que se apunta casi a diario, a dos toques desde cualquier
/// pestaña. Devuelve el id elegido.
Future<String?> showQuickAdd(BuildContext context, User? user) => showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => QuickAddSheet(options: quickAddOptions(user)),
    );

class QuickAddSheet extends StatelessWidget {
  final List<(String, String, IconData)> options;
  const QuickAddSheet({super.key, required this.options});

  @override
  Widget build(BuildContext context) {
    final one = MediaQuery.textScalerOf(context).scale(16) > 21 || MediaQuery.sizeOf(context).width < 340;
    final columns = one ? 1 : 2;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Semantics(header: true, child: Text('¿Qué quieres anotar?', style: AppTheme.headlineLarge)),
          const SizedBox(height: 16),
          for (var i = 0; i < options.length; i += columns)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Appear(
                index: i ~/ columns,
                child: Row(children: [
                  // Si sobra una, ocupa todo el ancho.
                  for (var j = i; j < i + columns && j < options.length; j++) ...[
                    if (j > i) const SizedBox(width: 10),
                    Expanded(child: _tile(context, options[j])),
                  ],
                ]),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _tile(BuildContext context, (String, String, IconData) o) => PressScale(
        child: OutlinedButton(
          key: ValueKey('add-${o.$1}'),
          style: OutlinedButton.styleFrom(
            backgroundColor: AppTheme.surface,
            side: BorderSide(color: AppTheme.border),
            minimumSize: const Size.fromHeight(72),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            textStyle: const TextStyle(fontFamily: AppTheme.fontFamily, fontSize: 16.5, height: 1.2, fontWeight: FontWeight.w700),
          ),
          onPressed: () => Navigator.pop(context, o.$1),
          child: Row(children: [Icon(o.$3, size: 28, color: AppTheme.primary), const SizedBox(width: 12), Expanded(child: Text(o.$2))]),
        ),
      );
}

/// Anota un vaso de agua en el día de hoy, con «Deshacer».
Future<void> addWater(ScaffoldMessengerState messenger, {RunFeaturesApi? api}) async {
  final server = api ?? RunFeaturesApi.instance;
  final day = TodayLive.dayKey(DateTime.now());
  Future<Map<String, dynamic>> add(int ml) => server.post('/nutrition/days/$day/water?tz=${RunFeaturesApi.tzOffsetMin}', {'ml': ml});
  const failed = SnackBar(content: Text('No se pudo anotar el agua. Revisa tu internet y prueba otra vez.'));
  try {
    final r = await add(250);
    final ml = (r['waterMl'] as num? ?? 250).toInt();
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(ml <= 250 ? 'Anotado: tu primer vaso de agua de hoy' : 'Anotado. Hoy llevas ${waterWords(ml)} de agua'),
      action: SnackBarAction(
        label: 'Deshacer',
        onPressed: () => add(-250).then<void>((_) {}, onError: (Object _) => messenger.showSnackBar(failed)),
      ),
    ));
  } catch (e) {
    debugPrint('[QuickAdd] $e');
    messenger.showSnackBar(failed);
  }
}

/// 750 → "750 ml"; 1250 → "1,25 litros"; 1000 → "1 litro".
String waterWords(int ml) {
  if (ml < 1000) return '$ml ml';
  final l = (ml / 1000).toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '').replaceFirst('.', ',');
  return l == '1' ? '1 litro' : '$l litros';
}
