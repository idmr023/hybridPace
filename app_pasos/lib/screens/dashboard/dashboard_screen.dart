import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../config/theme.dart';

import '../../services/dashboard_api.dart';
import '../../widgets/dashboard/body_map.dart';
import '../../widgets/ui_kit.dart';
import '../training/training_hub_screen.dart';
import '../nutrition/nutrition_screen.dart';
import '../run_features/plan_screen.dart';
import '../run_features/progress_dashboard_screen.dart';

/// «Mi panel»: recuperación, plan, mapa muscular, última carrera y
/// nutrición en una pantalla, cada vista con su frase. Oscuro azul con
/// tarjetas de vidrio. En pantalla ancha, en columnas. El coach ve el mismo
/// panel de su atleta (sin Strava; gimnasio, comidas y recuperación solo si
/// el atleta los compartió). Ver docs/DASHBOARD.md.
class DashboardScreen extends StatefulWidget {
  final String title;
  final Future<Map<String, dynamic>> Function() load;

  /// Solo en tu propio panel: guardar si lo compartes con tus coaches.
  final Future<void> Function(bool share)? onShare;
  final bool coachView;

  const DashboardScreen({super.key, required this.title, required this.load, this.onShare, this.coachView = false});

  factory DashboardScreen.mine({Key? key, DashboardApi api = const DashboardApi()}) => DashboardScreen(
        key: key,
        title: 'Mi panel',
        load: api.mine,
        onShare: (v) async => api.setShare(v),
      );

  factory DashboardScreen.athlete({Key? key, required String clubId, required String groupId, required String userId, required String name, DashboardApi api = const DashboardApi()}) =>
      DashboardScreen(key: key, title: 'Panel de $name', load: () => api.athlete(clubId, groupId, userId), coachView: true);

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

/// Colores del panel: los de la app (fondo negro, tarjetas grises, naranja de
/// la marca). Las series se validaron contra la tarjeta (#141415).
class Dash {
  static const bgTop = AppTheme.background;
  static const bgBottom = AppTheme.background;
  static const glass = AppTheme.surface;
  static const glassBorder = AppTheme.border;
  static const text = AppTheme.white;
  static const muted = AppTheme.grey;
  static const faint = AppTheme.darkGrey;
  static const run = Color(0xFF338CED); // serie 1
  static const gym = AppTheme.brand; // serie 2
  static const good = Color(0xFF0AAC23);
  static const warning = Color(0xFFFBB315);
  static const critical = Color(0xFFDC3C3D);
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<Map<String, dynamic>> _future = widget.load();
  bool? _share;

