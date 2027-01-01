import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/theme.dart';
import '../../models/summit.dart';
import '../../widgets/summit_3d_view.dart';
import '../../utils/summit_text.dart';
import '../../services/poster_log.dart';
import '../run_features/rf_common.dart';

/// Mi cumbre como imagen vertical (1080 × 1920) para historias.
class SummitShareScreen extends StatefulWidget {
  final SummitState data;
  const SummitShareScreen({super.key, required this.data});

  @override
  State<SummitShareScreen> createState() => _SummitShareScreenState();
}

class _SummitShareScreenState extends State<SummitShareScreen> with AlwaysDark {
  final _key = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final boundary = _key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 1080 / boundary.size.width);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) return;
      await Share.shareXFiles(
        [XFile.fromData(data.buffer.asUint8List(), mimeType: 'image/png', name: 'hybridpace-cumbre.png')],
        text: 'Hice cumbre en ${widget.data.mountain.name} entrenando con HybridPace',
      );
      PosterLog.made();
    } catch (e) {
      if (mounted) rfSnack(context, 'No se pudo compartir: ${rfError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Mi cumbre')),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              child: FittedBox(child: RepaintBoundary(key: _key, child: SummitPoster(data: widget.data))),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('summitShareNow'),
                onPressed: _busy ? null : _share,
                icon: const Icon(Icons.ios_share),
                label: Text(_busy ? 'Preparando…' : 'Compartir o guardar'),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// El afiche: la montaña con mi avatar y su bandera. Lienzo fijo de 360 × 640 con
/// los colores de siempre, igual en cualquier pantalla y tema.
class SummitPoster extends StatelessWidget {
  final SummitState data;
  const SummitPoster({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    const c = AppPalette.classic;
    final m = data.mountain;
    final me = data.me;
    return MediaQuery.withNoTextScaling(
      child: Container(
        width: 360,
        height: 640,
        color: c.background,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('HICE CUMBRE', style: AppTheme.mono(size: 13, weight: FontWeight.w700, color: AppTheme.brand)),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(m.name, style: AppTheme.headlineLarge.copyWith(fontSize: 34, color: c.text)),
              ),
              const SizedBox(height: 4),
              Text('${m.place} · ${summitMeters(m.summitM)} m', style: AppTheme.bodyMedium.copyWith(color: c.textSoft)),
            ]),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => SummitMountain3D(
                mountain: m,
                climbers: [for (final x in data.climbers) if (x.isMe) x],
                onTap: (_) {},
                height: box.maxHeight,
                still: true,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 26),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(me?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.titleLarge.copyWith(color: c.text)),
                  const SizedBox(height: 2),
                  Text(data.climbers.length > 1 && me != null ? 'Puesto ${me.position} de ${data.climbers.length} en la expedición' : 'Subido entrenando', style: AppTheme.bodySmall.copyWith(color: c.textSoft)),
                ]),
              ),
              const SizedBox(width: 12),
              Text('HYBRIDPACE', style: AppTheme.mono(size: 10, weight: FontWeight.w700, color: c.textSoft)),
            ]),
          ),
        ]),
      ),
    );
  }
}
