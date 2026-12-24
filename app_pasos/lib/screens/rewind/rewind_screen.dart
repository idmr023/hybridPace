import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/theme.dart';
import '../../services/rewind_video.dart';
import '../../services/run_features_api.dart';
import '../../utils/rewind_slides.dart';
import 'rewind_poster.dart';

/// `GET /api/rewind` del usuario. Se guarda en memoria: Inicio y Perfil lo
/// piden y no hace falta repetir la consulta en la misma sesión.
class RewindApi {
  RewindApi._();

  static Future<Map<String, dynamic>>? _cached;

  static Future<Map<String, dynamic>> current({bool refresh = false}) {
    if (refresh || _cached == null) {
      _cached = RunFeaturesApi.instance.get('/rewind', {
        'tz': '${RunFeaturesApi.tzOffsetMin}',
      });
      // Si falla, la próxima vez se vuelve a intentar.
      _cached!.catchError((Object _) {
        _cached = null;
        return <String, dynamic>{};
      });
    }
    return _cached!;
  }

  /// Olvida lo guardado (al cerrar sesión).
  static void clear() => _cached = null;
}

/// «Tu Rewind»: historias a pantalla completa con el resumen del año. Avanzan
/// solas; tocar a la derecha pasa, a la izquierda vuelve, mantener pausa. La
/// última es una tarjeta 9:16 para compartir.
class RewindScreen extends StatefulWidget {
  /// El campo `rewind` de `GET /api/rewind`.
  final Map<String, dynamic> rewind;

  /// Cuánto dura cada historia.
  final Duration slideDuration;

  const RewindScreen({
    super.key,
    required this.rewind,
    this.slideDuration = const Duration(seconds: 6),
  });

  @override
  State<RewindScreen> createState() => _RewindScreenState();
}

