import 'package:app_pasos/config/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final l = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (l[1] + 0.05) / (l[0] + 0.05);
}

class _DarkScreen extends StatefulWidget {
  const _DarkScreen();
  @override
  State<_DarkScreen> createState() => _DarkScreenState();
}

class _DarkScreenState extends State<_DarkScreen> with AlwaysDark {
  @override
  Widget build(BuildContext context) => ColoredBox(key: const ValueKey('camera'), color: AppTheme.background);
}

/// Como la app real: escucha el tema y dentro hay pantallas `const`.
class _App extends StatelessWidget {
  const _App();
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: AppTheme.active,
        builder: (_, _, _) => MaterialApp(theme: AppTheme.themeData, home: const _Home()),
      );
}

class _Home extends StatefulWidget {
  const _Home();
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  int taps = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          const _Box(),
          TextButton(onPressed: () => setState(() => taps++), child: Text('toques $taps')),
          TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const _DarkScreen())), child: const Text('cámara')),
        ]),
      );
}

class _Box extends StatelessWidget {
  const _Box();
  @override
  Widget build(BuildContext context) => Container(key: const ValueKey('box'), width: 50, height: 50, color: AppTheme.surface);
}

void main() {
  tearDown(AppTheme.apply);

  group('paletas', () {
    for (final p in AppPalette.all) {
      test('${p.name}: todo el texto se lee (4,5:1) y el blanco sobre el acento (3:1)', () {
        final inks = {
          'texto': p.text, 'secundario': p.textSoft, 'ayuda': p.textFaint,
          'acento 2': p.secondary, 'bien': p.good, 'aviso': p.gold, 'error': p.error,
        };
        for (final bg in [p.background, p.surface, p.surfaceAlt]) {
          for (final e in inks.entries) {
            expect(_contrast(e.value, bg), greaterThanOrEqualTo(4.5), reason: '${p.key}: ${e.key} sobre $bg');
          }
        }
        for (final bg in [p.background, p.surface]) {
          expect(_contrast(p.primary, bg), greaterThanOrEqualTo(4.4), reason: '${p.key}: acento sobre $bg');
        }
        expect(_contrast(Colors.white, p.primary), greaterThanOrEqualTo(3), reason: '${p.key}: blanco sobre el acento');
        expect(_contrast(p.primaryInverse, p.text), greaterThanOrEqualTo(4.5), reason: '${p.key}: acción del aviso flotante');
        expect(p.background.computeLuminance() > 0.5, p.isLight);
      });
    }

    test('claves únicas; una desconocida o nula es el clásico', () {
      expect(AppPalette.all.map((p) => p.key).toSet().length, AppPalette.all.length);
      expect(AppPalette.byKey('selva'), AppPalette.selva);
      expect(AppPalette.byKey('tema-de-otra-version'), AppPalette.classic);
      expect(AppPalette.byKey(null), AppPalette.classic);
    });

    test('«cambia solo»: cambia el lunes a medianoche de Lima', () {
      AppPalette at(String iso) => AppPalette.ofWeek(DateTime.parse(iso));
      // Mismos casos que da el servidor (mountainForWeek + weekInfo).
      expect(at('2026-12-28T05:00:01Z'), AppPalette.selva);
      expect(at('2027-01-01T12:00:00Z'), AppPalette.selva);
      expect(at('2027-01-04T04:59:00Z'), AppPalette.selva);
      expect(at('2027-01-04T05:00:00Z'), AppPalette.arcoiris);
      expect(at('2027-02-10T12:00:00Z'), AppPalette.selva);
      // En seis semanas salen los seis.
      final start = DateTime.utc(2027, 1, 6);
      expect({for (var i = 0; i < 6; i++) AppPalette.ofWeek(start.add(Duration(days: 7 * i))).key}.length, 6);
    });
  });

  group('aplicar', () {
    test('el color del club solo manda sobre el clásico', () {
      AppTheme.apply(theme: 'clasico', clubAccent: 'blue');
      expect(AppTheme.primary, AppTheme.accents['blue']);
      AppTheme.apply(theme: 'selva', clubAccent: 'blue');
      expect(AppTheme.primary, AppPalette.selva.primary);
      expect(AppTheme.background, AppPalette.selva.background);
      AppTheme.apply();
      expect(AppTheme.primary, AppTheme.brand);
    });

    test('en un tema claro la barra de estado lleva íconos oscuros', () {
      AppTheme.apply(theme: 'nevado');
      expect(AppTheme.overlayStyle.statusBarIconBrightness, Brightness.dark);
      AppTheme.apply(theme: 'noche');
      expect(AppTheme.overlayStyle.statusBarIconBrightness, Brightness.light);
    });

    testWidgets('repinta también lo construido con const y no pierde el estado', (tester) async {
      Color box() => tester.widget<Container>(find.byKey(const ValueKey('box'))).color!;
      await tester.pumpWidget(const _App());
      await tester.tap(find.textContaining('toques'));
      await tester.pump();
      expect(box(), AppPalette.classic.surface);
      AppTheme.apply(theme: 'desierto');
      await tester.pumpAndSettle();
      expect(box(), AppPalette.desierto.surface);
      expect(find.text('toques 1'), findsOneWidget);
      expect(Theme.of(tester.element(find.byKey(const ValueKey('box')))).brightness, Brightness.light);
    });

    testWidgets('la cámara y el 3D siempre van en oscuro, y al salir vuelve el tema claro', (tester) async {
      await tester.pumpWidget(const _App());
      AppTheme.apply(theme: 'nevado');
      await tester.pumpAndSettle();
      await tester.tap(find.text('cámara'));
      await tester.pumpAndSettle();
      expect(tester.widget<ColoredBox>(find.byKey(const ValueKey('camera'))).color, AppPalette.classic.background);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(AppTheme.palette, AppPalette.nevado);
      expect(tester.widget<Container>(find.byKey(const ValueKey('box'))).color, AppPalette.nevado.surface);
    });
  });
}
