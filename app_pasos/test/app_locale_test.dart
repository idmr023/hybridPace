import 'package:app_pasos/config/app_locale.dart';
import 'package:app_pasos/config/theme.dart';
import 'package:app_pasos/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

Future<void> _open(WidgetTester tester, Future<void> Function(BuildContext) show, {double width = 400, double textScale = 1}) async {
  tester.view.physicalSize = Size(width * 3, 860 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.themeData,
    locale: appLocale,
    supportedLocales: const [appLocale],
    localizationsDelegates: appLocalizationsDelegates,
    builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
    home: Builder(builder: (context) => Scaffold(body: TextButton(onPressed: () => show(context), child: const Text('abrir')))),
  ));
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

Future<void> _date(BuildContext context) => showDatePicker(
      context: context,
      initialDate: DateTime(2027, 1, 6),
      firstDate: DateTime(2026),
      lastDate: DateTime(2028),
    );

void main() {
  testWidgets('la app arranca en español, sea cual sea el idioma del celular', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const HybridPaceApp());
    final context = tester.element(find.byType(Navigator).first);
    expect(Localizations.localeOf(context), appLocale);
    expect(MaterialLocalizations.of(context).backButtonTooltip, 'Atrás');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10)); // temporizadores de la portada
  });

  testWidgets('el calendario sale en español y empieza en lunes', (tester) async {
    await _open(tester, _date);
    expect(find.text('enero de 2027'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    // 4 de enero de 2027 = lunes: abre la fila; el domingo 10 la cierra.
    final monday = tester.getCenter(find.text('4')), sunday = tester.getCenter(find.text('10'));
    expect(monday.dy, sunday.dy);
    expect(monday.dx, lessThan(tester.getCenter(find.text('5')).dx));
    expect(sunday.dx, greaterThan(tester.getCenter(find.text('9')).dx));
  });

  testWidgets('el reloj sale en español y en 24 horas', (tester) async {
    TimeOfDay? picked;
    await _open(tester, (c) async => picked = await showTimePicker(context: c, initialTime: const TimeOfDay(hour: 18, minute: 30)));
    expect(find.text('Cancelar'), findsOneWidget);
    expect(find.text('AM'), findsNothing);
    expect(find.text('18'), findsWidgets);
    await tester.tap(find.text('ACEPTAR'));
    await tester.pumpAndSettle();
    expect(picked, const TimeOfDay(hour: 18, minute: 30));
  });

  testWidgets('cabe en 320 px con letra al 200 %', (tester) async {
    await _open(tester, _date, width: 320, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('Cancelar'), findsOneWidget);
  });

  testWidgets('los formatos que arma la app no cambian', (tester) async {
    await _open(tester, _date);
    expect(DateFormat('dd/MM/yyyy').format(DateTime(2027, 1, 6)), '06/01/2027');
    expect(DateFormat('yyyy-MM-dd').format(DateTime(2027, 1, 6)), '2027-01-06');
  });
}
