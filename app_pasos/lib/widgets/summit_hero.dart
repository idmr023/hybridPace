import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/summit.dart';
import '../services/app_places.dart';
import '../services/summit_live.dart';
import '../utils/summit_place.dart';
import '../utils/summit_text.dart';
import 'summit_3d_view.dart';
import 'summit_backdrop.dart';

/// La portada de Hoy: la montaña de la semana conmigo de cerca y una línea que
/// dice lo más importante. Toda ella abre La Expedición. Ver docs/INICIO.md.
class SummitHero extends StatefulWidget {
  /// El saludo: va arriba, sobre una franja del cielo del lugar. Recibe el color
  /// de letra que se lee ahí.
  final Widget Function(BuildContext context, Color ink) header;
  const SummitHero({super.key, required this.header});

  @override
  State<SummitHero> createState() => _SummitHeroState();
}

class _SummitHeroState extends State<SummitHero> {
  final _live = SummitLive.instance;

  /// Metros que subí desde la última vez que abrí la app, y desde dónde.
  int _gained = 0;
  double? _riseFrom;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _live.state.addListener(_onState);
    _onState();
  }

  @override
  void dispose() {
    _live.state.removeListener(_onState);
    super.dispose();
  }

  Future<void> _onState() async {
    final s = _live.state.value;
    final me = s?.me;
    if (s == null || me == null) return;
    final seen = await _live.lastSeen(s);
    if (!mounted) return;
    setState(() {
      final up = seen == null ? 0 : me.altitudeM - seen;
      if (up >= 10) {
        _gained = up;
        _riseFrom ??= ((seen! - s.mountain.baseM) / (s.mountain.summitM - s.mountain.baseM)).clamp(0.0, 1.0);
      }
      _ready = true;
    });
  }

  Future<void> _open() async {
    await AppPlaces.byId('summit').open(context);
    if (mounted) setState(() => _gained = 0);
    _live.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_live.state, _live.rivals]),
      builder: (context, _) {
        final s = _live.state.value;
        final place = SummitPlace.of(s?.mountain.key ?? 'huascaran', s?.mountain.kind ?? 'nevado');
        final crew = s == null ? const <SummitClimber>[] : crewOf(s, _live.rivals.value);
        final me = s?.me;
        final screen = MediaQuery.sizeOf(context);
        // En pantallas bajas la montaña cede sitio: «Empezar» se ve sin deslizar.
        final height = (screen.height * 0.6 - 190).clamp(150.0, 360.0);
        final action = s != null && (s.lastWeek != null || s.canClaim || s.gate != null);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ColoredBox(color: place.sky.last, child: widget.header(context, AppTheme.inkOn(place.sky.last))),
          ExcludeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _open,
              child: SizedBox(
                height: height,
                child: s == null || me == null || !_ready
                    ? CustomPaint(painter: SummitBackdropPainter(place: place, horizon: height * 0.72, yaw: 1))
                    : SummitMountain3D(key: ValueKey('hero-${s.mountain.key}'), mountain: s.mountain, climbers: onMountain(crew), onTap: (_) {}, height: height, preview: true, riseFrom: _riseFrom),
              ),
            ),
          ),
          Semantics(
            button: true,
            child: Material(
              color: AppTheme.surface,
              child: InkWell(
                key: const ValueKey('home-summit'),
                onTap: _open,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ClimbBar(value: me?.frac ?? 0),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 12, 12),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(s?.mountain.expedition ?? 'La Expedición', style: AppTheme.titleLarge),
                          const SizedBox(height: 2),
                          Text(
                            summitLine(s, crew, gained: _gained),
                            key: const ValueKey('home-summit-line'),
                            style: AppTheme.bodyLarge.copyWith(color: action ? AppTheme.white : null, fontWeight: action ? FontWeight.w600 : null),
                          ),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      Icon(Icons.chevron_right, color: action ? AppTheme.primary : AppTheme.grey, size: 28),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          Divider(height: 1, thickness: 1, color: AppTheme.border),
        ]);
      },
    );
  }
}

/// Cuánto de la montaña va subido.
class ClimbBar extends StatelessWidget {
  final double value;
  const ClimbBar({super.key, required this.value});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
        duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 1400),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => ExcludeSemantics(child: LinearProgressIndicator(value: v, minHeight: 6, color: AppTheme.primary, backgroundColor: AppTheme.border)),
      );
}
