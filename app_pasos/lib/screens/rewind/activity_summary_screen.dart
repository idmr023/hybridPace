import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../services/run_features_api.dart';
import '../../utils/rewind_slides.dart';
import 'poster_share.dart';
import 'rewind_poster.dart';

/// Carga del resumen de un período: `kind` 'month' o 'year', `month` 1–12
/// (solo mes). Devuelve la respuesta del servidor ({ period, summary, … }).
typedef SummaryLoader =
    Future<Map<String, dynamic>> Function(String kind, int year, int? month);

/// Primer año con datos en la app (el mismo que FIRST_YEAR del servidor).
const summaryFirstYear = 2026;

/// «Resumen en video»: el póster animado del Rewind para un mes o un año,
/// cualquier época del año. El atleta lo ve, lo comparte (video o imagen) y
/// decide si su coach puede verlo; el coach lo ve desde el detalle del atleta
/// (sin Strava y sin compartir). Backend: GET /api/rewind/summary y
/// GET /api/clubs/:id/groups/:gid/athletes/:uid/summary. Ver docs/REWIND.md.
class ActivitySummaryScreen extends StatefulWidget {
  final SummaryLoader load;
  final String title;

  /// Vista del coach: sin compartir ni el interruptor del atleta.
  final bool forCoach;

  /// Nombre del atleta (para los textos del coach).
  final String? athleteName;

  /// Guarda si el coach puede verlo (solo el atleta).
  final Future<void> Function(bool share)? setSharing;

  /// Hoy (para tests).
  final DateTime? now;

  /// Duración de la animación completa.
  final Duration duration;

  const ActivitySummaryScreen({
    super.key,
    required this.load,
    required this.title,
    this.forCoach = false,
    this.athleteName,
    this.setSharing,
    this.now,
    this.duration = const Duration(seconds: 24),
  });

  /// El del usuario: GET /rewind/summary y PUT /rewind/summary/sharing.
  factory ActivitySummaryScreen.mine({Key? key}) {
    final api = RunFeaturesApi.instance;
    return ActivitySummaryScreen(
      key: key,
      title: 'Resumen en video',
      load:
          (kind, year, month) => api.get('/rewind/summary', {
            'kind': kind,
            'year': '$year',
            if (month != null) 'month': '$month',
            'tz': '${RunFeaturesApi.tzOffsetMin}',
          }),
      setSharing:
          (share) =>
              api.put('/rewind/summary/sharing', {'shareWithCoach': share}),
    );
  }

  /// El de un atleta para su coach ([base] = …/groups/:gid/athletes/:uid).
  factory ActivitySummaryScreen.forAthlete({
    Key? key,
    required String base,
    required String athleteName,
  }) {
    final api = RunFeaturesApi.instance;
    return ActivitySummaryScreen(
      key: key,
      title: 'Resumen de ${athleteName.split(' ').first}',
      forCoach: true,
      athleteName: athleteName,
      load:
          (kind, year, month) => api.get('$base/summary', {
            'kind': kind,
            'year': '$year',
            if (month != null) 'month': '$month',
            'tz': '${RunFeaturesApi.tzOffsetMin}',
          }),
    );
  }

  @override
  State<ActivitySummaryScreen> createState() => _ActivitySummaryScreenState();
}

