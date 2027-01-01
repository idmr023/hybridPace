import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/theme.dart';
import '../../services/rewind_video.dart';
import '../../services/poster_log.dart';

/// Compartir el póster animado (Rewind y resumen en video): video .mp4
/// grabado cuadro a cuadro, guardarlo en la galería o la imagen. La pantalla
/// pone [shareKey] en un `RepaintBoundary` alrededor del póster y, mientras
/// [recPoster] no sea null, dibuja el póster con ese avance (es lo que se graba).
mixin PosterShare<T extends StatefulWidget> on State<T> {
  final shareKey = GlobalKey();
  bool sharing = false;

  /// Grabando el video: avance de la animación que se está grabando (null =
  /// sin grabar), avance total (0–1) y qué está haciendo ('' = nada).
  double? recPoster;
  double recProgress = 0;
  String recStage = '';
  bool _recCancel = false;

  bool get recording => recStage.isNotEmpty;

  /// Hay póster animado (si no, solo imagen).
  bool get canShareVideo;

  /// Nombre de los archivos sin extensión («hybridpace_rewind_2026»).
  String get shareName;

  /// Texto que acompaña al compartir.
  String get shareText;

  void cancelRecording() => setState(() => _recCancel = true);

  /// Compartir: con salidas y en el teléfono se ofrece el video (lo que se ve
  /// en la app, fluido) además de la imagen; si no, directo la imagen.
  Future<void> sharePoster() async {
    if (sharing) return;
    if (!canShareVideo || !RewindVideo.supported) return _shareImage();
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.surface,
      builder:
          (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.movie_outlined),
                  title: const Text('Compartir video'),
                  subtitle: const Text(
                    'La animación completa, para historias y reels',
                  ),
                  onTap: () => Navigator.pop(ctx, 'video'),
                ),
                ListTile(
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('Guardar video en la galería'),
                  onTap: () => Navigator.pop(ctx, 'save'),
                ),
                ListTile(
                  leading: const Icon(Icons.image_outlined),
                  title: const Text('Compartir imagen'),
                  onTap: () => Navigator.pop(ctx, 'image'),
                ),
              ],
            ),
          ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'image') return _shareImage();
    final path = await _recordVideo();
    if (path == null || !mounted) return;
    try {
      if (choice == 'save') {
        if (!await Gal.hasAccess(toAlbum: true)) {
          await Gal.requestAccess(toAlbum: true);
        }
        await Gal.putVideo(path, album: 'HybridPace');
        PosterLog.made();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Video guardado en la galería (álbum HybridPace)'),
            ),
          );
        }
      } else {
        await Share.shareXFiles([
          XFile(path, mimeType: 'video/mp4', name: '$shareName.mp4'),
        ], text: shareText);
        PosterLog.made();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No se pudo ${choice == 'save' ? 'guardar' : 'compartir'}: $e',
            ),
          ),
        );
      }
    }
  }

  /// Graba la animación del póster cuadro a cuadro (se ve en pantalla mientras
  /// tanto) y la convierte en .mp4. null si se canceló o falló.
  Future<String?> _recordVideo() async {
    setState(() {
      sharing = true;
      _recCancel = false;
      recPoster = 0;
      recProgress = 0;
      recStage = 'Grabando';
    });
    Directory? dir;
    try {
      dir = await RewindVideo.framesDir();
      final total = RewindVideo.frameCount;
      final frames = <String>[];
      for (var f = 0; f < total; f++) {
        if (_recCancel || !mounted) return null;
        setState(() {
          recPoster = f / (total - 1);
          recProgress = 0.85 * f / total;
        });
        await WidgetsBinding.instance.endOfFrame;
        final boundary =
            shareKey.currentContext?.findRenderObject()
                as RenderRepaintBoundary?;
        if (boundary == null) return null;
        final image = await boundary.toImage(
          pixelRatio: (RewindVideo.size.width / boundary.size.width).clamp(
            1.0,
            8.0,
          ),
        );
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (data == null) return null;
        final path = RewindVideo.framePath(dir, f);
        await File(path).writeAsBytes(data.buffer.asUint8List(), flush: false);
        frames.add(path);
      }
      if (!mounted || _recCancel) return null;
      setState(() {
        recStage = 'Creando video';
        recPoster = null; // el póster vuelve a quedarse quieto
      });
      return await RewindVideo.encode(
        frames,
        name: shareName,
        onProgress: (p) {
          if (mounted) setState(() => recProgress = 0.85 + 0.15 * p);
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo crear el video: $e')),
        );
      }
      return null;
    } finally {
      await RewindVideo.clean(dir);
      if (mounted) {
        setState(() {
          sharing = false;
          recPoster = null;
          recStage = '';
        });
      }
    }
  }

  Future<void> _shareImage() async {
    if (sharing) return;
    setState(() => sharing = true);
    try {
      final boundary =
          shareKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      // 1080 px de ancho, como una historia de Instagram.
      final image = await boundary.toImage(
        pixelRatio: (1080 / boundary.size.width).clamp(1.0, 8.0),
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) return;
      await Share.shareXFiles([
        XFile.fromData(
          data.buffer.asUint8List(),
          mimeType: 'image/png',
          name: '$shareName.png',
        ),
      ], text: shareText);
      PosterLog.made();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo compartir: $e')));
      }
    } finally {
      if (mounted) setState(() => sharing = false);
    }
  }
}

/// Barra de avance mientras se graba el video, con «Cancelar».
class PosterRecordingBar extends StatelessWidget {
  final String stage;
  final double progress;
  final VoidCallback? onCancel;

  const PosterRecordingBar({
    super.key,
    required this.stage,
    required this.progress,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$stage… ${(progress * 100).round()} %',
                style: AppTheme.mono(size: 12, weight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: progress, minHeight: 4),
            ],
          ),
        ),
        const SizedBox(width: 12),
        TextButton(onPressed: onCancel, child: const Text('Cancelar')),
      ],
    );
  }
}