  void _reload() => setState(() => _future = widget.load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Dash.bgBottom,
      appBar: AppBar(
        backgroundColor: Dash.bgTop,
        foregroundColor: Dash.text,
        title: Text(widget.title),
        actions: [IconButton(tooltip: 'Actualizar', icon: const Icon(Icons.refresh), onPressed: _reload)],
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Dash.bgTop, Dash.bgBottom])),
        child: FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) {
              return Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('No se pudo cargar el panel', style: TextStyle(color: Dash.text)),
                  TextButton(onPressed: _reload, child: const Text('Reintentar')),
                ]),
              );
            }
            return _body(snap.data!);
          },
        ),
      ),
    );
  }

  /// Tarjeta que lleva a su sección (solo en el panel propio).
  Widget _open(Widget card, Widget screen, String label) {
    if (widget.coachView) return card;
    return Stack(children: [
      card,
      Positioned(
        top: 6,
        right: 6,
        child: IconButton(
          tooltip: label,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.open_in_new, size: 18, color: Dash.muted),
          onPressed: () => pushScreen(context, screen),
        ),
      ),
    ]);
  }

  Widget _body(Map<String, dynamic> d) {
    final shared = d['shared'] != false;
    _share ??= d['shareWithCoach'] == true;
    final cards = <Widget>[
      if (d['recovery'] is Map) RecoveryCard(data: d['recovery'] as Map),
      if (d['form'] is Map) FormCard(data: d['form'] as Map, onOpenTraining: widget.coachView ? null : () => pushScreen(context, const TrainingHubScreen())),
      if (d['plan'] is Map) _open(PlanCard(data: d['plan'] as Map, today: d['today']?.toString() ?? ''), const PlanScreen(), 'Abrir el plan'),
      if (d['muscles'] is Map) MuscleCard(data: d['muscles'] as Map),
      if (d['run'] is Map) _open(RunCard(data: d['run'] as Map), const TrainingHubScreen(), 'Ver todas tus sesiones'),
      if (d['nutrition'] is Map) _open(NutritionCard(data: d['nutrition'] as Map), const NutritionScreen(), 'Abrir nutrición'),
      if (!widget.coachView)
        RowGroup(margin: EdgeInsets.zero, children: [
          NavRow(
            key: const ValueKey('dash-records'),
            icon: Icons.emoji_events_outlined,
            title: 'Récords y tendencia',
            subtitle: 'Tus mejores marcas, km por semana y ritmo',
            onTap: () => pushScreen(context, const ProgressDashboardScreen()),
          ),
        ]),
      if (widget.coachView && !shared)
        const _Glass(
          label: 'Gimnasio, comidas y recuperación',
          icon: Icons.lock_outline,
          headline: 'Tu atleta aún no los compartió.',
          detail: 'Se lo puede activar desde Mi panel. Strava nunca se muestra a los coaches.',
        ),
      if (widget.onShare != null)
        _Glass(
          label: 'Tus coaches',
          icon: Icons.groups_outlined,
          headline: _share! ? 'Tus coaches ven todo tu panel.' : 'Tus coaches ven tu plan y carreras.',
          detail: 'Lo de Strava solo lo ves tú.',
          child: Row(children: [
            const Expanded(child: Text('Compartir gimnasio, comidas y recuperación', style: TextStyle(color: Dash.text, fontSize: 14))),
            Switch(
              value: _share!,
              onChanged: (v) async {
                setState(() => _share = v);
                try {
                  await widget.onShare!(v);
                } catch (_) {
                  if (mounted) setState(() => _share = !v);
                }
              },
            ),
          ]),
        ),
    ];
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 1200 ? 3 : c.maxWidth >= 760 ? 2 : 1;
      if (cols == 1) {
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
            itemCount: cards.length,
            separatorBuilder: (_, __) => const SizedBox(height: 14),
            itemBuilder: (_, i) => cards[i],
          ),
        );
      }
      final w = (c.maxWidth - 28 - (cols - 1) * 14) / cols;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Wrap(spacing: 14, runSpacing: 14, children: [for (final card in cards) SizedBox(width: w, child: card)]),
      );
    });
  }
}

// ───── Piezas comunes ─────

class _Glass extends StatelessWidget {
  final String label;
  final IconData icon;
  final String headline;
  final String detail;
  final Widget? child;
  const _Glass({required this.label, required this.icon, required this.headline, this.detail = '', this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Dash.glass, border: Border.all(color: Dash.glassBorder), borderRadius: AppTheme.corners),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: AppTheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(label.toUpperCase(), overflow: TextOverflow.ellipsis, style: const TextStyle(color: Dash.muted, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 10),
        Text(headline, style: const TextStyle(color: Dash.text, fontSize: 21, height: 1.2, fontWeight: FontWeight.w600)),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(detail, style: const TextStyle(color: Dash.muted, fontSize: 13, height: 1.35)),
        ],
        if (child != null) ...[const SizedBox(height: 14), child!],
      ]),
    );
  }
}

String _s(dynamic v) => v?.toString() ?? '';
num _n(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;

Widget _stat(String value, String label) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(value, style: const TextStyle(color: Dash.text, fontSize: 18, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
      Text(label, style: const TextStyle(color: Dash.muted, fontSize: 11)),
    ]);

FlTitlesData _bottomOnly(String Function(int i) label, {double reserved = 18}) => FlTitlesData(
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: reserved,
          interval: 1,
          getTitlesWidget: (v, meta) => v != v.roundToDouble() ? const SizedBox.shrink() : Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(label(v.toInt()), style: const TextStyle(color: Dash.faint, fontSize: 10)),
          ),
        ),
      ),
    );

BarTouchData _tooltip(String Function(int i) text) => BarTouchData(
      touchTooltipData: BarTouchTooltipData(
        getTooltipColor: (_) => AppTheme.surfaceAlt,
        getTooltipItem: (g, _, __, ___) => BarTooltipItem(text(g.x), const TextStyle(color: Dash.text, fontSize: 12)),
      ),
    );

