import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/theme.dart';
import '../../services/arena_api.dart';
import '../run_features/rf_common.dart';
import 'arena_detail_screen.dart';

/// Crear un reto entre amigos: tipo (10), 1 vs 1 o grupo, duración e
/// invitados. Al crearlo se muestra el código para quien no sea tu amigo.
class ArenaCreateScreen extends StatefulWidget {
  final ArenaApi api;

  /// Amigo ya elegido (botón "Retar" en Mis amigos).
  final String? friendId;

  /// Tipo ya elegido (tocado en «Elige un reto» de Inicio).
  final String? initialType;
  const ArenaCreateScreen({super.key, this.api = const ArenaApi(), this.friendId, this.initialType});

  @override
  State<ArenaCreateScreen> createState() => _ArenaCreateScreenState();
}

class _ArenaCreateScreenState extends State<ArenaCreateScreen> {
  List<Map<String, dynamic>> _types = const [];
  List<int> _durations = const [1, 3, 7, 14, 30];
  List<Map<String, dynamic>> _friends = const [];
  String? _type;
  String _mode = 'duel';
  int _days = 7;
  final Set<String> _invite = {};
  final _title = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.friendId != null) _invite.add(widget.friendId!);
    _type = widget.initialType;
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([widget.api.types(), widget.api.friends()]);
      if (!mounted) return;
      setState(() {
        _types = (r[0]['types'] as List).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _durations = (r[0]['durations'] as List).map((e) => (e as num).toInt()).toList();
        _friends = ((r[1]['friends'] as List?) ?? const []).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _type ??= _types.isNotEmpty ? _types[2 < _types.length ? 2 : 0]['key'].toString() : null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = rfError(e));
    }
  }

  void _toggleFriend(String id) {
    setState(() {
      if (_invite.contains(id)) {
        _invite.remove(id);
      } else {
        if (_mode == 'duel') _invite.clear();
        _invite.add(id);
      }
    });
  }

  Future<void> _create() async {
    if (_type == null) return;
    setState(() => _saving = true);
    try {
      final d = await widget.api.create(type: _type!, mode: _mode, durationDays: _days, title: _title.text.trim(), invite: _invite.toList());
      if (!mounted) return;
      setState(() => _saving = false);
      final code = d['code'].toString();
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('¡Reto creado!'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_invite.isNotEmpty) Text('Invitaste a ${_invite.length} amigo${_invite.length == 1 ? '' : 's'}. ', textAlign: TextAlign.center),
            const Text('Para que entre alguien más, pásale este código:', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            SelectableText(code, key: const ValueKey('arenaCreatedCode'), style: AppTheme.headlineMedium.copyWith(letterSpacing: 4)),
          ]),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                Navigator.pop(c);
              },
              child: const Text('Copiar código'),
            ),
            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Ver reto')),
          ],
        ),
      );
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ArenaDetailScreen(id: d['id'].toString(), api: widget.api)));
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo reto')),
      body: _types.isEmpty
          ? Center(child: _error == null ? const CircularProgressIndicator() : RfEmpty(icon: Icons.cloud_off, title: 'No se pudo cargar', subtitle: _error))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                const RfSectionTitle('¿Qué van a hacer?'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in _types)
                      ChoiceChip(
                        key: ValueKey('arenaType_${t['key']}'),
                        avatar: Text('${t['emoji']}'),
                        label: Text(t['label'].toString()),
                        selected: _type == t['key'],
                        onSelected: (_) => setState(() => _type = t['key'].toString()),
                      ),
                  ],
                ),
                if (_type != null) ...[
                  const SizedBox(height: 6),
                  Text(_typeHint(_types.firstWhere((t) => t['key'] == _type)), style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
                ],
                const RfSectionTitle('¿Contra quién?'),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'duel', label: Text('1 vs 1'), icon: Icon(Icons.person)),
                    ButtonSegment(value: 'group', label: Text('Grupo (hasta 20)'), icon: Icon(Icons.groups)),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (v) => setState(() {
                    _mode = v.first;
                    if (_mode == 'duel' && _invite.length > 1) {
                      final first = _invite.first;
                      _invite
                        ..clear()
                        ..add(first);
                    }
                  }),
                ),
                const RfSectionTitle('¿Cuánto dura?'),
                Wrap(spacing: 8, children: [
                  for (final d in _durations)
                    ChoiceChip(
                      label: Text(d == 1 ? '1 día' : '$d días'),
                      selected: _days == d,
                      onSelected: (_) => setState(() => _days = d),
                    ),
                ]),
                const RfSectionTitle('Nombre (opcional)'),
                TextField(
                  controller: _title,
                  maxLength: 40,
                  decoration: const InputDecoration(hintText: 'Ej. Flexiones de la oficina', border: OutlineInputBorder()),
                ),
                RfSectionTitle(_mode == 'duel' ? 'Invitar a un amigo' : 'Invitar amigos'),
                if (_friends.isEmpty)
                  const Text('Aún no tienes amigos agregados: crea el reto y pásale el código a quien quieras.',
                      style: TextStyle(color: AppTheme.grey)),
                for (final f in _friends)
                  CheckboxListTile(
                    key: ValueKey('arenaInvite_${(f['user'] as Map)['_id']}'),
                    contentPadding: EdgeInsets.zero,
                    value: _invite.contains((f['user'] as Map)['_id'].toString()),
                    onChanged: (_) => _toggleFriend((f['user'] as Map)['_id'].toString()),
                    title: Text((f['user'] as Map)['name'].toString()),
                    subtitle: Text('@${(f['user'] as Map)['username']}'),
                  ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const ValueKey('arenaCreate'),
                  onPressed: _saving || _type == null ? null : _create,
                  icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.flag),
                  label: const Text('Crear reto'),
                ),
              ],
            ),
    );
  }

  String _typeHint(Map<String, dynamic> t) {
    switch (t['mode']) {
      case 'daily':
        return 'Cada uno anota sus pasos del día dentro del reto (el podómetro lo propone). Gana quien sume más.';
      case 'check':
        return 'Cada día que entrenes marcas «Hoy entrené». Gana quien tenga más días.';
      default:
        return 'Cada uno anota dentro del reto lo que va haciendo (${t['unit']}). Gana quien sume más.';
    }
  }
}
