import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:path_provider/path_provider.dart';
import 'package:pro_video_editor/pro_video_editor.dart' as pve;

import 'video_cover_renderer.dart';

/// Video .mp4 del póster del Rewind: la animación se graba cuadro a cuadro
/// (PNG en una carpeta temporal) y el codificador nativo del teléfono los une
/// a 30 cuadros por segundo con `pro_video_editor` (`renderStopMotionToFile`,
/// Media3 en Android y AVFoundation en iOS; sin FFmpeg). En web no hay
/// codificador: allí se comparte la imagen.
class RewindVideo {
  RewindVideo._();

  static const fps = 30;

  /// Duración del video (la animación completa, más rápida que en la app).
  static const seconds = 20;

  /// 720×1280, como una historia; nítido y liviano para compartir.
  static const size = Size(720, 1280);

  /// Solo para tests: menos cuadros que los del video real.
  @visibleForTesting
  static int? debugFrameCount;

  static int get frameCount => debugFrameCount ?? fps * seconds;

  static bool get supported => VideoCoverRenderer.supported;

  /// Carpeta vacía para los cuadros de esta grabación.
  static Future<Directory> framesDir() async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/rewind_frames');
    if (await dir.exists()) await dir.delete(recursive: true);
    return dir.create(recursive: true);
  }

  static String framePath(Directory dir, int i) => '${dir.path}/f_${i.toString().padLeft(4, '0')}.png';

  /// Une los cuadros [frames] (rutas de PNG, en orden) en `[name].mp4` y
  /// devuelve su ruta. [onProgress] recibe 0–1.
  static Future<String> encode(
    List<String> frames, {
    required String name,
    void Function(double progress)? onProgress,
  }) async {
    final data = pve.StopMotionRenderData(
      frames: [for (final f in frames) pve.StopMotionFrame(image: pve.EditorLayerImage.file(f))],
      frameRate: fps.toDouble(),
      resolution: size,
      fit: pve.StopMotionFit.cover,
      bitrate: 8000000,
    );
    final tmp = await getTemporaryDirectory();
    final target = '${tmp.path}/$name.mp4';
    final old = File(target);
    if (await old.exists()) await old.delete();
    final sub = data.progressStream.listen((p) => onProgress?.call(p.progress.clamp(0.0, 1.0)));
    try {
      return await pve.ProVideoEditor.instance.renderStopMotionToFile(target, data);
    } finally {
      await sub.cancel();
    }
  }

  /// Borra los cuadros (ya no hacen falta una vez creado el video).
  static Future<void> clean(Directory? dir) async {
    if (dir == null) return;
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}