const _rodRadius = BorderRadius.vertical(top: Radius.circular(4));
const _shortDay = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
String _dayLetter(String ymd) {
  final d = DateTime.tryParse(ymd);
  return d == null ? '' : _shortDay[d.weekday - 1];
}

// ───── Recuperación ─────

class RecoveryCard extends StatelessWidget {
  final Map data;
  const RecoveryCard({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final has = data['has'] == true;
    final score = _n(data['score']).toInt();
    final level = _s(data['level']);
    final color = level == 'good' ? Dash.good : level == 'ok' ? Dash.warning : Dash.critical;
    final levelText = level == 'good' ? 'Bien' : level == 'ok' ? 'A medias' : 'Baja';
    final factors = (data['factors'] as List? ?? []).cast<Map>();
    final load = (data['load14'] as List? ?? []).cast<Map>();
    final maxLoad = load.fold<num>(1, (a, e) => (_n(e['runMin']) + _n(e['gymMin'])) > a ? _n(e['runMin']) + _n(e['gymMin']) : a);
    return _Glass(
      label: 'Recuperación (estimada)',
      icon: Icons.favorite_border,
      headline: _s(data['headline']),
      detail: _s(data['detail']),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (has)
          Row(children: [
            SizedBox(
              width: 86,
              height: 86,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox.expand(child: CircularProgressIndicator(value: score / 100, strokeWidth: 8, color: color, backgroundColor: Dash.glassBorder)),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('$score', style: const TextStyle(color: Dash.text, fontSize: 26, fontWeight: FontWeight.w700)),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(level == 'good' ? Icons.check_circle : level == 'ok' ? Icons.remove_circle : Icons.warning_amber, size: 11, color: color),
                    const SizedBox(width: 2),
                    Text(levelText, style: const TextStyle(color: Dash.muted, fontSize: 10)),
                  ]),
                ]),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final f in factors)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(_n(f['delta']) > 0 ? Icons.arrow_upward : _n(f['delta']) < 0 ? Icons.arrow_downward : Icons.info_outline, size: 13, color: Dash.muted),
                      const SizedBox(width: 4),
                      Expanded(child: Text(_s(f['text']), style: const TextStyle(color: Dash.text, fontSize: 12))),
                    ]),
                  ),
              ]),
            ),
          ]),
        if (load.any((e) => _n(e['runMin']) + _n(e['gymMin']) > 0)) ...[
          const SizedBox(height: 14),
          const Text('Minutos de entreno, 14 días', style: TextStyle(color: Dash.muted, fontSize: 12)),
          const SizedBox(height: 6),
          SizedBox(
            height: 90,
            child: BarChart(BarChartData(
              maxY: maxLoad.toDouble() * 1.1,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: _bottomOnly((i) => i >= 0 && i < load.length ? _dayLetter(_s(load[i]['date'])) : ''),
              barTouchData: _tooltip((i) => '${_s(load[i]['date']).substring(5)}\nCarrera ${load[i]['runMin']} min\nGimnasio ${load[i]['gymMin']} min'),
              barGroups: [
                for (var i = 0; i < load.length; i++)
                  BarChartGroupData(x: i, barRods: [
                    BarChartRodData(
                      toY: (_n(load[i]['runMin']) + _n(load[i]['gymMin'])).toDouble(),
                      width: 10,
                      borderRadius: _rodRadius,
                      rodStackItems: [
                        BarChartRodStackItem(0, _n(load[i]['runMin']).toDouble(), Dash.run),
                        BarChartRodStackItem(_n(load[i]['runMin']).toDouble(), (_n(load[i]['runMin']) + _n(load[i]['gymMin'])).toDouble(), Dash.gym, BorderSide(color: Dash.glass, width: 1)),
                      ],
                    ),
                  ]),
              ],
            )),
          ),
          const SizedBox(height: 6),
          const _Legend(items: [('Carrera', Dash.run), ('Gimnasio', Dash.gym)]),
        ],
        const SizedBox(height: 8),
        const Text('Calculada con tu carga, cómo te sentiste y el sueño que anotaste. Sin reloj todavía.', style: TextStyle(color: Dash.faint, fontSize: 11)),
      ]),
    );
  }
}

