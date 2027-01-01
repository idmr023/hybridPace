import 'dart:async';

import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../services/duels_api.dart';
import '../../services/pose_source.dart';
import '../../utils/rep_counter.dart';
import '../../widgets/ui_kit.dart';
import '../run_features/rf_common.dart';
import 'rep_session_screen.dart';

/// Duelos: series de 60 s contadas con la cámara contra alguien de tu nivel.
/// Diferido (dejas tu marca y tiene 24 h para batirla) o en vivo (los dos a la
/// vez). El que gana suma puntos de rango y el que pierde resta. Ver docs/DUELS.md.
class DuelsScreen extends StatefulWidget {
  final DuelsApi api;
  final PoseSource Function()? sourceFactory;
  final Duration pollEvery;
  const DuelsScreen({super.key, this.api = const DuelsApi(), this.sourceFactory, this.pollEvery = const Duration(seconds: 2)});

  @override
  State<DuelsScreen> createState() => _DuelsScreenState();
}

class _DuelsScreenState extends State<DuelsScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  CamExercise _exercise = CamExercise.pushups;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.api.home();
      if (mounted) {
        setState(() {
          _data = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = rfError(e));
    }
  }

  int get _seconds => (_data?['setSeconds'] as num?)?.toInt() ?? 60;
  int get _stake => (_data?['stake'] as num?)?.toInt() ?? 0;
  Map<String, dynamic> get _tier => Map<String, dynamic>.from((_data?['tier'] as Map?) ?? const {'name': 'Bronce', 'color': '#CD7F32'});

  Color _hex(String? h, Color fallback) {
    final v = int.tryParse((h ?? '').replaceFirst('#', ''), radix: 16);
    return v == null ? fallback : Color(0xFF000000 | v);
  }

  List<Map<String, dynamic>> _list(String key) =>
      ((_data?[key] as List?) ?? const []).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  Future<RepSetResult?> _doSet({DateTime? startAt, String? target}) => Navigator.push<RepSetResult>(
        context,
        MaterialPageRoute(
          builder: (_) => RepSessionScreen(
            exercise: _exercise,
            source: widget.sourceFactory?.call(),
            seconds: _seconds,
            startAt: startAt,
            target: target,
          ),
        ),
      );

  Future<void> _guard(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
      _load();
    }
  }

  // ───── Diferido ─────

  Future<void> _findRival() => _guard(() async {
        final r = await widget.api.find(_exercise.key);
        final duel = r['duel'] as Map?;
        if (!mounted) return;
        if (duel != null) {
          await _playAccepted(Map<String, dynamic>.from(duel));
          return;
        }
        final go = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Nadie de tu nivel ahora'),
            content: Text('Haz tu serie de ${_seconds}s: tu marca queda como reto abierto 24 h para alguien de tu nivel. Si gana, suma; si pierde, sumas tú.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Ahora no')),
              FilledButton(key: const ValueKey('duelOpenConfirm'), onPressed: () => Navigator.pop(c, true), child: const Text('Hacer mi serie')),
            ],
          ),
        );
        if (go != true || !mounted) return;
        final set = await _doSet();
        if (set == null || !mounted) return;
        if (set.reps < 1) {
          rfSnack(context, 'La cámara no contó repeticiones: prueba otra vez con todo el cuerpo a la vista');
          return;
        }
        await widget.api.open(_exercise.key, set.toJson());
        if (mounted) rfSnack(context, 'Reto publicado: ${set.reps} ${_exercise.label.toLowerCase()}. Te avisamos el resultado aquí.');
      });

  Future<void> _playAccepted(Map<String, dynamic> duel) async {
    final ex = CamExerciseInfo.fromKey(duel['exercise']?.toString());
    if (ex != null) _exercise = ex;
    final opp = Map<String, dynamic>.from((duel['opponent'] as Map?) ?? const {});
    final mark = opp['reps'];
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Rival: ${opp['name'] ?? 'Atleta'}'),
        content: Text('Nivel ${opp['level'] ?? 0} · hizo $mark ${_exercise.label.toLowerCase()} en ${_seconds}s.\nSupéralo para ganar +$_stake puntos. Si no, pierdes. Tienes 15 min.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Luego')),
          FilledButton(key: const ValueKey('duelPlayConfirm'), onPressed: () => Navigator.pop(c, true), child: const Text('¡Vamos!')),
        ],
      ),
    );
    if (go != true || !mounted) return;
    final set = await _doSet(target: 'Marca a batir: $mark');
    if (set == null || !mounted) return;
    final r = await widget.api.play(duel['id'].toString(), set.toJson());
    if (mounted) await _showResult(Map<String, dynamic>.from(r['duel'] as Map));
  }

  // ───── En vivo ─────

  Future<void> _goLive() => _guard(() async {
        var duel = Map<String, dynamic>.from((await widget.api.live(_exercise.key))['duel'] as Map);
        if (!mounted) return;
        if (duel['status'] == 'waiting') {
          final ready = await showDialog<Map<String, dynamic>>(
            context: context,
            barrierDismissible: false,
            builder: (_) => _LiveWaitDialog(api: widget.api, id: duel['id'].toString(), every: widget.pollEvery),
          );
          if (ready == null) {
            try {
              await widget.api.cancel(duel['id'].toString());
            } catch (_) {
              // Si ya venció, no hay nada que retirar.
            }
            return;
          }
          duel = ready;
        }
        if (!mounted || duel['status'] != 'ready') return;
        // Hora de inicio del servidor llevada al reloj del teléfono.
        final serverNow = DateTime.tryParse('${duel['serverNow']}');
        final startAt = DateTime.tryParse('${duel['startAt']}');
        if (startAt == null) return;
        final skew = serverNow == null ? Duration.zero : serverNow.difference(DateTime.now());
        final localStart = startAt.subtract(skew).toLocal();
        final opp = Map<String, dynamic>.from((duel['opponent'] as Map?) ?? const {});
        final set = await _doSet(startAt: localStart, target: 'En vivo contra ${opp['name'] ?? 'tu rival'}');
        if (set == null || !mounted) return;
        var r = Map<String, dynamic>.from((await widget.api.play(duel['id'].toString(), set.toJson()))['duel'] as Map);
        if (r['status'] != 'done' && mounted) {
          r = await showDialog<Map<String, dynamic>>(
                context: context,
                barrierDismissible: false,
                builder: (_) => _LiveWaitDialog(api: widget.api, id: duel['id'].toString(), every: widget.pollEvery, untilDone: true),
              ) ??
              r;
        }
        if (mounted && r['status'] == 'done') await _showResult(r);
      });

  // ───── Resultado ─────

  Future<void> _showResult(Map<String, dynamic> d) {
    final me = Map<String, dynamic>.from((d['me'] as Map?) ?? const {});
    final opp = Map<String, dynamic>.from((d['opponent'] as Map?) ?? const {});
    final pts = (me['points'] as num?)?.toInt() ?? 0;
    final w = d['winner'];
    final title = w == 'me' ? '¡Ganaste!' : w == 'opponent' ? 'Perdiste esta vez' : 'Empate';
    return showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        key: const ValueKey('duelResult'),
        title: Text(title),
        content: Text(
          '${me['reps'] ?? 0} vs ${opp['reps'] ?? 0} con ${opp['name'] ?? 'tu rival'}.\n'
          '${pts > 0 ? '+$pts puntos de rango' : pts < 0 ? '$pts puntos de rango' : 'Sin cambio de puntos'}',
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Listo'))],
      ),
    );
  }

  // ───── Pantalla ─────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Duelos')),
      body: _data == null
          ? (_error == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(children: [RfEmpty(icon: Icons.cloud_off, title: 'No se pudo cargar', subtitle: _error)]))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  _hero(),
                  const SectionLabel('Elige el ejercicio'),
                  _picker(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            key: const ValueKey('duelFind'),
                            onPressed: _busy ? null : _findRival,
                            icon: const Icon(Icons.person_search),
                            label: const Text('Buscar rival'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const ValueKey('duelLive'),
                            onPressed: _busy ? null : _goLive,
                            icon: const Icon(Icons.bolt),
                            label: const Text('En vivo'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(
                      'Buscar rival: aceptas un reto de alguien de tu nivel o dejas el tuyo 24 h. En vivo: contra alguien conectado ahora, a la vez.',
                      style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
                    ),
                  ),
                  ..._activeSection(),
                  ..._historySection(),
                ],
              ),
            ),
    );
  }

  Widget _hero() {
    final color = _hex(_tier['color']?.toString(), AppTheme.primary);
    final rec = Map<String, dynamic>.from((_data?['record'] as Map?) ?? const {});
    final waiting = (_data?['waiting'] as num?)?.toInt() ?? 0;
    return Container(
      key: const ValueKey('duelHero'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.panel(borderColor: color.withValues(alpha: 0.6)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, color: color, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${_tier['name']} · nivel ${_data?['level'] ?? 0}', style: AppTheme.titleMedium.copyWith(color: AppTheme.white, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('Cada duelo: ±$_stake puntos de rango', style: AppTheme.bodyMedium.copyWith(color: AppTheme.grey)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: StatBlock(label: 'Ganados', value: '${rec['wins'] ?? 0}')),
              Expanded(child: StatBlock(label: 'Perdidos', value: '${rec['losses'] ?? 0}')),
              Expanded(child: StatBlock(label: 'Empates', value: '${rec['draws'] ?? 0}')),
            ],
          ),
          if (waiting > 0) ...[
            const SizedBox(height: 12),
            Text(
              waiting == 1 ? '1 reto de tu nivel espera rival' : '$waiting retos de tu nivel esperan rival',
              key: const ValueKey('duelWaiting'),
              style: AppTheme.bodySmall.copyWith(color: AppTheme.secondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _picker() => SizedBox(
        height: 108,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            for (final e in CamExercise.values)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: InkWell(
                  key: ValueKey('duelEx-${e.key}'),
                  borderRadius: AppTheme.corners,
                  onTap: () => setState(() => _exercise = e),
                  child: Container(
                    width: 104,
                    padding: const EdgeInsets.all(10),
                    decoration: AppTheme.panel(
                      color: e == _exercise ? AppTheme.primary.withValues(alpha: 0.14) : null,
                      borderColor: e == _exercise ? AppTheme.primary : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(e.emoji, style: const TextStyle(fontSize: 26)),
                        const SizedBox(height: 6),
                        Text(e.label, textAlign: TextAlign.center, maxLines: 2, style: AppTheme.bodySmall.copyWith(color: AppTheme.white)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  String _exLabel(Map<String, dynamic> d) {
    final e = CamExerciseInfo.fromKey(d['exercise']?.toString());
    return e == null ? 'Duelo' : '${e.emoji} ${e.label}';
  }

  String _hoursLeft(String? iso) {
    final t = DateTime.tryParse(iso ?? '');
    if (t == null) return '';
    final d = t.difference(DateTime.now());
    if (d.isNegative) return 'vencido';
    return d.inHours >= 1 ? 'vence en ${d.inHours} h' : 'vence en ${d.inMinutes} min';
  }

  List<Widget> _activeSection() {
    final active = _list('active');
    if (active.isEmpty) return const [];
    return [
      const SectionLabel('En juego'),
      RowGroup(children: [
        for (final d in active)
          NavRow(
            key: ValueKey('duel-${d['id']}'),
            icon: d['mode'] == 'live' ? Icons.bolt : Icons.hourglass_top,
            iconColor: AppTheme.primary,
            title: '${_exLabel(d)} · ${(d['me'] as Map?)?['reps'] ?? '-'}',
            subtitle: switch (d['status']) {
              'open' => 'Esperando rival · ${_hoursLeft(d['expiresAt']?.toString())} · toca para retirarlo',
              'accepted' when d['role'] == 'rival' => 'Te toca: supera ${(d['opponent'] as Map?)?['reps']} · toca para jugar',
              'accepted' => '${(d['opponent'] as Map?)?['name']} está haciendo su serie',
              _ => 'En vivo',
            },
            onTap: () async {
              if (d['status'] == 'open') {
                await _guard(() async {
                  await widget.api.cancel(d['id'].toString());
                  if (mounted) rfSnack(context, 'Reto retirado');
                });
              } else if (d['status'] == 'accepted' && d['role'] == 'rival') {
                await _guard(() => _playAccepted(d));
              }
            },
          ),
      ]),
    ];
  }

  List<Widget> _historySection() {
    final hist = _list('history').where((d) => d['status'] == 'done').toList();
    if (hist.isEmpty) {
      return [
        const SizedBox(height: 24),
        const RfEmpty(icon: Icons.sports_mma_outlined, title: 'Aún no tienes duelos', subtitle: 'Elige un ejercicio y busca rival. La cámara cuenta: nada de trampas.'),
      ];
    }
    return [
      const SectionLabel('Últimos duelos'),
      RowGroup(children: [
        for (final d in hist.take(10))
          () {
            final me = Map<String, dynamic>.from((d['me'] as Map?) ?? const {});
            final opp = Map<String, dynamic>.from((d['opponent'] as Map?) ?? const {});
            final pts = (me['points'] as num?)?.toInt() ?? 0;
            final w = d['winner'];
            return NavRow(
              icon: w == 'me' ? Icons.emoji_events : w == 'opponent' ? Icons.trending_down : Icons.drag_handle,
              iconColor: w == 'me' ? AppTheme.tertiary : w == 'opponent' ? AppTheme.error : AppTheme.grey,
              title: '${w == 'me' ? 'Ganaste' : w == 'opponent' ? 'Perdiste' : 'Empate'} · ${_exLabel(d)}',
              subtitle: '${me['reps'] ?? 0} vs ${opp['reps'] ?? 0} · ${opp['name'] ?? 'rival'} · ${pts > 0 ? '+$pts' : '$pts'} puntos',
              onTap: () => _showResult(d),
            );
          }(),
      ]),
    ];
  }
}

/// Espera en vivo: hasta que aparezca rival o (con [untilDone]) hasta que el
/// rival envíe su serie. Devuelve el duelo o null si se cancela o vence.
class _LiveWaitDialog extends StatefulWidget {
  final DuelsApi api;
  final String id;
  final Duration every;
  final bool untilDone;
  const _LiveWaitDialog({required this.api, required this.id, required this.every, this.untilDone = false});

  @override
  State<_LiveWaitDialog> createState() => _LiveWaitDialogState();
}

class _LiveWaitDialogState extends State<_LiveWaitDialog> {
  Timer? _t;
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(widget.every, (_) => _poll());
  }

  Future<void> _poll() async {
    _ticks++;
    try {
      final d = Map<String, dynamic>.from((await widget.api.get(widget.id))['duel'] as Map);
      if (!mounted) return;
      final s = d['status'];
      if ((!widget.untilDone && s == 'ready') || s == 'done') {
        _t?.cancel();
        Navigator.pop(context, d);
      } else if (s == 'expired' || s == 'cancelled') {
        _t?.cancel();
        Navigator.pop(context);
        rfSnack(context, widget.untilDone ? 'El duelo venció' : 'Nadie de tu nivel se conectó. Prueba «Buscar rival»: tu reto queda 24 h.');
      } else {
        setState(() {});
      }
    } catch (_) {
      // Un fallo de red: se reintenta en el siguiente tic.
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const ValueKey('duelLiveWait'),
        title: Text(widget.untilDone ? 'Esperando la serie de tu rival…' : 'Buscando a alguien de tu nivel…'),
        content: Row(children: [
          const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 16),
          Expanded(child: Text(widget.untilDone ? 'Tu serie ya llegó.' : 'Conectados ahora, mismo ejercicio. ${_ticks * widget.every.inSeconds} s')),
        ]),
        actions: [
          if (!widget.untilDone) TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        ],
      );
}
