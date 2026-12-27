import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../screens/run_features/shoes_screen.dart';
import '../services/run_features_api.dart';
import 'ui_kit.dart';

/// «¿Con qué corriste?» dentro del detalle de una carrera: muestra la
/// zapatilla y deja cambiarla (sus km pasan de una a la otra). [kind] es
/// 'live' (carrera en vivo, [id] = código) o 'training' (sesión, [id] = _id).
class ShoePickerRow extends StatefulWidget {
  final String kind;
  final String id;

  /// Para tests.
  final Future<Map<String, dynamic>> Function(String path)? load;
  final Future<Map<String, dynamic>> Function(String path, Map<String, dynamic> body)? save;

  const ShoePickerRow({super.key, required this.kind, required this.id, this.load, this.save});

  @override
  State<ShoePickerRow> createState() => _ShoePickerRowState();
}

class _ShoePickerRowState extends State<ShoePickerRow> {
  Map<String, dynamic>? _data;

  String get _path => '/shoes/session/${widget.kind}/${Uri.encodeComponent(widget.id)}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await (widget.load ?? RunFeaturesApi.instance.get)(_path);
      if (mounted) setState(() => _data = d);
    } catch (_) {
      if (mounted) setState(() => _data = const {});
    }
  }

  List<Map<String, dynamic>> get _shoes =>
      ((_data?['shoes'] as List?) ?? const []).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  Map<String, dynamic>? get _current {
    final id = _data?['current'];
    for (final s in _shoes) {
      if (s['_id'].toString() == id) return s;
    }
    return null;
  }

  Future<void> _pick() async {
    final chosen = await showModalBottomSheet<Object>(
      context: context,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const ListTile(title: Text('¿Con qué zapatillas corriste?')),
          for (final s in _shoes)
            ListTile(
              key: ValueKey('shoe-${s['_id']}'),
              leading: Icon(s['_id'].toString() == _data?['current'] ? Icons.radio_button_checked : Icons.radio_button_off, color: AppTheme.primary),
              title: Text('${s['name']}'),
              subtitle: Text('${s['totalKm']} km'),
              onTap: () => Navigator.pop(ctx, s['_id'].toString()),
            ),
          if (_data?['current'] != null)
            ListTile(leading: const Icon(Icons.close), title: const Text('Sin zapatillas'), onTap: () => Navigator.pop(ctx, '')),
          ListTile(
            leading: const Icon(Icons.add),
            title: Text(_shoes.isEmpty ? 'Agregar mis zapatillas' : 'Mis zapatillas'),
            onTap: () => Navigator.pop(ctx, #manage),
          ),
        ]),
      ),
    );
    if (!mounted || chosen == null) return;
    if (chosen == #manage) {
      await pushScreen(context, const ShoesScreen());
      _load();
      return;
    }
    final id = chosen as String;
    try {
      await (widget.save ?? RunFeaturesApi.instance.put)(_path, {'shoeId': id.isEmpty ? null : id});
      _load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo guardar')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_data == null) return const SizedBox.shrink();
    final c = _current;
    return RowGroup(children: [
      NavRow(
        key: const ValueKey('shoe-picker'),
        icon: Icons.directions_run_outlined,
        title: c == null ? '¿Con qué zapatillas corriste?' : 'Zapatillas: ${c['name']}',
        subtitle: c == null
            ? 'Elígelas y se les suman los ${_data?['km'] ?? 0} km'
            : '${c['totalKm']} km en total${c['status'] == 'replace' ? ' · hora de cambiarlas' : c['status'] == 'warn' ? ' · se están gastando' : ''}',
        onTap: _pick,
      ),
    ]);
  }
}