class _Legend extends StatelessWidget {
  final List<(String, Color)> items;
  const _Legend({required this.items});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 14, children: [
        for (final (label, color) in items)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 5),
            Text(label, style: const TextStyle(color: Dash.muted, fontSize: 11)),
          ]),
      ]);
}

// ───── Estado de forma ─────

/// Lo de Entrenamiento en el panel: frescura, forma física y fatiga de las
/// últimas 4 semanas, carga aguda/crónica y tiempos estimados por VDOT.
class FormCard extends StatelessWidget {
  final Map data;
  final VoidCallback? onOpenTraining;
  const FormCard({super.key, required this.data, this.onOpenTraining});

  @override
  Widget build(BuildContext context) {
    final history = (data['history'] as List? ?? []).cast<Map>();
    final preds = (data['predictions'] as List? ?? []).cast<Map>();
    final vdot = data['vdot'];
    String time(num sec) {
      final s = sec.round();
      final h = s ~/ 3600, m = (s % 3600) ~/ 60, r = s % 60;
      return h > 0 ? '$h:${'$m'.padLeft(2, '0')}:${'$r'.padLeft(2, '0')}' : '$m:${'$r'.padLeft(2, '0')}';
    }

    final values = [for (final h in history) ...[_n(h['ctl']).toDouble(), _n(h['atl']).toDouble()]];
    final maxY = values.isEmpty ? 1.0 : values.reduce((a, b) => a > b ? a : b) * 1.15 + 1;
    return _Glass(
      label: 'Estado de forma',
      icon: Icons.monitor_heart_outlined,
      headline: _s(data['headline']),
      detail: _s(data['detail']),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: _stat('${_n(data['ctl']).round()}', 'Forma física')),
          Expanded(child: _stat('${_n(data['atl']).round()}', 'Fatiga')),
          Expanded(child: _stat(vdot == null ? '—' : '$vdot', 'VDOT')),
          Expanded(child: _stat('${data['last30DaysKm'] ?? 0}', 'Km en 30 días')),
        ]),
        if (history.length > 1) ...[
          const SizedBox(height: 14),
          const Text('Forma física y fatiga, 4 semanas', style: TextStyle(color: Dash.muted, fontSize: 12)),
          const SizedBox(height: 6),
          SizedBox(
            height: 100,
            child: LineChart(LineChartData(
              minY: 0,
              maxY: maxY,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: _bottomOnly((i) => i >= 0 && i < history.length && i % 7 == 0 ? _s(history[i]['date']).substring(5) : '', reserved: 18),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => AppTheme.surfaceAlt,
                  getTooltipItems: (spots) => [
                    for (final s in spots)
                      LineTooltipItem(
                        '${s.barIndex == 0 ? 'Forma' : 'Fatiga'} ${s.y.round()}${s.barIndex == 0 ? '\n' : ''}',
                        const TextStyle(color: Dash.text, fontSize: 12),
                        children: s.barIndex == 0 ? [TextSpan(text: _s(history[s.x.toInt()]['date']).substring(5), style: const TextStyle(color: Dash.muted, fontSize: 11))] : null,
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                for (final (key, color) in const [('ctl', Dash.run), ('atl', Dash.gym)])
                  LineChartBarData(
                    spots: [for (var i = 0; i < history.length; i++) FlSpot(i.toDouble(), _n(history[i][key]).toDouble())],
                    isCurved: true,
                    barWidth: 2,
                    color: color,
                    dotData: const FlDotData(show: false),
                  ),
              ],
            )),
          ),
          const SizedBox(height: 6),
          const _Legend(items: [('Forma física (42 días)', Dash.run), ('Fatiga (7 días)', Dash.gym)]),
        ],
        if (preds.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Tiempos estimados hoy', style: TextStyle(color: Dash.muted, fontSize: 12)),
          const SizedBox(height: 6),
          Row(children: [for (final p in preds) Expanded(child: _stat(time(_n(p['timeSec'])), _s(p['label'])))]),
        ],
        if (onOpenTraining != null) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            key: const ValueKey('form-open-training'),
            onPressed: onOpenTraining,
            icon: const Icon(Icons.arrow_forward, size: 16),
            label: const Text('Ver todo en Entrenamiento'),
          ),
        ],
      ]),
    );
  }
}

