import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/theme.dart';
import '../../services/arena_api.dart';
import '../run_features/rf_common.dart';
import 'arena_screen.dart' show skillValueText;

/// Una prueba personal (flexiones en 1 minuto, plancha máxima…): niveles,
/// historial y hacerla. reps60 = cuenta atrás de 60 s y un botón grande que
/// cuenta cada repetición; hold = cronómetro hasta que te detengas; max =
/// escribir cuántas seguidas.
class SkillTestScreen extends StatefulWidget {
  final Map<String, dynamic> test;
  final ArenaApi api;

  /// Segundos de la prueba de 1 minuto (más corto en tests).
  final int seconds;
  const SkillTestScreen({super.key, required this.test, this.api = const ArenaApi(), this.seconds = 60});

  @override
  State<SkillTestScreen> createState() => _SkillTestScreenState();
}

enum _Phase { idle, getReady, running, done }

class _SkillTestScreenState extends State<SkillTestScreen> {
  _Phase _phase = _Phase.idle;
  int _ready = 3;
  int _left = 0;
  int _elapsed = 0;
  int _count = 0;
  Timer? _timer;
  List<Map<String, dynamic>> _history = const [];
  Map<String, dynamic>? _result;
  late Map<String, dynamic> _t = widget.test;

  String get _kind => _t['kind'].toString();

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final d = await widget.api.skillHistory(_t['key'].toString());
      if (mounted) setState(() => _history = (d['attempts'] as List).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList());
    } catch (_) {}
  }

  void _start() {
    if (_kind == 'max') {
      _askValue(null);
      return;
    }
    setState(() {
      _phase = _Phase.getReady;
      _ready = 3;
      _count = 0;
      _elapsed = 0;
      _left = widget.seconds;
      _result = null;
    });
    HapticFeedback.mediumImpact();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_phase == _Phase.getReady) {
        if (_ready > 1) {
          setState(() => _ready--);
          HapticFeedback.mediumImpact();
        } else {
          setState(() => _phase = _Phase.running);
          HapticFeedback.heavyImpact();
        }
        return;
      }
      if (_kind == 'hold') {
        setState(() => _elapsed++);
        return;
      }
      if (_left > 1) {
        setState(() => _left--);
        if (_left <= 5) HapticFeedback.selectionClick();
      } else {
        _finish();
      }
    });
  }

  void _finish() {
    _timer?.cancel();
    HapticFeedback.heavyImpact();
    setState(() {
      _left = 0;
      _phase = _Phase.done;
    });
    _askValue(_kind == 'hold' ? _elapsed : _count);
  }

  Future<void> _askValue(int? value) async {
    final ctrl = TextEditingController(text: value == null || value == 0 ? '' : '$value');
    final unit = _kind == 'hold' ? 'segundos' : _t['unit'].toString();
    final v = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: Text(_kind == 'max' ? '¿Cuántas hiciste seguidas?' : '¡Tiempo!'),
        content: TextField(
          key: const ValueKey('skillValue'),
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: 'Total ($unit)', helperText: 'Corrígelo si el conteo no fue exacto'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Descartar')),
          FilledButton(key: const ValueKey('skillSave'), onPressed: () => Navigator.pop(c, int.tryParse(ctrl.text)), child: const Text('Guardar')),
        ],
      ),
    );
    if (!mounted) return;
    if (v == null || v <= 0) {
      setState(() => _phase = _Phase.idle);
      return;
    }
    try {
      final d = await widget.api.saveAttempt(_t['key'].toString(), v);
      if (!mounted) return;
      setState(() {
        _result = d;
        _phase = _Phase.idle;
        _t = {..._t, 'best': d['best'], 'tier': d['tier'], 'next': d['next'], 'toNext': d['toNext'], 'pct': d['pct'], 'done': true};
      });
      _loadHistory();
    } catch (e) {
      if (mounted) {
        setState(() => _phase = _Phase.idle);
        rfSnack(context, rfError(e));
      }
    }
  }

  void _cancel() {
    _timer?.cancel();
    setState(() => _phase = _Phase.idle);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _phase == _Phase.idle || _phase == _Phase.done,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_t['label'].toString())),
        body: _phase == _Phase.getReady || _phase == _Phase.running ? _runner() : _info(),
      ),
    );
  }

  Widget _runner() {
    if (_phase == _Phase.getReady) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('¡Prepárate!', style: TextStyle(fontSize: 22, color: AppTheme.grey)),
          Text('$_ready', key: const ValueKey('skillReady'), style: const TextStyle(fontSize: 120, fontWeight: FontWeight.w800)),
        ]),
      );
    }
    if (_kind == 'hold') {
      final m = _elapsed ~/ 60;
      final s = (_elapsed % 60).toString().padLeft(2, '0');
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Aguanta…', style: TextStyle(fontSize: 22, color: AppTheme.grey)),
          Text('$m:$s', key: const ValueKey('skillClock'), style: const TextStyle(fontSize: 96, fontWeight: FontWeight.w800)),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const ValueKey('skillStop'),
            style: FilledButton.styleFrom(minimumSize: const Size(220, 64)),
            onPressed: _finish,
            icon: const Icon(Icons.stop),
            label: const Text('Ya no aguanto', style: TextStyle(fontSize: 18)),
          ),
        ]),
      );
    }
    return Column(children: [
      const SizedBox(height: 16),
      Text('$_left s', key: const ValueKey('skillLeft'),
          style: TextStyle(fontSize: 48, fontWeight: FontWeight.w800, color: _left <= 5 ? AppTheme.error : AppTheme.white)),
      const Text('Toca el círculo en cada repetición', style: TextStyle(color: AppTheme.grey)),
      Expanded(
        child: Center(
          child: GestureDetector(
            key: const ValueKey('skillTap'),
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() => _count++);
            },
            child: Container(
              width: 240,
              height: 240,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: AppTheme.primary.withValues(alpha: 0.2), border: Border.all(color: AppTheme.primary, width: 4)),
              child: Text('$_count', key: const ValueKey('skillCount'), style: const TextStyle(fontSize: 88, fontWeight: FontWeight.w800)),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 32),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          OutlinedButton(onPressed: _count > 0 ? () => setState(() => _count--) : null, child: const Text('−1')),
          const SizedBox(width: 16),
          TextButton(onPressed: _cancel, child: const Text('Cancelar')),
        ]),
      ),
    ]);
  }

  Widget _info() {
    final tier = _t['tier'] as Map?;
    final next = _t['next'] as Map?;
    final done = _t['done'] == true;
    final thresholds = ((_t['thresholds'] as List?) ?? const []).map((e) => (e as num).toInt()).toList();
    const names = ['Bronce', 'Plata', 'Oro', 'Platino', 'Diamante', 'Leyenda'];
    final r = _result;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      if (r != null)
        Card(
          color: AppTheme.surfaceAlt,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              r['levelUp'] == true
                  ? '🎉 ¡Subiste a ${(r['tier'] as Map)['name']}! ${skillValueText(_t, r['value'])}'
                  : r['isRecord'] == true
                      ? '🏅 ¡Nuevo récord: ${skillValueText(_t, r['value'])}!'
                      : 'Anotado: ${skillValueText(_t, r['value'])}. Tu mejor marca sigue en ${skillValueText(_t, r['best'])}.',
              key: const ValueKey('skillResult'),
              style: AppTheme.titleMedium,
            ),
          ),
        ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(done ? 'Nivel ${tier?['name']}' : 'Sin nivel aún', style: AppTheme.titleLarge.copyWith(color: Color(tierColorValue(tier?['color'])))),
            const SizedBox(height: 4),
            Text(
              done
                  ? 'Mejor marca: ${skillValueText(_t, _t['best'])}${next == null ? '' : ' · te faltan ${skillValueText(_t, _t['toNext'])} para ${next['name']}'}'
                  : _kind == 'reps60'
                      ? 'Tienes 1 minuto: haz todas las que puedas con buena técnica.'
                      : _kind == 'hold'
                          ? 'Aguanta todo lo que puedas con buena postura y toca parar.'
                          : 'Haz todas las que puedas seguidas, sin soltarte.',
              style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < names.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  SizedBox(width: 90, child: Text(names[i], style: TextStyle(fontWeight: tier?['index'] == i ? FontWeight.w800 : FontWeight.w400))),
                  Text(i == 0 ? 'para empezar' : 'desde ${skillValueText(_t, thresholds.length >= i ? thresholds[i - 1] : 0)}',
                      style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
                ]),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        key: const ValueKey('skillStart'),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        onPressed: _start,
        icon: const Icon(Icons.play_arrow),
        label: Text(_kind == 'max' ? 'Anotar mi marca' : 'Empezar'),
      ),
      if (_history.isNotEmpty) ...[
        const RfSectionTitle('Tus intentos'),
        for (final h in _history.take(10))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Expanded(child: Text(_date(h['at']))),
              Text(skillValueText(_t, h['value'])),
            ]),
          ),
      ],
      const SizedBox(height: 12),
      const Text('Calienta antes. Si sientes dolor (no cansancio), para. Los niveles son una guía para ir mejorando, no una evaluación médica.',
          style: TextStyle(color: AppTheme.darkGrey, fontSize: 12)),
    ]);
  }

  String _date(Object? iso) {
    final d = DateTime.tryParse(iso.toString())?.toLocal();
    return d == null ? '' : '${d.day}/${d.month}/${d.year}';
  }
}