class _ActivitySummaryScreenState extends State<ActivitySummaryScreen>
    with SingleTickerProviderStateMixin, PosterShare<ActivitySummaryScreen> {
  late final DateTime _today = widget.now ?? DateTime.now();
  late String _kind = 'month';
  late int _year = _today.year;
  late int _month = _today.month;
  late Future<Map<String, dynamic>> _data = _fetch();
  late final AnimationController _play = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  RewindTimeline? _timeline;
  bool? _shareWithCoach;
  bool _savingShare = false;

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _fetch() async {
    final d = await widget.load(
      _kind,
      _year,
      _kind == 'month' ? _month : null,
    );
    final summary = d['summary'];
    _timeline =
        summary is Map
            ? RewindTimeline.from(Map<String, dynamic>.from(summary))
            : null;
    if (d['shareWithCoach'] is bool) _shareWithCoach = d['shareWithCoach'];
    if (mounted && _timeline != null) _play.forward(from: 0);
    return d;
  }

  void _reload() => setState(() {
    _play.value = 0;
    _timeline = null;
    _data = _fetch();
  });

  bool get _atLatest =>
      _kind == 'year'
          ? _year >= _today.year
          : (_year > _today.year ||
              (_year == _today.year && _month >= _today.month));

  bool get _atFirst =>
      _kind == 'year'
          ? _year <= summaryFirstYear
          : (_year <= summaryFirstYear && _month <= 1);

  void _step(int delta) {
    if (recording) return;
    if (_kind == 'year') {
      _year += delta;
    } else {
      final m = _year * 12 + (_month - 1) + delta;
      _year = m ~/ 12;
      _month = m % 12 + 1;
    }
    _reload();
  }

  void _setKind(String kind) {
    if (recording || kind == _kind) return;
    _kind = kind;
    _year = _today.year;
    _month = _today.month;
    _reload();
  }

  String get _label =>
      _kind == 'year'
          ? '$_year'
          : '${rewindMonthsLong[_month - 1].toLowerCase()} $_year';

  @override
  bool get canShareVideo => _timeline != null;

  @override
  String get shareName =>
      _kind == 'year'
          ? 'hybridpace_resumen_$_year'
          : 'hybridpace_resumen_${_year}_${_month.toString().padLeft(2, '0')}';

  @override
  String get shareText => 'Mi $_label en HybridPace ⚡';

  Future<void> _toggleShare(bool value) async {
    final save = widget.setSharing;
    if (save == null) return;
    setState(() => _savingShare = true);
    try {
      await save(value);
      if (mounted) setState(() => _shareWithCoach = value);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo guardar: $e')));
      }
    } finally {
      if (mounted) setState(() => _savingShare = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'month', label: Text('Mes')),
                  ButtonSegment(value: 'year', label: Text('Año')),
                ],
                selected: {_kind},
                showSelectedIcon: false,
                onSelectionChanged: (s) => _setKind(s.first),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Anterior',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: _atFirst || recording ? null : () => _step(-1),
                ),
                SizedBox(
                  width: 170,
                  child: Text(
                    _label,
                    textAlign: TextAlign.center,
                    style: AppTheme.mono(size: 14, weight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'Siguiente',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _atLatest || recording ? null : () => _step(1),
                ),
              ],
            ),
            Expanded(
              child: FutureBuilder<Map<String, dynamic>>(
                future: _data,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snap.hasError) {
                    return _Message(
                      icon: Icons.cloud_off_outlined,
                      text: 'No se pudo cargar el resumen.',
                      action: TextButton(
                        onPressed: _reload,
                        child: const Text('Reintentar'),
                      ),
                    );
                  }
                  final d = snap.data!;
                  if (widget.forCoach && d['shared'] == false) {
                    return _Message(
                      icon: Icons.lock_outline,
                      text:
                          '${widget.athleteName?.split(' ').first ?? 'El atleta'} no comparte su resumen en video.',
                    );
                  }
                  final timeline = _timeline;
                  if (timeline == null) {
                    return _Message(
                      icon: Icons.directions_run,
                      text:
                          'Sin salidas con distancia en $_label.'
                          '${widget.forCoach ? ' Las de Strava no se muestran al coach.' : ''}',
                    );
                  }
                  return _poster(timeline);
                },
              ),
            ),
            if (!widget.forCoach && _shareWithCoach != null)
              SwitchListTile(
                value: _shareWithCoach!,
                onChanged: _savingShare || recording ? null : _toggleShare,
                title: const Text('Compartir con mi coach'),
                subtitle: const Text(
                  'Verá tu resumen con las salidas de la app, .gpx y a mano (Strava no).',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _poster(RewindTimeline timeline) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 9 / 16,
                child: GestureDetector(
                  onTap: recording ? null : () => _play.forward(from: 0),
                  child: RepaintBoundary(
                    key: shareKey,
                    child: AnimatedBuilder(
                      animation: _play,
                      builder:
                          (context, _) => RewindPoster(
                            timeline: timeline,
                            progress: recPoster ?? _play.value,
                          ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (recording)
            PosterRecordingBar(
              stage: recStage,
              progress: recProgress,
              onCancel: recPoster != null ? cancelRecording : null,
            )
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _play.forward(from: 0),
                    icon: const Icon(Icons.replay),
                    label: const Text('Ver de nuevo'),
                  ),
                ),
                if (!widget.forCoach) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: sharing ? null : sharePoster,
                      icon: const Icon(Icons.ios_share),
                      label: Text(sharing ? 'Preparando…' : 'Compartir'),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;

  const _Message({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: AppTheme.grey),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
            ),
            if (action != null) ...[const SizedBox(height: 8), action!],
          ],
        ),
      ),
    );
  }
}
