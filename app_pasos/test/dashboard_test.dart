import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_pasos/screens/dashboard/dashboard_screen.dart';

Map<String, dynamic> sample({bool coach = false, bool shared = true}) {
  Map<String, dynamic> split(int i) => {'km': i + 1, 'pace': 5.0 + i * 0.05, 'paceText': '5:0$i', 'hr': 148 + i * 2};
  return {
    'today': '2027-01-20',
    if (coach) 'shared': shared else 'shareWithCoach': false,
    'plan': {
      'has': true, 'headline': '4 de 5 sesiones hechas este mes.', 'detail': 'Sigue mañana: 6x800 9 km.', 'done': 4, 'due': 5, 'doneKm': 30.5, 'plannedKm': 40,
      'daysToRace': 30,
      'calendar': [
        {'date': '2027-01-10', 'type': 'long', 'title': 'Fondo', 'km': 12, 'done': true, 'missed': false},
        {'date': '2027-01-15', 'type': 'easy', 'title': 'Rodaje', 'km': 6, 'done': false, 'missed': true},
        {'date': '2027-01-21', 'type': 'intervals', 'title': '6x800', 'km': 9, 'done': false, 'missed': false, 'gym': 'Pierna'},
      ],
    },
    'form': {
      'headline': 'Estás asimilando carga: cansancio normal.', 'detail': 'Frescura -12.4. Carga en zona segura (1.1× tu media).',
      'ctl': 38.2, 'atl': 50.6, 'tsb': -12.4, 'vdot': 47.5, 'last30DaysKm': 142.3,
      'history': [for (var i = 0; i < 28; i++) {'date': '2027-01-${(i % 28 + 1).toString().padLeft(2, '0')}', 'ctl': 30 + i * 0.3, 'atl': 35 + (i % 7) * 3}],
      'predictions': [{'label': '5K', 'timeSec': 1255}, {'label': '10K', 'timeSec': 2610}, {'label': 'Media maratón', 'timeSec': 5790}, {'label': 'Maratón', 'timeSec': 12100}],
    },
    'run': {
      'has': true, 'headline': 'Rodaje: 6 km en 30:30.', 'detail': 'La deriva cardiaca fue 4,9 %: tu base aeróbica aguantó.', 'km': 6, 'time': '30:30', 'pace': '5:05',
      'avgHr': 152, 'drift': 4.9, 'splits': [for (var i = 0; i < 6; i++) split(i)],
    },
    if (!coach || shared) ...{
      'recovery': {
        'has': true, 'score': 81, 'level': 'good', 'headline': 'La recuperación va bien. Preparación 81.', 'detail': 'Puedes hacer la sesión que toca.',
        'factors': [{'delta': 6, 'text': 'Te has sentido bien estos días', 'kind': 'feeling'}],
        'load14': [for (var i = 0; i < 14; i++) {'date': '2027-01-${(7 + i).toString().padLeft(2, '0')}', 'runMin': i.isEven ? 30 : 0, 'gymMin': i % 3 == 0 ? 50 : 0}],
      },
      'muscles': {
        'has': true, 'headline': 'Las piernas llevan la carga.', 'detail': '4 series duras de glúteos en 28 días.',
        'zones': [{'key': 'quads', 'label': 'Cuádriceps', 'sets': 3}, {'key': 'glutes', 'label': 'Glúteos', 'sets': 3.5}, {'key': 'chest', 'label': 'Pecho', 'sets': 0}],
        'weeklyVolumeKg': [0, 1200, 0, 5200], 'mainLift': {'name': 'Sentadilla', 'best': 102},
      },
      'nutrition': {
        'has': true, 'headline': '70 g de proteína hoy. Faltan 40 g.', 'detail': 'Descanso: meta 2200 kcal.',
        'today': {'kcal': 1150, 'protein': 70, 'carbs': 140, 'fat': 30}, 'targets': {'kcal': 2200, 'protein': 110, 'carbs': 300, 'fat': 70},
        'week': [for (var i = 0; i < 7; i++) {'date': '2027-01-${(14 + i)}', 'protein': i * 12}],
      },
    },
  };
}

Future<void> pumpAt(WidgetTester t, Widget w, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: w));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('mi panel en el teléfono: frases de cada vista y compartir', (t) async {
    bool? saved;
    await pumpAt(
      t,
      DashboardScreen(title: 'Mi panel', load: () async => sample(), onShare: (v) async => saved = v),
      const Size(420, 900),
    );
    expect(find.text('La recuperación va bien. Preparación 81.'), findsOneWidget);
    expect(find.text('81'), findsOneWidget);
    // Estado de forma: maratón estimado por VDOT.
    await t.scrollUntilVisible(find.text('Estás asimilando carga: cansancio normal.'), 200, scrollable: find.byType(Scrollable).first);
    await t.scrollUntilVisible(find.text('3:21:40'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Forma física (42 días)'), findsOneWidget);
    for (final h in ['4 de 5 sesiones hechas este mes.', 'Las piernas llevan la carga.', 'Rodaje: 6 km en 30:30.', '70 g de proteína hoy. Faltan 40 g.']) {
      await t.scrollUntilVisible(find.text(h), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text(h), findsOneWidget);
    }
    await t.scrollUntilVisible(find.byType(Switch), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Tus coaches ven tu plan y carreras.'), findsOneWidget);
    await t.ensureVisible(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(saved, true);
    expect(find.text('Tus coaches ven todo tu panel.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('pantalla ancha: todo en columnas sin desbordes', (t) async {
    await pumpAt(t, DashboardScreen(title: 'Mi panel', load: () async => sample()), const Size(1400, 1000));
    expect(find.text('4 de 5 sesiones hechas este mes.'), findsOneWidget);
    expect(find.text('Rodaje: 6 km en 30:30.'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('coach sin permiso: plan y carrera, aviso de lo no compartido', (t) async {
    await pumpAt(t, DashboardScreen(title: 'Panel de Ana', coachView: true, load: () async => sample(coach: true, shared: false)), const Size(420, 900));
    expect(find.text('4 de 5 sesiones hechas este mes.'), findsOneWidget);
    expect(find.textContaining('Preparación'), findsNothing);
    await t.scrollUntilVisible(find.text('Tu atleta aún no los compartió.'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Tu atleta aún no los compartió.'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('panel vacío muestra qué falta', (t) async {
    final empty = {
      'today': '2027-01-20',
      'plan': {'has': false, 'headline': 'Aún no tienes un plan', 'detail': 'Créalo.'},
      'muscles': {'has': false, 'headline': 'Sin gimnasio en 28 días.', 'detail': '', 'zones': [], 'weeklyVolumeKg': [0, 0, 0, 0]},
      'run': {'has': false, 'headline': 'Aún no hay carreras.', 'detail': ''},
      'nutrition': {'has': false, 'headline': 'Aún no anotas comidas.', 'detail': '', 'today': {}, 'targets': null, 'week': []},
      'recovery': {'has': false, 'headline': 'Aún no hay datos para estimar tu recuperación.', 'detail': '', 'factors': [], 'load14': []},
    };
    await pumpAt(t, DashboardScreen(title: 'Mi panel', load: () async => empty), const Size(1400, 1200));
    expect(find.text('Aún no tienes un plan'), findsOneWidget);
    expect(find.text('Aún no hay carreras.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