// ───── Plan ─────

class PlanCard extends StatelessWidget {
  final Map data;
  final String today;
  const PlanCard({super.key, required this.data, required this.today});

  @override
  Widget build(BuildContext context) {
    final has = data['has'] == true;
    final cal = (data['calendar'] as List? ?? []).cast<Map>();
    return _Glass(
      label: 'Plan',
      icon: Icons.event_note_outlined,
      headline: _s(data['headline']),
      detail: _s(data['detail']),
      child: !has
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: _stat('${data['done']}/${data['due']}', 'sesiones hechas')),
                Expanded(child: _stat('${data['doneKm']} km', 'de ${data['plannedKm']} km del mes')),
                if (data['daysToRace'] != null && _n(data['daysToRace']) >= 0) Expanded(child: _stat('${data['daysToRace']}', 'días a la carrera')),
              ]),
              const SizedBox(height: 14),
              MonthCalendar(today: today, sessions: cal),
            ]),
    );
  }
}

class MonthCalendar extends StatelessWidget {
  final String today;
  final List<Map> sessions;
  const MonthCalendar({super.key, required this.today, required this.sessions});

  @override
  Widget build(BuildContext context) {
    final t = DateTime.tryParse(today) ?? DateTime.now();
    final first = DateTime(t.year, t.month, 1);
    final daysIn = DateTime(t.year, t.month + 1, 0).day;
    final lead = first.weekday - 1;
    final byDate = {for (final s in sessions) _s(s['date']): s};
    final cells = <Widget>[
      for (final l in _shortDay) Center(child: Text(l, style: const TextStyle(color: Dash.faint, fontSize: 10))),
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (var d = 1; d <= daysIn; d++) _cell(d, byDate['${t.year}-${'${t.month}'.padLeft(2, '0')}-${'$d'.padLeft(2, '0')}'], d == t.day),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      GridView.count(crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 4, crossAxisSpacing: 4, childAspectRatio: 1.1, children: cells),
      const SizedBox(height: 8),
      const Wrap(spacing: 12, children: [
        _Key(icon: Icons.check_circle, color: Dash.good, text: 'Hecha'),
        _Key(icon: Icons.cancel, color: Dash.critical, text: 'No hecha'),
        _Key(icon: Icons.circle_outlined, color: Dash.muted, text: 'Por venir'),
      ]),
    ]);
  }

  Widget _cell(int day, Map? s, bool isToday) {
    final done = s?['done'] == true;
    final missed = s?['missed'] == true;
    final icon = s == null ? null : done ? Icons.check_circle : missed ? Icons.cancel : Icons.circle_outlined;
    final color = done ? Dash.good : missed ? Dash.critical : Dash.muted;
    final tip = s == null ? null : '${_s(s['title'])}${_n(s['km']) > 0 ? ' · ${s['kmEstimated'] == true ? '≈ ' : ''}${s['km']} km' : ''}${s['gym'] != null ? ' · ${s['gym']}' : ''}';
    final box = Container(
      decoration: BoxDecoration(
        color: s == null ? Colors.transparent : Dash.glass,
        border: isToday ? Border.all(color: Dash.run, width: 1.5) : null,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('$day', style: TextStyle(color: s == null ? Dash.faint : Dash.text, fontSize: 11)),
        if (icon != null) Icon(icon, size: 11, color: color),
      ]),
    );
    return tip == null ? box : Tooltip(message: tip, child: box);
  }
}

class _Key extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _Key({required this.icon, required this.color, required this.text});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(color: Dash.muted, fontSize: 11)),
      ]);
}

// ───── Mapa muscular ─────

