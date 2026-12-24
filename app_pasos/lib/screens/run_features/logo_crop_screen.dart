import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../utils/square_crop.dart';
import '../../widgets/neon_button.dart';

/// Recorta en cuadrado la imagen elegida para el logo del club: se arrastra
/// para encuadrar y se acerca con dos dedos o con la barra. Devuelve (con
/// `Navigator.pop`) un PNG cuadrado de [LogoCropScreen.outputSize] px.
class LogoCropScreen extends StatefulWidget {
  /// Imagen original (JPG, PNG, WebP…).
  final Uint8List bytes;

  const LogoCropScreen({super.key, required this.bytes});

  static const outputSize = 512;

  /// PNG cuadrado con la zona [source] de [image].
  static Future<Uint8List> render(ui.Image image, Rect source, {int size = outputSize}) async {
    final recorder = ui.PictureRecorder();
    final side = size.toDouble();
    Canvas(recorder).drawImageRect(image, source, Rect.fromLTWH(0, 0, side, side), Paint()..filterQuality = FilterQuality.high);
    final picture = recorder.endRecording();
    final out = await picture.toImage(size, size);
    picture.dispose();
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    out.dispose();
    return data!.buffer.asUint8List();
  }

  @override
  State<LogoCropScreen> createState() => _LogoCropScreenState();
}

class _LogoCropScreenState extends State<LogoCropScreen> {
  ui.Image? _image;
  bool _failed = false;
  bool _saving = false;
  double _zoom = SquareCrop.minZoom;
  Offset _offset = Offset.zero;
  double _zoomAtStart = SquareCrop.minZoom;
  double _viewport = 1;

  Size get _size => Size(_image!.width.toDouble(), _image!.height.toDouble());

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) return frame.image.dispose();
      setState(() => _image = frame.image);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _setZoom(double zoom) {
    setState(() {
      _zoom = zoom.clamp(SquareCrop.minZoom, SquareCrop.maxZoom).toDouble();
      _offset = SquareCrop.clampOffset(_size, _viewport, _zoom, _offset);
    });
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    setState(() {
      _zoom = (_zoomAtStart * d.scale).clamp(SquareCrop.minZoom, SquareCrop.maxZoom).toDouble();
      _offset = SquareCrop.clampOffset(_size, _viewport, _zoom, _offset + d.focalPointDelta);
    });
  }

  Future<void> _done() async {
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final png = await LogoCropScreen.render(_image!, SquareCrop.sourceRect(_size, _viewport, _zoom, _offset));
    navigator.pop(png);
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Recortar logo')),
      body: SafeArea(
        child: _failed
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('No se pudo abrir esa imagen. Prueba con un JPG o PNG.', style: AppTheme.bodyMedium, textAlign: TextAlign.center),
                ),
              )
            : image == null
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Column(
                      children: [
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, box) {
                              _viewport = box.biggest.shortestSide.clamp(1, 420).toDouble();
                              return Center(
                                child: Semantics(
                                  label: 'Encuadre del logo. Arrastra para mover la imagen.',
                                  child: GestureDetector(
                                    key: const ValueKey('logo-crop-area'),
                                    onScaleStart: (_) => _zoomAtStart = _zoom,
                                    onScaleUpdate: _saving ? null : _onScaleUpdate,
                                    child: Container(
                                      width: _viewport,
                                      height: _viewport,
                                      foregroundDecoration: BoxDecoration(
                                        border: Border.all(color: AppTheme.primary, width: 2),
                                        borderRadius: AppTheme.corners,
                                      ),
                                      child: ClipRRect(
                                        borderRadius: AppTheme.corners,
                                        child: CustomPaint(
                                          painter: _CropPainter(image, SquareCrop.sourceRect(_size, _viewport, _zoom, _offset)),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text('Arrastra para encuadrar. Así se verá el logo.', style: AppTheme.bodySmall),
                        Row(
                          children: [
                            const Icon(Icons.zoom_out, size: 20, color: AppTheme.grey),
                            Expanded(
                              child: Slider(
                                value: _zoom,
                                min: SquareCrop.minZoom,
                                max: SquareCrop.maxZoom,
                                label: 'Acercar',
                                semanticFormatterCallback: (v) => 'Zoom ${v.toStringAsFixed(1)}',
                                onChanged: _saving ? null : _setZoom,
                              ),
                            ),
                            const Icon(Icons.zoom_in, size: 20, color: AppTheme.grey),
                          ],
                        ),
                        const SizedBox(height: 8),
                        NeonButton(label: 'Usar este recorte', icon: Icons.check, onPressed: _done, isLoading: _saving),
                      ],
                    ),
                  ),
      ),
    );
  }
}

class _CropPainter extends CustomPainter {
  final ui.Image image;
  final Rect source;
  const _CropPainter(this.image, this.source);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(image, source, Offset.zero & size, Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_CropPainter old) => old.image != image || old.source != source;
}
