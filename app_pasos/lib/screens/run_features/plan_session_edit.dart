import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/theme.dart';
import '../../services/run_features_api.dart';
import 'plan_session_sheet.dart';
import 'rf_common.dart';

/// Guarda los cambios de una sesión (`PUT /plan/sessions/:id`).
typedef SessionSaver = Future<void> Function(Map<String, dynamic> changes);

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _kmText(num? km) => km == null || km <= 0 ? '' : '${km % 1 == 0 ? km.toInt() : km}'.replaceAll('.', ',');

/// Editar qué se corre un día del plan propio: tipo, nombre, km, día y
/// detalle. [range] = `plan.edit` del servidor ({from, to}: entre qué días se
/// puede mover). Devuelve true si guardó. Los planes de un coach no se editan
/// aquí: el atleta le pide el cambio.
Future<bool> editPlanSession(BuildContext context, Map s, Map range, {SessionSaver? save}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(4))),
    builder: (_) => _SessionEditor(
      session: s,
      range: range,
      save: save ?? (c) async => RunFeaturesApi.instance.put('/plan/sessions/${s['_id']}', c),
    ),
  );
  return saved == true;
}

class _SessionEditor extends StatefulWidget {
  final Map session;
  final Map range;
  final SessionSaver save;
  const _SessionEditor({required this.session, required this.range, required this.save});

  @override
  State<_SessionEditor> createState() => _SessionEditorState();
}

class _SessionEditorState extends State<_SessionEditor> {
  Map get _s => widget.session;
  bool get _isRace => _s['type'] == 'race';
  bool get _done => _s['done'] == true;
  bool get _estimated => _s['kmEstimated'] == true;

  late String _type = '${_s['type'] ?? 'easy'}';
  late String _date = '${_s['date']}';
  late final _title = TextEditingController(text: '${_s['title'] ?? ''}');
  late final _detail = TextEditingController(text: '${_s['description'] ?? ''}');
  // Con km aproximados el campo va vacío: escribir algo los vuelve exactos.
  late final _km = TextEditingController(text: _initialKm);
  late final String _initialKm = _estimated ? '' : _kmText(_s['distanceKm'] as num?);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _detail.dispose();
    _km.dispose();
    super.dispose();
  }

  /// Solo lo que cambió: lo demás el servidor lo deja como está.
  Map<String, dynamic> get _changes {
    final km = _km.text.trim();
    return {
      if (_type != _s['type']) 'type': _type,
      if (_title.text.trim() != '${_s['title'] ?? ''}'.trim()) 'title': _title.text.trim(),
      if (_detail.text.trim() != '${_s['description'] ?? ''}'.trim()) 'description': _detail.text.trim(),
      if (km != _initialKm) 'distanceKm': km.replaceAll(',', '.'),
      if (_date != _s['date']) 'date': _date,
    };
  }

  String? get _invalid {
    if (_title.text.trim().isEmpty) return 'Ponle nombre a la sesión';
    final raw = _km.text.trim();
    if (raw.isEmpty) return _isRace ? 'La carrera necesita sus km' : null;
    final km = double.tryParse(raw.replaceAll(',', '.'));
    if (km == null || km < 0.1 || km > 300) return 'Los kilómetros van de 0,1 a 300';
    return null;
  }

  Future<void> _pickDate() async {
    final now = DateTime.parse(_date);
    final from = DateTime.parse('${widget.range['from']}');
    // La carrera marca el final del plan: es lo único que puede irse más allá.
    final to = _isRace ? DateTime(now.year + 1, now.month, now.day) : DateTime.parse('${widget.range['to']}');
    final d = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: from.isAfter(now) ? now : from,
      lastDate: to.isBefore(now) ? now : to,
      helpText: 'Elige el día',
    );
    if (d != null && mounted) setState(() => _date = _iso(d));
  }

  Future<void> _submit({bool swap = false}) async {
    final changes = _changes;
    if (changes.isEmpty) {
      Navigator.pop(context, false);
      return;
    }
    final invalid = _invalid;
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save({...changes, if (swap) 'swap': true});
      if (mounted) Navigator.pop(context, true);
    } on RfApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (e.code == 'DATE_TAKEN') {
        if (await _askSwap(e.message) && mounted) await _submit(swap: true);
      } else {
        setState(() => _error = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = rfError(e);
        });
      }
    }
  }

  Future<bool> _askSwap(String message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Las intercambio?'),
        content: Text('$message. Si las intercambias, esa pasa al ${_dayLabel('${_s['date']}')}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Elegir otro día')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Intercambiar')),
        ],
      ),
    );
    return ok == true;
  }

  static String _dayLabel(String date) => '${weekdayShort[DateTime.parse(date).weekday - 1].toLowerCase()} ${fmtDay(date)}';

  @override
  Widget build(BuildContext context) {
    final types = [
      for (final t in planTypeLabel.keys)
        if (t != 'rest' && (t != 'race' || _isRace)) t,
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Editar sesión', style: AppTheme.titleLarge),
          const SizedBox(height: 16),
          if (!_isRace) ...[
            DropdownButtonFormField<String>(
              initialValue: types.contains(_type) ? _type : 'easy',
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: [for (final t in types) DropdownMenuItem(value: t, child: Text(planTypeLabel[t]!))],
              onChanged: (v) => setState(() {
                // El nombre seguía al tipo ("Rodaje suave"): que lo siga siguiendo.
                if (_title.text.trim() == planTypeLabel[_type]) _title.text = planTypeLabel[v]!;
                _type = v!;
              }),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _title,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Qué toca', counterText: ''),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _km,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: InputDecoration(
              labelText: 'Kilómetros',
              suffixText: 'km',
              helperText: _isRace
                  ? null
                  : _estimated && planKm(_s).isNotEmpty
                      ? 'Sin km exactos: la app calcula ${planKm(_s)}. Escríbelos si los sabes.'
                      : 'Déjalo vacío si no tiene km exactos (series, técnica, por tiempo).',
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _detail,
            minLines: 2,
            maxLines: 5,
            maxLength: 400,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Detalle', hintText: 'Ej.: 15 min suave + 6x800 a 4:30 rec 2\'', counterText: ''),
          ),
          const SizedBox(height: 4),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: !_done,
            leading: const Icon(Icons.event),
            title: Text(_dayLabel(_date)[0].toUpperCase() + _dayLabel(_date).substring(1)),
            subtitle: Text(_done ? 'Ya está hecha: desmárcala para cambiarla de día' : 'Toca para cambiarla de día'),
            trailing: _done ? null : const Icon(Icons.edit_calendar),
            onTap: _pickDate,
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: AppTheme.bodySmall.copyWith(color: AppTheme.error)),
            ),
          const SizedBox(height: 16),
          Row(children: [
            TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancelar')),
            const Spacer(),
            FilledButton(onPressed: _saving ? null : _submit, child: Text(_saving ? 'Guardando…' : 'Guardar')),
          ]),
        ]),
      ),
    );
  }
}