class MuscleCard extends StatelessWidget {
  final Map data;
  const MuscleCard({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final zones = (data['zones'] as List? ?? []).cast<Map>();
    final sets = {for (final z in zones) _s(z['key']): _n(z['sets'])};
    final top = [...zones.where((z) => _n(z['sets']) > 0)]..sort((a, b) => _n(b['sets']).compareTo(_n(a['sets'])));
    final weekly = (data['weeklyVolumeKg'] as List? ?? []).map(_n).toList();
    final lift = data['mainLift'] as Map?;
    return _Glass(
      label: 'Mapa muscular · 28 días',
      icon: Icons.accessibility_new,
      headline: _s(data['headline']),
      detail: _s(data['detail']),
      child: data['has'] != true
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              BodyMap(sets: sets, height: 230),
              const SizedBox(height: 10),
              for (final z in top.take(5))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    SizedBox(width: 110, child: Text(_s(z['label']), style: const TextStyle(color: Dash.text, fontSize: 12))),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(value: _n(z['sets']) / _n(top.first['sets']), minHeight: 6, color: Dash.gym, backgroundColor: Dash.glassBorder),
                      ),
                    ),
                    SizedBox(width: 56, child: Text('${z['sets']} series', textAlign: TextAlign.right, style: const TextStyle(color: Dash.muted, fontSize: 11))),
                  ]),
                ),
              if (weekly.any((v) => v > 0)) ...[
                const SizedBox(height: 10),
                const Text('Volumen por semana (kg × reps)', style: TextStyle(color: Dash.muted, fontSize: 12)),
                const SizedBox(height: 6),
                SizedBox(
                  height: 80,
                  child: BarChart(BarChartData(
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: _bottomOnly((i) => i == 3 ? 'Esta' : 'S-${3 - i}'),
                    barTouchData: _tooltip((i) => '${weekly[i].round()} kg'),
                    barGroups: [
                      for (var i = 0; i < weekly.length; i++)
                        BarChartGroupData(x: i, barRods: [BarChartRodData(toY: weekly[i].toDouble(), width: 22, color: Dash.gym, borderRadius: _rodRadius)]),
                    ],
                  )),
                ),
              ],
              if (lift != null) ...[
                const SizedBox(height: 10),
                Text('${lift['name']}: mejor 1RM estimado ${lift['best']} kg', style: const TextStyle(color: Dash.text, fontSize: 13)),
              ],
            ]),
    );
  }
}

// ───── Carrera ─────

class RunCard extends StatelessWidget {
  final Map data;
  const RunCard({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final splits = (data['splits'] as List? ?? []).cast<Map>();
    final paces = splits.map((s) => _n(s['pace']).toDouble()).toList();
    final hrs = splits.map((s) => _n(s['hr']).toDouble()).toList();
    final slowest = paces.isEmpty ? 0.0 : paces.reduce((a, b) => a > b ? a : b);
    final fastest = paces.isEmpty ? 0.0 : paces.reduce((a, b) => a < b ? a : b);
    final floor = slowest + 0.3;
    final hasHr = hrs.where((h) => h > 0).length >= 2;
    return _Glass(
      label: 'Última carrera',
      icon: Icons.directions_run,
      headline: _s(data['headline']),
      detail: _s(data['detail']),
      child: data['has'] != true
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 22, runSpacing: 8, children: [
                _stat('${data['km']} km', 'distancia'),
                _stat(_s(data['time']), 'tiempo'),
                _stat('${data['pace']} /km', 'ritmo'),
                if (data['avgHr'] != null) _stat('${data['avgHr']} ppm', 'FC media'),
                if (data['drift'] != null) _stat('${data['drift']} %', 'deriva cardiaca'),
              ]),
              if (splits.length >= 2) ...[
                const SizedBox(height: 14),
                const Text('Ritmo por km (más alta = más rápido)', style: TextStyle(color: Dash.muted, fontSize: 12)),
                const SizedBox(height: 6),
                SizedBox(
                  height: 110,
                  child: BarChart(BarChartData(
                    maxY: floor - fastest + 0.1,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: _bottomOnly((i) => i < splits.length && (splits.length <= 15 || i.isEven) ? '${i + 1}' : ''),
                    barTouchData: _tooltip((i) => 'Km ${i + 1}\n${splits[i]['paceText']} /km${hrs[i] > 0 ? '\n${hrs[i].round()} ppm' : ''}'),
                    barGroups: [
                      for (var i = 0; i < paces.length; i++)
                        BarChartGroupData(x: i, barRods: [BarChartRodData(toY: floor - paces[i], width: splits.length > 20 ? 5 : 10, color: Dash.run, borderRadius: _rodRadius)]),
                    ],
                  )),
                ),
              ],
              if (hasHr) ...[
                const SizedBox(height: 12),
                const Text('Pulso por km (ppm)', style: TextStyle(color: Dash.muted, fontSize: 12)),
                const SizedBox(height: 6),
                SizedBox(
                  height: 80,
                  child: LineChart(LineChartData(
                    minY: hrs.where((h) => h > 0).reduce((a, b) => a < b ? a : b) - 5,
                    maxY: hrs.reduce((a, b) => a > b ? a : b) + 5,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: _bottomOnly((i) => i < splits.length && (splits.length <= 15 || i.isEven) ? '${i + 1}' : ''),
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        getTooltipColor: (_) => AppTheme.surfaceAlt,
                        getTooltipItems: (spots) => [for (final s in spots) LineTooltipItem('Km ${s.x.toInt() + 1}: ${s.y.round()} ppm', const TextStyle(color: Dash.text, fontSize: 12))],
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [for (var i = 0; i < hrs.length; i++) if (hrs[i] > 0) FlSpot(i.toDouble(), hrs[i])],
                        isCurved: true,
                        barWidth: 2,
                        color: Dash.run,
                        dotData: const FlDotData(show: false),
                      ),
                    ],
                  )),
                ),
              ],
            ]),
    );
  }
}

