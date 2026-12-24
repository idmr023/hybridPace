import 'dart:ui';

/// Recorte cuadrado de una imagen que se mueve y se acerca dentro de un visor
/// cuadrado (logo del club). Lógica pura: la usan la vista previa y la
/// exportación, así lo que se ve es lo que se guarda.
///
/// Con `zoom` 1 la imagen cubre justo el visor (su lado corto = lado del
/// visor). `offset` es cuánto se movió el centro de la imagen, en píxeles del
/// visor.
class SquareCrop {
  static const minZoom = 1.0;
  static const maxZoom = 4.0;

  /// Píxeles de pantalla por píxel de imagen.
  static double scale(Size image, double viewport, double zoom) => viewport / image.shortestSide * zoom;

  /// [offset] limitado para que la imagen siempre cubra todo el visor.
  static Offset clampOffset(Size image, double viewport, double zoom, Offset offset) {
    final k = scale(image, viewport, zoom);
    final maxX = (image.width * k - viewport) / 2;
    final maxY = (image.height * k - viewport) / 2;
    return Offset(offset.dx.clamp(-maxX, maxX).toDouble(), offset.dy.clamp(-maxY, maxY).toDouble());
  }

  /// Zona de la imagen (en sus píxeles) que queda dentro del visor.
  static Rect sourceRect(Size image, double viewport, double zoom, Offset offset) {
    final k = scale(image, viewport, zoom);
    final o = clampOffset(image, viewport, zoom, offset);
    final side = viewport / k;
    final left = (image.width - side) / 2 - o.dx / k;
    final top = (image.height - side) / 2 - o.dy / k;
    return Rect.fromLTWH(left, top, side, side);
  }
}
