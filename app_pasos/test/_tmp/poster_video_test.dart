import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:app_pasos/screens/rewind/rewind_poster.dart';
import 'package:app_pasos/utils/rewind_slides.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    final bytes = File('assets/fonts/$f').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

Map<String, dynamic> _demo() {
  final rnd = math.Random(7);
  final timeline = <Map<String, dynamic>>[];
  for (var i = 0; i < 140; i++) {
    final km = 4 + rnd.nextDouble() * 14;
    final kind = rnd.nextInt(4);
    final rot = rnd.nextDouble() * math.pi;
    final pts = <List<double>>[];
    for (var j = 0; j < 40; j++) {
      final t = j / 39 * 2 * math.pi;
      double x, y;
      if (kind == 0) {
        x = math.cos(t) * (0.85 + 0.15 * rnd.nextDouble());
        y = math.sin(t) * 0.7;
      } else if (kind == 1) {
        x = (j < 20 ? j / 20 : (40 - j) / 20) * 2 - 1;
        y = math.sin(t * 3) * 0.3 + rnd.nextDouble() * 0.1;
      } else if (kind == 2) {
        x = math.cos(t) * 0.6 + math.cos(t * 3) * 0.3;
        y = math.sin(t) * 0.8;
      } else {
        final s = j / 39;
        x = s < 0.25 ? -1 + s * 8 : (s < 0.5 ? 1 : (s < 0.75 ? 1 - (s - 0.5) * 8 : -1));
        y = s < 0.25 ? -0.7 : (s < 0.5 ? -0.7 + (s - 0.25) * 5.6 : (s < 0.75 ? 0.7 : 0.7 - (s - 0.75) * 5.6));
      }
      pts.add([x * math.cos(rot) - y * math.sin(rot), x * math.sin(rot) + y * math.cos(rot)]);
    }
    timeline.add({'day': (i * 2.6).floor(), 'kind': 'run', 'km': km, 'sec': (km * 330).round(), 'elevation': 40 + rnd.nextInt(30), 'shape': pts});
  }
  return {
    'year': 2026,
    'name': 'Ivan Manrique',
    'place': 'Lima, Perú',
    'timeline': timeline,
    'records': [
      {'distance': 5000, 'seconds': 1288},
    ],
  };
}

void main() {
  testWidgets('video', (tester) async {
    await _font('JetBrainsMono', ['JetBrainsMono-Regular.ttf', 'JetBrainsMono-Medium.ttf', 'JetBrainsMono-Bold.ttf']);
    final real = Platform.environment['REWIND_JSON'];
    final data = real != null ? Map<String, dynamic>.from(jsonDecode(File(real).readAsStringSync()) as Map) : _demo();
    final tl = RewindTimeline.from(data)!;
    final dir = Directory(Platform.environment['FRAMES_DIR']!)..createSync(recursive: true);
    final key = GlobalKey();
    const fps = 15;
    const total = 24 * fps;
    for (var f = 0; f <= total; f++) {
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(width: 360, height: 640, child: RewindPoster(timeline: tl, progress: f / total)),
          ),
        ),
      ));
      await tester.runAsync(() async {
        final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 2);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        img.dispose();
        File('${dir.path}/f_${f.toString().padLeft(4, '0')}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
  });
}
