import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/theme.dart';
import '../../services/arena_api.dart';
import '../../services/pedometer_service.dart';
import '../../widgets/player_avatar.dart';
import '../run_features/rf_common.dart';
import 'arena_screen.dart' show arenaAmount;

/// Un reto entre amigos: ranking, anotar lo que hiciste ("+20 flexiones"),
/// deshacer lo de hoy, código para invitar y salir.
class ArenaDetailScreen extends StatefulWidget {
  final String id;
  final ArenaApi api;

  /// Pasos del podómetro de hoy (en tests se reemplaza).
  final int? Function()? pedometerSteps;
  const ArenaDetailScreen({super.key, required this.id, this.api = const ArenaApi(), this.pedometerSteps});

  @override
  State<ArenaDetailScreen> createState() => _ArenaDetailScreenState();
}

class _ArenaDetailScreenState extends State<ArenaDetailScreen> {
  Map<String, dynamic>? _c;
  String? _error;
  bool _saving = false;
  final _amount = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await widget.api.detail(widget.id);
      if (!mounted) return;
      setState(() {
        _c = Map<String, dynamic>.from(d['challenge'] as Map);
        _error = null;
      });
      final type = _c!['type'] as Map;
      if (type['mode'] == 'daily' && _amount.text.isEmpty) {
        final steps = widget.pedometerSteps?.call() ?? (kIsWeb ? null : PedometerService.instance.todaySteps.value);
        if (steps != null && steps > 0) _amount.text = '$steps';
      }
    } catch (e) {
      if (mounted) setState(() => _error = rfError(e));
    }
  }

  Map<String, dynamic> get _type => Map<String, dynamic>.from(_c!['type'] as Map);

  Future<void> _log(num amount) async {
    setState(() => _saving = true);
    try {
      final d = await widget.api.log(widget.id, amount);
      if (!mounted) return;
      _amount.clear();
      final saved = d['amount'] as num;
      rfSnack(context, d['trimmed'] == true
          ? 'Llegaste al tope del día: se anotaron ${arenaAmount(saved, _type['unit'])}'
          : _type['mode'] == 'check'
              ? '¡Día anotado! 💪'
              : '+${arenaAmount(saved, _type['unit'])} ✅');
      await _load();
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _logTyped() {
    final n = num.tryParse(_amount.text.trim().replaceAll(',', '.'));
    if (n == null || n <= 0) {
      rfSnack(context, 'Escribe cuántos ${_type['unit']}');
      return;
    }
    _log(n);
  }

  Future<void> _undo(String logId) async {
    try {
      await widget.api.undo(widget.id, logId);
      await _load();
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    }
  }

  Future<void> _leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Salir del reto?'),
        content: const Text('Se borra lo que anotaste en este reto. Si eres el último, el reto se elimina.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salir')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.leave(widget.id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    }
  }

  Future<void> _inviteMore() async {
    List<Map<String, dynamic>> friends;
    try {
      friends = ((await widget.api.friends())['friends'] as List).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
      return;
    }
    final inIds = {
      for (final r in (_c!['leaderboard'] as List)) (r as Map)['_id'].toString(),
      for (final r in (_c!['invited'] as List)) (r as Map)['_id'].toString(),
    };
    final options = friends.where((f) => !inIds.contains((f['user'] as Map)['_id'].toString())).toList();
    if (!mounted) return;
    if (options.isEmpty) {
      rfSnack(context, 'Todos tus amigos ya están aquí. Pásale el código a alguien más.');
      return;
    }
    final chosen = <String>{};
    final ok = await showModalBottomSheet<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Padding(padding: EdgeInsets.all(16), child: Text('Invitar amigos', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final f in options)
                  CheckboxListTile(
                    value: chosen.contains((f['user'] as Map)['_id'].toString()),
                    onChanged: (_) => set(() {
                      final id = (f['user'] as Map)['_id'].toString();
                      chosen.contains(id) ? chosen.remove(id) : chosen.add(id);
                    }),
                    title: Text((f['user'] as Map)['name'].toString()),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Invitar')),
            ),
          ]),
        ),
      ),
    );
    if (ok != true || chosen.isEmpty) return;
    try {
      await widget.api.invite(widget.id, chosen.toList());
      if (mounted) rfSnack(context, 'Invitación enviada');
      _load();
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Scaffold(
      appBar: AppBar(
        title: Text(c?['title']?.toString() ?? 'Reto', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (c != null)
            PopupMenuButton<String>(
              tooltip: 'Opciones',
              onSelected: (v) => v == 'leave' ? _leave() : _inviteMore(),
              itemBuilder: (_) => [
                if (c['canLog'] == true && (c['mode'] == 'group' || (c['leaderboard'] as List).length < 2))
                  const PopupMenuItem(value: 'invite', child: Text('Invitar amigos')),
                const PopupMenuItem(value: 'leave', child: Text('Salir del reto')),
              ],
            ),
        ],
      ),
      body: c == null
          ? (_error == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(children: [RfEmpty(icon: Icons.cloud_off, title: 'No se pudo cargar', subtitle: _error)]))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _header(c),
                  if (c['canLog'] == true) _logCard(c),
                  const RfSectionTitle('Ranking'),
                  ..._ranking(c),
                  if ((c['invited'] as List).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Invitados sin responder: ${(c['invited'] as List).map((u) => (u as Map)['name']).join(', ')}',
                          style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
                    ),
                  if ((c['recent'] as List).isNotEmpty) ...[
                    const RfSectionTitle('Lo último'),
                    for (final r in (c['recent'] as List).cast<Map>())
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(
                          '${(r['user'] as Map?)?['name'] ?? 'Alguien'}: ${_type['mode'] == 'check' ? 'entrenó' : '+${arenaAmount(r['amount'], _type['unit'])}'} · ${r['day']}',
                          style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _header(Map<String, dynamic> c) {
    final end = DateTime.tryParse(c['endDate'].toString())?.toLocal();
    final left = end?.difference(DateTime.now());
    final finished = c['status'] == 'finished';
    final when = finished
        ? 'Terminó'
        : left == null
            ? ''
            : left.inHours < 24
                ? 'Quedan ${left.inHours < 1 ? 'minutos' : '${left.inHours} h'}'
                : 'Quedan ${left.inDays} días';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Text('${_type['emoji']}', style: const TextStyle(fontSize: 40)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${_type['label']} · ${c['mode'] == 'group' ? 'grupo' : '1 vs 1'}', style: AppTheme.titleMedium),
              Text('$when · ${c['durationDays']} ${c['durationDays'] == 1 ? 'día' : 'días'}', style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
              if (!finished)
                InkWell(
                  key: const ValueKey('arenaCopyCode'),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: c['code'].toString()));
                    rfSnack(context, 'Código copiado');
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Código: ${c['code']}  📋', style: AppTheme.bodySmall.copyWith(color: AppTheme.secondary)),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _logCard(Map<String, dynamic> c) {
    final t = _type;
    final mode = t['mode'];
    final myToday = c['myToday'] as num? ?? 0;
    final quick = ((t['quick'] as List?) ?? const []).map((e) => e as num).toList();
    final logs = (c['myTodayLogs'] as List).cast<Map>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            mode == 'check'
                ? (myToday >= 1 ? '✅ Hoy ya entrenaste' : '¿Entrenaste hoy?')
                : 'Hoy llevas ${arenaAmount(myToday, t['unit'])}',
            style: AppTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          if (mode == 'check')
            FilledButton.icon(
              key: const ValueKey('arenaCheck'),
              onPressed: _saving || myToday >= 1 ? null : () => _log(1),
              icon: const Icon(Icons.check),
              label: const Text('Hoy entrené'),
            )
          else ...[
            if (quick.isNotEmpty)
              Wrap(spacing: 8, children: [
                for (final q in quick)
                  ActionChip(
                    key: ValueKey('arenaQuick_$q'),
                    label: Text('+${arenaAmount(q, '')}'),
                    onPressed: _saving ? null : () => _log(q),
                  ),
              ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('arenaAmount'),
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    isDense: true,
                    border: const OutlineInputBorder(),
                    hintText: mode == 'daily' ? 'Pasos de hoy' : 'Cuántos ${t['unit']}',
                    helperText: mode == 'daily' ? 'Es el total del día: si anotas más, se reemplaza' : null,
                  ),
                  onSubmitted: (_) => _logTyped(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(key: const ValueKey('arenaLog'), onPressed: _saving ? null : _logTyped, child: Text(mode == 'daily' ? 'Guardar' : 'Añadir')),
            ]),
          ],
          if (logs.isNotEmpty && mode == 'add') ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final l in logs)
                InputChip(
                  label: Text('+${arenaAmount(l['amount'], '')}'),
                  onDeleted: () => _undo(l['id'].toString()),
                  deleteButtonTooltipMessage: 'Deshacer',
                ),
            ]),
          ],
        ]),
      ),
    );
  }

  List<Widget> _ranking(Map<String, dynamic> c) {
    final rows = (c['leaderboard'] as List).cast<Map>();
    final top = rows.isEmpty ? 0 : ((rows.first['total'] as num?) ?? 0);
    final winners = ((c['winners'] as List?) ?? const []).map((e) => e.toString()).toSet();
    return [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            SizedBox(width: 28, child: Text('${r['rank']}º', style: AppTheme.titleMedium)),
            PlayerAvatar(radius: 16, avatarType: r['avatar']?.toString()),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text('${r['name']}${r['isMe'] == true ? ' (tú)' : ''}${winners.contains(r['_id'].toString()) ? ' 🏆' : ''}',
                        style: TextStyle(fontWeight: r['isMe'] == true ? FontWeight.w700 : FontWeight.w500)),
                  ),
                  Text(arenaAmount(r['total'], _type['unit'])),
                ]),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: top > 0 ? ((r['total'] as num?) ?? 0) / top : 0,
                    minHeight: 5,
                    color: r['isMe'] == true ? AppTheme.primary : AppTheme.secondary,
                    backgroundColor: AppTheme.border,
                  ),
                ),
              ]),
            ),
          ]),
        ),
    ];
  }
}
