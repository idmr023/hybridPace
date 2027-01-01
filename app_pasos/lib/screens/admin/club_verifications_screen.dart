import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../services/club_directory.dart';
import '../../services/run_features_api.dart';
import '../../widgets/club_picker.dart';
import '../run_features/rf_common.dart';

/// Solo administradores de la plataforma (Menú → Mi cuenta → Verificar
/// clubes): revisa que quien creó un club de verdad representa a ese team
/// antes de que aparezca en la lista pública. El servidor rechaza a quien no
/// sea administrador (`/api/admin`).
class ClubVerificationsScreen extends StatefulWidget {
  /// Solo para tests; por defecto `GET /admin/clubs?status=`.
  final Future<Map<String, dynamic>> Function(String status)? load;

  /// Solo para tests; por defecto `PATCH /admin/clubs/:id/verification`.
  final Future<void> Function(String clubId, String status, String note)? review;

  const ClubVerificationsScreen({super.key, this.load, this.review});

  @override
  State<ClubVerificationsScreen> createState() => _ClubVerificationsScreenState();
}

class _ClubVerificationsScreenState extends State<ClubVerificationsScreen> {
  static const _tabs = {'pending': 'Pendientes', 'approved': 'Verificados', 'rejected': 'Rechazados'};
  final _key = GlobalKey<LoadBuilderState<List<Map<String, dynamic>>>>();
  String _status = 'pending';
  String? _busy;

  Future<List<Map<String, dynamic>>> _load() async {
    final load = widget.load ?? (s) => RunFeaturesApi.instance.get('/admin/clubs', {'status': s});
    final d = await load(_status);
    return [for (final c in (d['clubs'] as List? ?? const [])) Map<String, dynamic>.from(c as Map)];
  }

  Future<void> _review(Map<String, dynamic> club, String status) async {
    var note = '';
    if (status == 'rejected') {
      final reason = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Rechazar «${club['name']}»'),
          content: TextField(
            controller: reason,
            autofocus: true,
            maxLength: 280,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Motivo (lo verá el creador)'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Rechazar')),
          ],
        ),
      );
      if (ok != true) return;
      note = reason.text.trim();
      if (note.length < 3) {
        if (mounted) rfSnack(context, 'Escribe el motivo del rechazo');
        return;
      }
    }
    final id = club['id'].toString();
    setState(() => _busy = id);
    try {
      final review = widget.review ??
          (id, status, note) => RunFeaturesApi.instance.patch('/admin/clubs/$id/verification', {'status': status, 'note': note});
      await review(id, status, note);
      if (mounted) rfSnack(context, status == 'approved' ? 'Club verificado' : 'Verificación rechazada');
      await _key.currentState?.reload();
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _clubCard(Map<String, dynamic> c) {
    final v = Map<String, dynamic>.from(c['verification'] as Map? ?? const {});
    final owner = c['owner'] as Map?;
    final id = c['id'].toString();
    final busy = _busy == id;
    final contact = [
      if ((owner?['email'] ?? '').toString().isNotEmpty) owner!['email'].toString(),
      if ((owner?['phone'] ?? '').toString().isNotEmpty) '+51 ${owner!['phone']}',
    ].join(' · ');
    return RfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClubBadge(
                name: c['name'].toString(),
                color: AppTheme.accents[c['accent']] ?? AppTheme.brand,
                logoUrl: clubLogoUrl(id, (c['logoVersion'] as num?)?.toInt() ?? 0),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c['name'].toString(), style: AppTheme.titleMedium),
                    Text('${c['membersCount']} miembros · código ${c['code']} · creado ${fmtDay(c['createdAt'])}', style: AppTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          if ((c['description'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(c['description'].toString(), style: AppTheme.bodySmall),
          ],
          const SizedBox(height: 12),
          Text('CÓMO COMPROBARLO', style: AppTheme.labelLarge),
          const SizedBox(height: 4),
          SelectableText(v['evidence']?.toString() ?? '', style: AppTheme.bodyMedium),
          const SizedBox(height: 12),
          Text('LO PIDE', style: AppTheme.labelLarge),
          const SizedBox(height: 4),
          SelectableText(
            owner == null
                ? 'Cuenta eliminada'
                : '${owner['name']} (@${owner['username']}), cuenta desde ${fmtDay(owner['since'])}${contact.isEmpty ? '' : '\n$contact'}',
            style: AppTheme.bodyMedium,
          ),
          if ((v['note'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Motivo del rechazo: ${v['note']}', style: AppTheme.bodySmall.copyWith(color: AppTheme.error)),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (_status != 'approved')
                Expanded(
                  child: FilledButton(
                    onPressed: busy ? null : () => _review(c, 'approved'),
                    child: Text(busy ? '…' : 'Verificar'),
                  ),
                ),
              if (_status == 'pending') const SizedBox(width: 8),
              if (_status != 'rejected')
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : () => _review(c, 'rejected'),
                    child: Text(_status == 'approved' ? 'Retirar verificación' : 'Rechazar'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Verificar clubes')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                for (final e in _tabs.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: _status == e.key,
                      onSelected: (_) {
                        setState(() => _status = e.key);
                        _key.currentState?.reload();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: LoadBuilder<List<Map<String, dynamic>>>(
              key: _key,
              load: _load,
              builder: (context, clubs, reload) => clubs.isEmpty
                  ? Center(child: Text('Nada por aquí', style: AppTheme.bodyMedium))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                      children: [
                        for (final c in clubs) Padding(padding: const EdgeInsets.only(bottom: 12), child: _clubCard(c)),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
