import 'package:app_pasos/widgets/shoe_picker_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('elegir con qué zapatillas corriste', (tester) async {
    String? current;
    final saved = <Map<String, dynamic>>[];
    Map<String, dynamic> data() => {
          'current': current,
          'km': 10.5,
          'shoes': [
            {'_id': 'a', 'name': 'Pegasus', 'totalKm': current == 'a' ? 320.5 : 310, 'status': 'ok'},
            {'_id': 'b', 'name': 'Trail', 'totalKm': 650, 'status': 'warn'},
          ],
        };
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ShoePickerRow(
          kind: 'training',
          id: 's1',
          load: (_) async => data(),
          save: (p, b) async {
            saved.add(b);
            current = b['shoeId'] as String?;
            return {'success': true};
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('¿Con qué zapatillas corriste?'), findsOneWidget);
    expect(find.text('Elígelas y se les suman los 10.5 km'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('shoe-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pegasus'));
    await tester.pumpAndSettle();
    expect(saved.single, {'shoeId': 'a'});
    expect(find.text('Zapatillas: Pegasus'), findsOneWidget);
    expect(find.text('320.5 km en total'), findsOneWidget);
  });
}
