import 'package:app_pasos/screens/run_features/plan_session_edit.dart';
import 'package:app_pasos/screens/run_features/plan_session_sheet.dart';
import 'package:app_pasos/services/run_features_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _range = {'from': '2027-01-04', 'to': '2027-01-31'};

Map<String, dynamic> _session([Map<String, dynamic> extra = const {}]) => {
      '_id': 's1',
      'date': '2027-01-07',
      'type': 'easy',
      'title': 'Rodaje suave',
      'distanceKm': 8,
      'description': 'Z2',
      'done': false,
      ...extra,
    };

/// Abre el editor y devuelve lo que se mandó a guardar y el resultado.
Future<({List<Map<String, dynamic>> sent, List<bool> result})> _open(WidgetTester tester, Map s, {SessionSaver? save}) async {
  final sent = <Map<String, dynamic>>[];
  final result = <bool>[];
  tester.view.physicalSize = const Size(400 * 3, 860 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => result.add(await editPlanSession(context, s, _range, save: (c) async {
            sent.add(c);
            await save?.call(c);
          })),
          child: const Text('abrir'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return (sent: sent, result: result);
}

Finder _field(String label) => find.widgetWithText(TextField, label);

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> _pickType(WidgetTester tester) async {
  await tester.tap(find.byType(DropdownButtonFormField<String>));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('manda solo lo que cambió, con los km en punto decimal', (tester) async {
    final r = await _open(tester, _session());
    await tester.enterText(_field('Kilómetros'), '10,5');
    await tester.enterText(_field('Detalle'), '3 km fuertes');
    await _tap(tester, 'Guardar');
    expect(r.sent, [
      {'description': '3 km fuertes', 'distanceKm': '10.5'}
    ]);
    expect(r.result, [true]);
  });

  testWidgets('al cambiar el tipo, el nombre genérico lo sigue', (tester) async {
    final r = await _open(tester, _session());
    await _pickType(tester);
    expect(find.text('Carrera'), findsNothing); // la meta no se crea aquí
    expect(find.text('Descanso'), findsNothing);
    await _tap(tester, 'Tempo');
    await _tap(tester, 'Guardar');
    expect(r.sent, [
      {'type': 'tempo', 'title': 'Tempo'}
    ]);
  });

  testWidgets('un nombre propio no se pisa al cambiar el tipo', (tester) async {
    final r = await _open(tester, _session({'title': 'Vuelta al parque'}));
    await _pickType(tester);
    await _tap(tester, 'Fondo');
    await _tap(tester, 'Guardar');
    expect(r.sent, [
      {'type': 'long'}
    ]);
  });

  testWidgets('sin cambios no guarda nada', (tester) async {
    final r = await _open(tester, _session({'distanceKm': 8.6, 'kmEstimated': true}));
    expect(find.textContaining('la app calcula ≈ 8.6 km'), findsOneWidget); // de pista, no como valor
    await _tap(tester, 'Guardar');
    expect(r.sent, isEmpty);
    expect(r.result, [false]);
  });

  testWidgets('avisa si falta el nombre o los km no valen', (tester) async {
    final r = await _open(tester, _session());
    await tester.enterText(_field('Kilómetros'), '900');
    await _tap(tester, 'Guardar');
    expect(find.text('Los kilómetros van de 0,1 a 300'), findsOneWidget);
    await tester.enterText(_field('Qué toca'), ' ');
    await _tap(tester, 'Guardar');
    expect(find.text('Ponle nombre a la sesión'), findsOneWidget);
    expect(r.sent, isEmpty);
  });

  testWidgets('día ocupado: ofrece intercambiar', (tester) async {
    final r = await _open(tester, _session(), save: (c) async {
      if (c['swap'] != true) throw RfApiException(409, 'Ese día ya tienes «Fondo»', {'code': 'DATE_TAKEN'});
    });
    await _tap(tester, 'Toca para cambiarla de día');
    await _tap(tester, '10');
    await _tap(tester, 'OK');
    expect(find.text('Dom 10 ene'), findsOneWidget);
    await _tap(tester, 'Guardar');
    expect(find.textContaining('Ese día ya tienes «Fondo»'), findsOneWidget);
    expect(find.textContaining('jue 7 ene'), findsOneWidget);
    await _tap(tester, 'Intercambiar');
    expect(r.sent, [
      {'date': '2027-01-10'},
      {'date': '2027-01-10', 'swap': true},
    ]);
    expect(r.result, [true]);
  });

  testWidgets('una sesión hecha se edita, pero no se mueve de día', (tester) async {
    await _open(tester, _session({'done': true, 'doneKm': 7}));
    expect(find.text('Ya está hecha: desmárcala para cambiarla de día'), findsOneWidget);
    await _tap(tester, 'Ya está hecha: desmárcala para cambiarla de día');
    expect(find.text('Elige el día'), findsNothing);
  });

  testWidgets('la ficha del día ofrece editar solo en planes propios', (tester) async {
    Map? edited;
    final s = _session();
    Future<void> show(Future<void> Function(Map)? onEdit) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(onPressed: () => showPlanSessionSheet(context, s, today: '2027-01-05', icon: '🟢', onEdit: onEdit), child: const Text('abrir')),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }

    await show(null);
    expect(find.text('Editar esta sesión'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await show((x) async => edited = x);
    await _tap(tester, 'Editar esta sesión');
    expect(edited, same(s));
  });
}