class _RewindScreenState extends State<RewindScreen>
    with SingleTickerProviderStateMixin {
  late final List<RewindSlide> _slides = rewindSlides(widget.rewind);
  late final RewindTimeline? _timeline = RewindTimeline.from(widget.rewind);
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: widget.slideDuration,
  )..addStatusListener((s) {
    if (s == AnimationStatus.completed) _next();
  });
  final _shareKey = GlobalKey();
  int _index = 0;
  bool _sharing = false;

  /// Grabando el video: avance de la animación que se está grabando (null =
  /// sin grabar), avance total (0–1) y qué está haciendo.
  double? _recPoster;
  double _recProgress = 0;
  String _recStage = '';
  bool _recCancel = false;

  bool get _last => _index == _slides.length - 1;

  @override
  void initState() {
    super.initState();
    _progress.duration = widget.slideDuration * _slides.first.length;
    _progress.forward();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _go(int index) {
    if (index < 0 || index >= _slides.length) return;
    // Grabando el video: no cambiar de historia (se cortaría la grabación).
    if (_recStage.isNotEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _index = index);
    _progress.duration = widget.slideDuration * _slides[index].length;
    _progress.value = 0;
    // La tarjeta final se queda quieta para compartirla.
    if (!_last) _progress.forward();
  }

  void _next() => _last ? null : _go(_index + 1);

  void _prev() => _go(_index - 1);

  void _onTapUp(TapUpDetails d) {
    final width = MediaQuery.sizeOf(context).width;
    d.globalPosition.dx < width / 3 ? _prev() : _next();
  }

  /// Compartir: con salidas y en el teléfono se ofrece el video (lo que se ve
  /// en la app, fluido) además de la imagen; si no, directo la imagen.
  Future<void> _share() async {
    if (_sharing) return;
    if (_timeline == null || !RewindVideo.supported) return _shareImage();
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.surface,
      builder:
          (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.movie_outlined),
                  title: const Text('Compartir video'),
                  subtitle: const Text('La animación completa, para historias y reels'),
                  onTap: () => Navigator.pop(ctx, 'video'),
                ),
                ListTile(
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('Guardar video en la galería'),
                  onTap: () => Navigator.pop(ctx, 'save'),
                ),
                ListTile(
                  leading: const Icon(Icons.image_outlined),
                  title: const Text('Compartir imagen'),
                  onTap: () => Navigator.pop(ctx, 'image'),
                ),
              ],
            ),
          ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'image') return _shareImage();
    final path = await _recordVideo();
    if (path == null || !mounted) return;
    final year = widget.rewind['year'];
    try {
      if (choice == 'save') {
        if (!await Gal.hasAccess(toAlbum: true)) {
          await Gal.requestAccess(toAlbum: true);
        }
        await Gal.putVideo(path, album: 'HybridPace');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Video guardado en la galería (álbum HybridPace)')),
          );
        }
      } else {
        await Share.shareXFiles([
          XFile(path, mimeType: 'video/mp4', name: 'hybridpace_rewind_$year.mp4'),
        ], text: 'Mi Rewind $year en HybridPace ⚡');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo ${choice == 'save' ? 'guardar' : 'compartir'}: $e')));
      }
    }
  }

  /// Graba la animación del póster cuadro a cuadro (se ve en pantalla mientras
  /// tanto) y la convierte en .mp4. null si se canceló o falló.
  Future<String?> _recordVideo() async {
    setState(() {
      _sharing = true;
      _recCancel = false;
      _recPoster = 0;
      _recProgress = 0;
      _recStage = 'Grabando';
    });
    Directory? dir;
    try {
      dir = await RewindVideo.framesDir();
      final total = RewindVideo.frameCount;
      final frames = <String>[];
      for (var f = 0; f < total; f++) {
        if (_recCancel || !mounted) return null;
        setState(() {
          _recPoster = f / (total - 1);
          _recProgress = 0.85 * f / total;
        });
        await WidgetsBinding.instance.endOfFrame;
        final boundary = _shareKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
        if (boundary == null) return null;
        final image = await boundary.toImage(
          pixelRatio: (RewindVideo.size.width / boundary.size.width).clamp(1.0, 8.0),
        );
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (data == null) return null;
        final path = RewindVideo.framePath(dir, f);
        await File(path).writeAsBytes(data.buffer.asUint8List(), flush: false);
        frames.add(path);
      }
      if (!mounted || _recCancel) return null;
      setState(() {
        _recStage = 'Creando video';
        _recPoster = null; // el póster vuelve a quedarse quieto
      });
      return await RewindVideo.encode(
        frames,
        year: (widget.rewind['year'] as num?)?.toInt() ?? DateTime.now().year,
        onProgress: (p) {
          if (mounted) setState(() => _recProgress = 0.85 + 0.15 * p);
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo crear el video: $e')));
      }
      return null;
    } finally {
      await RewindVideo.clean(dir);
      if (mounted) {
        setState(() {
          _sharing = false;
          _recPoster = null;
          _recStage = '';
        });
      }
    }
  }

  Future<void> _shareImage() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final boundary =
          _shareKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return;
      // 1080 px de ancho, como una historia de Instagram.
      final image = await boundary.toImage(
        pixelRatio: (1080 / boundary.size.width).clamp(1.0, 8.0),
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) return;
      final year = widget.rewind['year'];
      await Share.shareXFiles([
        XFile.fromData(
          data.buffer.asUint8List(),
          mimeType: 'image/png',
          name: 'hybridpace_rewind_$year.png',
        ),
      ], text: 'Mi Rewind $year en HybridPace ⚡');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo compartir: $e')));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slides[_index];
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: _last ? null : _onTapUp,
                onLongPressStart: (_) => _progress.stop(),
                onLongPressEnd: (_) => _last ? null : _progress.forward(),
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v < -200) _next();
                  if (v > 200) _prev();
                },
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  switchInCurve: Curves.easeOutCubic,
                  transitionBuilder:
                      (child, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, 0.04),
                            end: Offset.zero,
                          ).animate(a),
                          child: child,
                        ),
                      ),
                  child: KeyedSubtree(
                    key: ValueKey(_index),
                    child:
                        slide.kind == RewindSlideKind.summary
                            ? _SummaryPage(
                              rewind: widget.rewind,
                              timeline: _timeline,
                              shareKey: _shareKey,
                              sharing: _sharing,
                              onShare: _share,
                              recPoster: _recPoster,
                              recProgress: _recProgress,
                              recStage: _recStage,
                              onCancelRec: () => setState(() => _recCancel = true),
                              onReplay: () => _go(0),
                            )
                            : slide.kind == RewindSlideKind.poster &&
                                _timeline != null
                            ? Padding(
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                48,
                                12,
                                12,
                              ),
                              child: Center(
                                child: AspectRatio(
                                  aspectRatio: 9 / 16,
                                  child: AnimatedBuilder(
                                    animation: _progress,
                                    builder:
                                        (context, _) => RewindPoster(
                                          timeline: _timeline,
                                          progress: _progress.value,
                                        ),
                                  ),
                                ),
                              ),
                            )
                            : _SlidePage(slide: slide),
                  ),
                ),
              ),
            ),
            // Barras de avance + cerrar.
            Positioned(
              left: 12,
              right: 4,
              top: 8,
              child: Row(
                children: [
                  Expanded(
                    child: AnimatedBuilder(
                      animation: _progress,
                      builder:
                          (context, _) => Row(
                            children: [
                              for (var i = 0; i < _slides.length; i++)
                                Expanded(
                                  child: Container(
                                    height: 3,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    color: AppTheme.border,
                                    alignment: Alignment.centerLeft,
                                    child: FractionallySizedBox(
                                      widthFactor:
                                          i < _index
                                              ? 1
                                              : (i == _index
                                                  ? (_last
                                                      ? 1
                                                      : _progress.value)
                                                  : 0),
                                      child: Container(color: AppTheme.white),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
            ),
            if (_index > 0)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 1,
                child: Semantics(
                  button: true,
                  label: 'Historia anterior',
                  onTap: _prev,
                  child: const SizedBox.shrink(),
                ),
              ),
            if (!_last)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 1,
                child: Semantics(
                  button: true,
                  label: 'Siguiente historia',
                  onTap: _next,
                  child: const SizedBox.shrink(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Una historia: dato grande que cuenta desde 0, frase y detalle.
class _SlidePage extends StatelessWidget {
  final RewindSlide slide;
  const _SlidePage({required this.slide});

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.sizeOf(context).width < 360 ? 64.0 : 88.0;
    // En pantallas chicas o con letra grande la historia se desplaza en vez
    // de cortarse; si cabe, el dato queda centrado (Spacer).
    return LayoutBuilder(
      builder:
          (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 72, 24, 40),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (box.maxHeight - 112).clamp(0, double.infinity),
              ),
              child: IntrinsicHeight(child: _content(big)),
            ),
          ),
    );
  }

  Widget _content(double big) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(width: 32, height: 4, color: AppTheme.primary),
        const SizedBox(height: 14),
        Text(
          slide.kicker,
          style: AppTheme.mono(
            size: 13,
            weight: FontWeight.w600,
            color: AppTheme.primary,
          ),
        ),
        const Spacer(),
        if (slide.value != null)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: slide.value!.toDouble()),
            // El año no cuenta desde 0: solo aparece.
            duration:
                slide.kind == RewindSlideKind.intro
                    ? Duration.zero
                    : const Duration(milliseconds: 1400),
            curve: Curves.easeOutExpo,
            builder:
                (context, v, _) => FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    slide.kind == RewindSlideKind.intro
                        ? '${slide.value}'
                        : rewindNumber(v, decimals: slide.decimals),
                    style: AppTheme.displayLarge.copyWith(
                      fontSize: big,
                      height: 1,
                      letterSpacing: -2,
                    ),
                  ),
                ),
          ),
        if (slide.unit.isNotEmpty)
          Text(
            slide.unit,
            style: AppTheme.headlineMedium.copyWith(color: AppTheme.grey),
          ),
        if (slide.value == null && slide.title.isNotEmpty)
          Text(
            slide.title,
            style: AppTheme.displayLarge.copyWith(fontSize: big * 0.6),
          ),
        const SizedBox(height: 20),
        if (slide.value != null && slide.title.isNotEmpty)
          Text(slide.title, style: AppTheme.headlineMedium),
        for (final line in slide.lines)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              line,
              style: AppTheme.bodyLarge.copyWith(color: AppTheme.grey),
            ),
          ),
        if (slide.bars.isNotEmpty) ...[
          const SizedBox(height: 24),
          _Bars(
            bars: slide.bars,
            vertical: slide.kind == RewindSlideKind.months,
          ),
        ],
        const Spacer(),
      ],
    );
  }
}

