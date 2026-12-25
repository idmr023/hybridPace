import 'dart:io';

import 'package:app_pasos/screens/rewind/activity_summary_screen.dart';
import 'package:app_pasos/services/rewind_video.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// «Guardar video en la galería» de punta a punta, con los plugins nativos
// simulados: se graban los cuadros del póster como PNG, se le pide al
// codificador un .mp4 a 30 fps con esos cuadros y ese .mp4 es el que se
// guarda en la galería. (El codificador real, Media3/AVFoundation, solo corre
// en el teléfono.)

Map<String, dynamic> _summary() => {
  'period': {'kind': 'month', 'year': 2026, 'month': 3, 'days': 31, 'label': 'marzo 2026'},
  'year': 2026,
  'name': 'Ana Torres',
  'records': const [],
  'timeline': [
    {
      'day': 2, 'kind': 'run', 'km': 8.0, 'sec': 2700, 'elevation': 30,
      'shape': [[0, 0], [0.5, 0.5], [1, 0]],
    },
  ],
};

void main() {
  late Directory tmp;
  MethodCall? encode;
  var pngFrames = 0;
  final gal = <MethodCall>[];

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('hp_video_');
    encode = null;
    pngFrames = 0;
    gal.clear();
    RewindVideo.debugFrameCount = 4;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async => tmp.path);
    messenger.setMockMethodCallHandler(const MethodChannel('pro_video_editor'), (call) async {
      if (call.method != 'renderStopMotion') return null;
      encode = call;
      final args = Map<String, dynamic>.from(call.arguments as Map);
      // Los cuadros existen y son PNG de verdad (firma 89 50 4E 47).
      for (final f in (args['frames'] as List).cast<Map>()) {
        final bytes = File(f['imagePath'] as String).readAsBytesSync();
        if (bytes.length > 1000 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) pngFrames++;
      }
      // Como el codificador: deja el .mp4 donde se le pidió.
      File(args['outputPath'] as String).writeAsBytesSync([0, 0, 0, 24, 102, 116, 121, 112]);
      return args['outputPath'];
    });
    messenger.setMockStreamHandler(const EventChannel('pro_video_editor_progress'), MockStreamHandler.inline(onListen: (_, _) {}));
    messenger.setMockMethodCallHandler(const MethodChannel('gal'), (call) async {
      gal.add(call);
      return call.method == 'hasAccess' || call.method == 'requestAccess' ? true : null;
    });
  });

  tearDown(() {
    RewindVideo.debugFrameCount = null;
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  testWidgets('guardar video: cuadros PNG → .mp4 a 30 fps → galería (álbum HybridPace)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 860));
    await tester.pumpWidget(MaterialApp(
      home: ActivitySummaryScreen(
        title: 'Resumen en video',
        now: DateTime(2026, 3, 15),
        duration: const Duration(seconds: 1),
        load: (kind, year, month) async => {'summary': _summary(), 'shareWithCoach': false},
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(find.text('Compartir'));
    await tester.pumpAndSettle();
    expect(find.text('Guardar video en la galería'), findsOneWidget);
    await tester.tap(find.text('Guardar video en la galería'));

    // La grabación espera cuadros reales (toImage, archivos): se alternan
    // cuadros de prueba con tiempo real hasta que se guarda.
    for (var i = 0; i < 200 && !gal.any((c) => c.method == 'putVideo'); i++) {
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
    await tester.pumpAndSettle();

    // El codificador recibió los 4 cuadros como archivos PNG, a 30 fps, 720×1280, en .mp4.
    expect(encode, isNotNull, reason: 'no se llamó al codificador');
    final args = Map<String, dynamic>.from(encode!.arguments as Map);
    final frames = (args['frames'] as List).cast<Map>();
    expect(frames, hasLength(4));
    expect(pngFrames, 4, reason: 'los cuadros deben ser PNG del póster');
    expect(args['frameRate'], 30);
    expect(args['width'], 720);
    expect(args['height'], 1280);
    expect(args['outputFormat'], 'mp4');
    final out = args['outputPath'] as String;
    expect(out, endsWith('hybridpace_resumen_2026_03.mp4'));
    for (final f in frames) {
      expect(f['imagePath'], endsWith('.png'));
    }

    // Se guardó ese .mp4 en la galería, con putVideo (no como imagen).
    final put = gal.singleWhere((c) => c.method == 'putVideo');
    expect((put.arguments as Map)['path'], out);
    expect((put.arguments as Map)['album'], 'HybridPace');
    expect(gal.where((c) => c.method == 'putImage' || c.method == 'putImageBytes'), isEmpty);
    expect(find.text('Video guardado en la galería (álbum HybridPace)'), findsOneWidget);
    // Los cuadros temporales se borraron.
    expect(Directory('${tmp.path}/rewind_frames').existsSync(), isFalse);
    expect(tester.takeException(), isNull);
  });
}