// ───── Nutrición ─────

class NutritionCard extends StatelessWidget {
  final Map data;
  const NutritionCard({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final today = data['today'] as Map? ?? {};
    final targets = data['targets'] as Map?;
    final week = (data['week'] as List? ?? []).cast<Map>();
    final goal = _n(targets?['protein']).toDouble();
    final maxY = [goal, ...week.map((w) => _n(w['protein']).toDouble())].reduce((a, b) => a > b ? a : b) * 1.15;
    Widget ring(String label, String key, String unit) {
      final v = _n(today[key]);
      final t = _n(targets?[key]);
      return Column(children: [
        SizedBox(
          width: 58,
          height: 58,
          child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(child: CircularProgressIndicator(value: t > 0 ? (v / t).clamp(0, 1).toDouble() : 0, strokeWidth: 5, color: Dash.run, backgroundColor: Dash.glassBorder)),
            Text('$v', style: const TextStyle(color: Dash.text, fontSize: 13, fontWeight: FontWeight.w600)),
          ]),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: Dash.text, fontSize: 11)),
        Text(t > 0 ? 'de $t $unit' : unit, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Dash.faint, fontSize: 10)),
      ]);
    }

    return _Glass(
      label: 'Nutrición · hoy',
      icon: Icons.restaurant_outlined,
      headline: _s(data['headline']),
      detail: _s(data['detail']),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: ring('Proteína', 'protein', 'g')),
          Expanded(child: ring('Carbos', 'carbs', 'g')),
          Expanded(child: ring('Grasas', 'fat', 'g')),
          Expanded(child: ring('Kcal', 'kcal', 'kcal')),
        ]),
        if (week.any((w) => _n(w['protein']) > 0)) ...[
          const SizedBox(height: 14),
          Text(goal > 0 ? 'Proteína, 7 días (línea: tu meta de hoy)' : 'Proteína, 7 días', style: const TextStyle(color: Dash.muted, fontSize: 12)),
          const SizedBox(height: 6),
          SizedBox(
            height: 90,
            child: BarChart(BarChartData(
              maxY: maxY,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: _bottomOnly((i) => i < week.length ? _dayLetter(_s(week[i]['date'])) : ''),
              barTouchData: _tooltip((i) => '${week[i]['protein']} g'),
              extraLinesData: goal > 0
                  ? ExtraLinesData(horizontalLines: [HorizontalLine(y: goal, color: Dash.muted, strokeWidth: 1, dashArray: [4, 4])])
                  : const ExtraLinesData(),
              barGroups: [
                for (var i = 0; i < week.length; i++)
                  BarChartGroupData(x: i, barRods: [BarChartRodData(toY: _n(week[i]['protein']).toDouble(), width: 16, color: Dash.run, borderRadius: _rodRadius)]),
              ],
            )),
          ),
        ],
      ]),
    );
  }
}
