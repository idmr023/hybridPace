import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../widgets/ui_kit.dart';
import '../rewind/activity_summary_screen.dart';
import '../rewind/rewind_screen.dart';
import '../routes/gpx_viewer_screen.dart';
import '../routes/routes_screen.dart';

/// Crear afiches: todo lo que se hace para compartir, en un solo lugar.
/// Fotos (portada de una carrera, dibujo de una ruta) y videos (resumen del
/// mes o del año y el Rewind), con un filtro arriba.
class PostersScreen extends StatefulWidget {
  /// 'all' | 'photo' | 'video'
  final String initialFilter;

  /// Solo para tests: sin el Rewind (que pide al servidor).
  final bool showRewind;

  const PostersScreen({super.key, this.initialFilter = 'all', this.showRewind = true});

  @override
  State<PostersScreen> createState() => _PostersScreenState();
}

class _PostersScreenState extends State<PostersScreen> {
  late String _filter = widget.initialFilter;

  @override
  Widget build(BuildContext context) {
    final photos = _filter != 'video';
    final videos = _filter != 'photo';
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Crear afiches')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(spacing: 8, children: [
              for (final f in const [('all', 'Todo'), ('photo', 'Fotos'), ('video', 'Videos')])
                ChoiceChip(
                  key: ValueKey('posters-${f.$1}'),
                  label: Text(f.$2),
                  selected: _filter == f.$1,
                  onSelected: (_) => setState(() => _filter = f.$1),
                ),
            ]),
          ),
          if (photos) ...[
            const SectionLabel('Fotos'),
            RowGroup(children: [
              NavRow(
                icon: Icons.auto_awesome_outlined,
                title: 'Portada de una carrera',
                subtitle: 'Tu recorrido, tiempo y ritmo, listos para historias',
                onTap: () => pushScreen(context, const RoutesScreen()),
              ),
              NavRow(
                icon: Icons.gesture,
                title: 'Dibujo de una ruta',
                subtitle: 'Abre un .gpx y compártelo como imagen',
                onTap: () => pushScreen(context, const GpxViewerScreen()),
              ),
            ]),
          ],
          if (videos) ...[
            const SectionLabel('Videos'),
            RowGroup(children: [
              NavRow(
                icon: Icons.movie_outlined,
                title: 'Resumen del mes o del año',
                subtitle: 'Animado, en video o imagen, con todas tus salidas',
                onTap: () => pushScreen(context, ActivitySummaryScreen.mine()),
              ),
            ]),
            // Diciembre y enero: el Rewind del año (solo si hubo actividad).
            if (widget.showRewind) const RewindEntry(compact: true),
          ],
        ],
      ),
    );
  }
}
