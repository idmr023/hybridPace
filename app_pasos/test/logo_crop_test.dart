import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:app_pasos/screens/run_features/logo_crop_screen.dart';
import 'package:app_pasos/utils/square_crop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Imagen de prueba: mitad izquierda roja, mitad derecha azul.
Future<ui.Image> _twoHalves(int w, int h) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(Rect.fromLTWH(0, 0, w / 2, h.toDouble()), Paint()..color = const Color(0xFFFF0000));
  canvas.drawRect(Rect.fromLTWH(w / 2, 0, w / 2, h.toDouble()), Paint()..color = const Color(0xFF0000FF));
  return recorder.endRecording().toImage(w, h);
}

Future<Uint8List> _png(ui.Image image) async => (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();

Future<ui.Image> _decode(Uint8List bytes) async => (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;

void main() {
  const wide = Size(400, 200); // apaisada
  const tall = Size(200, 400);

  test('sin mover: cuadrado centrado con el lado corto de la imagen', () {
    expect(SquareCrop.sourceRect(wide, 300, 1, Offset.zero), const Rect.fromLTWH(100, 0, 200, 200));
    expect(SquareCrop.sourceRect(tall, 300, 1, Offset.zero), const Rect.fromLTWH(0, 100, 200, 200));
    expect(SquareCrop.sourceRect(const Size(500, 500), 300, 1, Offset.zero), const Rect.fromLTWH(0, 0, 500, 500));
  });

  test('arrastrar mueve el encuadre, sin salirse de la imagen', () {
    // Arrastrar la imagen a la derecha muestra su parte izquierda.
    expect(SquareCrop.sourceRect(wide, 300, 1, const Offset(150, 0)).left, 0);
    expect(SquareCrop.sourceRect(wide, 300, 1, const Offset(-150, 0)).left, 200);
    // Más allá del borde se queda en el borde.
    expect(SquareCrop.sourceRect(wide, 300, 1, const Offset(9999, 9999)), const Rect.fromLTWH(0, 0, 200, 200));
    expect(SquareCrop.clampOffset(wide, 300, 1, const Offset(0, 50)), Offset.zero);
  });

  test('acercar achica la zona recortada y deja moverse en ambos ejes', () {
    final r = SquareCrop.sourceRect(wide, 300, 2, Offset.zero);
    expect(r, const Rect.fromLTWH(150, 50, 100, 100));
    for (final zoom in [1.0, 1.7, 4.0]) {
      for (final offset in [Offset.zero, const Offset(500, -500), const Offset(-37, 12)]) {
        final s = SquareCrop.sourceRect(wide, 300, zoom, offset);
        expect(s.width, closeTo(s.height, 1e-9));
        expect(s.left >= -1e-9 && s.top >= -1e-9 && s.right <= wide.width + 1e-9 && s.bottom <= wide.height + 1e-9, isTrue);
      }
    }
  });

  testWidgets('exporta un PNG cuadrado de 512 px con la zona elegida', (tester) async {
    await tester.runAsync(() async {
      final image = await _twoHalves(400, 200);
      // Encuadre pegado a la izquierda: todo rojo.
      final left = await _decode(await LogoCropScreen.render(image, SquareCrop.sourceRect(wide, 300, 1, const Offset(150, 0))));
      expect((left.width, left.height), (512, 512));
      final px = (await left.toByteData())!;
      expect((px.getUint8(0), px.getUint8(2)), (255, 0));
      // Centrado: izquierda roja, derecha azul.
      final center = (await (await _decode(await LogoCropScreen.render(image, SquareCrop.sourceRect(wide, 300, 1, Offset.zero)))).toByteData())!;
      final last = (511 * 512 + 511) * 4;
      expect((center.getUint8(0), center.getUint8(2)), (255, 0));
      expect((center.getUint8(last), center.getUint8(last + 2)), (0, 255));
    });
  });

  testWidgets('pantalla: arrastrar y «Usar este recorte» devuelve el PNG', (tester) async {
    late Uint8List source;
    await tester.runAsync(() async => source = await _png(await _twoHalves(400, 200)));
    Uint8List? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await Navigator.of(context).push<Uint8List>(
            MaterialPageRoute(builder: (_) => LogoCropScreen(bytes: source)),
          ),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('Usar este recorte'), findsOneWidget);

    // Arrastra la imagen del todo a la derecha: queda la mitad roja.
    await tester.drag(find.byKey(const ValueKey('logo-crop-area')), const Offset(600, 0));
    await tester.pump();
    await tester.tap(find.text('Usar este recorte'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    await tester.runAsync(() async {
      final out = await _decode(result!);
      expect((out.width, out.height), (512, 512));
      final px = (await out.toByteData())!;
      // También el lado derecho es rojo (el último píxel se mezcla con el vecino al escalar).
      final right = (256 * 512 + 500) * 4;
      expect((px.getUint8(right), px.getUint8(right + 2)), (255, 0));
    });
  });

  testWidgets('pantalla: un archivo que no es imagen avisa en vez de fallar', (tester) async {
    await tester.pumpWidget(MaterialApp(home: LogoCropScreen(bytes: Uint8List.fromList(List.filled(64, 7)))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo abrir esa imagen'), findsOneWidget);
    expect(find.text('Usar este recorte'), findsNothing);
  });
}