/// Barras de meses (verticales) o de deportes (horizontales), animadas.
class _Bars extends StatelessWidget {
  final List<(String, double)> bars;
  final bool vertical;
  const _Bars({required this.bars, required this.vertical});

  @override
  Widget build(BuildContext context) {
    final max = bars.fold<double>(0, (m, b) => b.$2 > m ? b.$2 : m);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        if (vertical) {
          return SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (label, v) in bars)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          height: max == 0 ? 0 : 96 * (v / max) * t,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          color:
                              v == max && v > 0
                                  ? AppTheme.primary
                                  : AppTheme.borderStrong,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label,
                          style: AppTheme.mono(size: 11, color: AppTheme.grey),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        }
        return Column(
          children: [
            for (final (i, (label, v)) in bars.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 96,
                      child: Text(
                        label,
                        style: AppTheme.bodyMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor:
                              max == 0 ? 0 : (v / max * t).clamp(0.02, 1),
                          child: Container(
                            height: 14,
                            color:
                                i == 0
                                    ? AppTheme.primary
                                    : AppTheme.borderStrong,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: Text(
                        rewindNumber(v),
                        textAlign: TextAlign.right,
                        style: AppTheme.mono(size: 13),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Última historia: la tarjeta para compartir y sus botones.
class _SummaryPage extends StatelessWidget {
  final Map<String, dynamic> rewind;
  final RewindTimeline? timeline;
  final GlobalKey shareKey;
  final bool sharing;
  final VoidCallback onShare;
  final VoidCallback onReplay;

  /// Grabando el video: avance de la animación (null = póster quieto),
  /// avance total y etapa ('' = sin grabar).
  final double? recPoster;
  final double recProgress;
  final String recStage;
  final VoidCallback onCancelRec;

  const _SummaryPage({
    required this.rewind,
    required this.timeline,
    required this.shareKey,
    required this.sharing,
    required this.onShare,
    required this.onReplay,
    this.recPoster,
    this.recProgress = 0,
    this.recStage = '',
    required this.onCancelRec,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 20),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 9 / 16,
                child: RepaintBoundary(
                  key: shareKey,
                  // Con salidas, el póster terminado; si no, la tarjeta de datos.
                  child:
                      timeline != null
                          ? (recPoster != null
                              ? RewindPoster(timeline: timeline!, progress: recPoster!)
                              : RewindPoster(timeline: timeline!, still: true))
                          : RewindShareCard(rewind: rewind),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (recStage.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$recStage… ${(recProgress * 100).round()} %',
                        style: AppTheme.mono(size: 12, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(value: recProgress, minHeight: 4),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                TextButton(onPressed: recPoster != null ? onCancelRec : null, child: const Text('Cancelar')),
              ],
            )
          else
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onReplay,
                  icon: const Icon(Icons.replay),
                  label: const Text('Ver de nuevo'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: sharing ? null : onShare,
                  icon: const Icon(Icons.ios_share),
                  label: Text(sharing ? 'Preparando…' : 'Compartir'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tarjeta 9:16 del Rewind (la que se comparte). Se dibuja en un lienzo fijo
/// de 360×640 escalado, para que el PNG salga igual en cualquier pantalla.
class RewindShareCard extends StatelessWidget {
  final Map<String, dynamic> rewind;
  const RewindShareCard({super.key, required this.rewind});

  @override
  Widget build(BuildContext context) {
    final t = Map<String, dynamic>.from(rewind['totals'] as Map? ?? const {});
    final persona = rewind['persona'] as Map?;
    final gym = rewind['gym'] as Map?;
    final steps = rewind['steps'] as Map?;
    final stats =
        <(String, String)>[
          ('DÍAS ACTIVOS', rewindNumber((t['activeDays'] as num?) ?? 0)),
          if (((t['km'] as num?) ?? 0) > 0)
            (
              'KILÓMETROS',
              rewindNumber(
                t['km'] as num,
                decimals: (t['km'] as num) < 100 ? 1 : 0,
              ),
            ),
          if (((t['hours'] as num?) ?? 0) > 0)
            (
              'HORAS',
              rewindNumber(
                t['hours'] as num,
                decimals: (t['hours'] as num) < 10 ? 1 : 0,
              ),
            ),
          if (((t['longestStreak'] as num?) ?? 0) >= 2)
            ('MEJOR RACHA', '${t['longestStreak']} días'),
          if (gym != null)
            ('ENTRENOS GYM', rewindNumber(gym['workouts'] as num)),
          if (steps != null) ('PASOS', rewindNumber(steps['total'] as num)),
        ].take(6).toList();
    return FittedBox(
      child: SizedBox(
        width: 360,
        height: 640,
        child: Container(
          color: AppTheme.background,
          padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(width: 10, height: 10, color: AppTheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'HYBRIDPACE',
                    style: AppTheme.mono(size: 12, weight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 36),
              Text(
                'REWIND',
                style: AppTheme.mono(
                  size: 14,
                  weight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
              Text(
                '${rewind['year']}',
                style: AppTheme.displayLarge.copyWith(
                  fontSize: 96,
                  height: 0.95,
                  letterSpacing: -4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                (rewind['name'] ?? '').toString(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.headlineMedium,
              ),
              const Spacer(),
              for (var i = 0; i < stats.length; i += 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Row(
                    children: [
                      for (final s in stats.skip(i).take(2))
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.$1,
                                style: AppTheme.mono(
                                  size: 10,
                                  color: AppTheme.grey,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                s.$2,
                                style: AppTheme.displayLarge.copyWith(
                                  fontSize: 30,
                                  letterSpacing: -1,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              if (persona != null) ...[
                Container(height: 1, color: AppTheme.border),
                const SizedBox(height: 16),
                Text(
                  'TIPO DE ATLETA',
                  style: AppTheme.mono(size: 10, color: AppTheme.grey),
                ),
                const SizedBox(height: 2),
                Text(
                  persona['title'].toString(),
                  style: AppTheme.headlineLarge.copyWith(
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta de Inicio y fila de Perfil: aparecen solo en temporada (diciembre
/// y enero) y si el usuario tuvo actividad ese año.
class RewindEntry extends StatefulWidget {
  /// true = fila compacta (Perfil); false = tarjeta grande (Inicio).
  final bool compact;

  /// Solo para tests; por defecto [RewindApi.current].
  final Future<Map<String, dynamic>> Function()? load;

  const RewindEntry({super.key, this.compact = false, this.load});

  @override
  State<RewindEntry> createState() => _RewindEntryState();
}

class _RewindEntryState extends State<RewindEntry> {
  late final Future<Map<String, dynamic>> _data =
      (widget.load ?? RewindApi.current)();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _data,
      builder: (context, snap) {
        final d = snap.data;
        final rewind = d?['rewind'];
        if (d == null || d['available'] != true || rewind is! Map) {
          return const SizedBox.shrink();
        }
        final data = Map<String, dynamic>.from(rewind);
        void open() => Navigator.of(context).push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => RewindScreen(rewind: data),
          ),
        );
        final year = d['year'];
        if (widget.compact) {
          return ListTile(
            leading: Icon(Icons.auto_awesome, color: AppTheme.primary),
            title: Text('Tu Rewind $year'),
            subtitle: const Text('Tu año en HybridPace'),
            trailing: const Icon(Icons.chevron_right, color: AppTheme.darkGrey),
            onTap: open,
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Material(
            color: AppTheme.primary,
            shape: const RoundedRectangleBorder(borderRadius: AppTheme.corners),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: open,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'YA LLEGÓ',
                            style: AppTheme.mono(
                              size: 11,
                              weight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Tu Rewind $year',
                            style: AppTheme.headlineMedium.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            'Tus kilómetros, rachas y récords del año',
                            style: AppTheme.bodySmall.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.play_circle_fill,
                      size: 40,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
