import 'package:app_pasos/config/theme.dart';
import 'package:app_pasos/screens/gym/routine_import_screen.dart';
import 'package:app_pasos/screens/import/smart_import_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // «Ver prompt» se salía 11 px en celulares angostos.
  testWidgets('«Copiar prompt» y «Ver prompt» caben en cualquier celular', (t) async {
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    for (final (width, scale) in [(412.0, 1.0), (360.0, 1.0), (360.0, 1.3), (320.0, 1.0), (320.0, 2.0)]) {
      t.view.physicalSize = Size(width, 900);
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.themeData,
        builder: (context, w) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        home: SmartImportScreen(key: ValueKey('$width-$scale')),
      ));
      await t.pump();
      expect(t.takeException(), isNull, reason: '$width px, letra x$scale');
      expect(t.getRect(find.text('Ver prompt')).right, lessThanOrEqualTo(width - 16));
      expect(find.text('Copiar prompt'), findsOneWidget);
    }
  });

  test('distingue la respuesta de una IA de una tabla de ejercicios', () {
    for (final t in ['{\n  "plan": { "sessions": [] } }', '```json\n{ "gym": [] }\n```', 'Aquí tienes:\n{ "plan": {} }', '[{ "date": "2027-01-03" }]', '{ “plan”: {} }']) {
      expect(looksLikeAiAnswer(t), isTrue, reason: t);
    }
    for (final t in ['# Pierna\nSentadilla - 4x8 - 60 kg', 'Ejercicio;Reps;Peso\nRemo {polea};10;40', '[A] Remo - 4x8 - 40 kg', '']) {
      expect(looksLikeAiAnswer(t), isFalse, reason: t);
    }
  });

  testWidgets('pegada en «Importar rutina», la respuesta de la IA va a su pantalla', (t) async {
    await t.pumpWidget(MaterialApp(theme: AppTheme.themeData, home: const RoutineImportScreen(initialText: '{ "plan": { "sessions": [] } }')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(SmartImportScreen), findsOneWidget);
    expect(find.byType(RoutineImportScreen), findsNothing);
  });
}
