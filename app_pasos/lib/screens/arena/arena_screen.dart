import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../services/arena_api.dart';
import '../run_features/rf_common.dart';
import '../../widgets/steps_challenge_tab.dart';
import '../social/friends_screen.dart';
import '../duels/duels_screen.dart';
import 'arena_create_screen.dart';
import 'arena_detail_screen.dart';
import 'skill_test_screen.dart';

/// Retos: con amigos (10 tipos, 1 vs 1 o en grupo, por código o invitación),
/// personales (pruebas con nivel Bronce → Leyenda) y pasos (pasos de hoy,
/// contador automático y duelos con apuesta). Ver docs/FRIENDS.md.
class ArenaScreen extends StatefulWidget {
  final ArenaApi api;
  final int initialTab;
  const ArenaScreen({super.key, this.api = const ArenaApi(), this.initialTab = 0});

  @override
  State<ArenaScreen> createState() => _ArenaScreenState();
}

class _ArenaScreenState extends State<ArenaScreen> {
  Map<String, dynamic>? _data;
  Map<String, dynamic>? _skills;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([widget.api.list(), widget.api.skills()]);
      if (mounted) {
        setState(() {
          _data = r[0];
          _skills = r[1];
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = rfError(e));
    }
  }

  List<Map<String, dynamic>> _list(Map<String, dynamic>? d, String key) =>
      ((d?[key] as List?) ?? const []).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  Future<void> _joinByCode() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Unirme con código'),
        content: TextField(
          key: const ValueKey('arenaCode'),
          controller: ctrl,
          autofocus: true,
          maxLength: 7,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'Código de 7 letras'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim().toUpperCase()), child: const Text('Unirme')),
        ],
      ),
    );
    if (code == null || code.isEmpty || !mounted) return;
    try {
      final d = await widget.api.join(code);
      if (mounted) _open(ArenaDetailScreen(id: d['id'].toString(), api: widget.api));
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    }
  }

  Future<void> _answer(Map<String, dynamic> inv, bool accept) async {
    try {
      await widget.api.answerInvite(inv['id'].toString(), accept: accept);
      if (accept && mounted) {
        _open(ArenaDetailScreen(id: inv['id'].toString(), api: widget.api));
      } else {
        _load();
      }
    } catch (e) {
      if (mounted) rfSnack(context, rfError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Retos'),
          actions: [
            IconButton(
              key: const ValueKey('arenaDuels'),
              tooltip: 'Duelos',
              icon: const Icon(Icons.sports_mma_outlined),
              onPressed: () => _open(const DuelsScreen()),
            ),
            IconButton(
              tooltip: 'Mis amigos',
              icon: const Icon(Icons.person_add_alt_1),
              onPressed: () => _open(const FriendsScreen()),
            ),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'Con amigos'), Tab(text: 'Personales'), Tab(text: 'Pasos')]),
        ),
        floatingActionButton: Builder(
          builder: (ctx) => FloatingActionButton.extended(
            key: const ValueKey('arenaNew'),
            onPressed: () => _open(ArenaCreateScreen(api: widget.api)),
            icon: const Icon(Icons.add),
            label: const Text('Nuevo reto'),
          ),
        ),
        body: _data == null
            ? (_error == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(children: [RfEmpty(icon: Icons.cloud_off, title: 'No se pudo cargar', subtitle: _error)]))
            : TabBarView(children: [_friendsTab(), _personalTab(), const StepsChallengeTab()]),
      ),
    );
  }

  Widget _friendsTab() {
    final invites = _list(_data, 'invites');
    final active = _list(_data, 'active');
    final finished = _list(_data, 'finished');
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (_data!['enabled'] == false)
            Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Activa «Retos entre amigos» en Menú → Mi cuenta → Funciones de la app para crear o unirte a retos.',
                  style: TextStyle(color: AppTheme.grey)),
            ),
          OutlinedButton.icon(
            key: const ValueKey('arenaJoinCode'),
            onPressed: _joinByCode,
            icon: const Icon(Icons.login),
            label: const Text('Unirme con código'),
          ),
          if (invites.isNotEmpty) ...[
            RfSectionTitle('Invitaciones (${invites.length})'),
            for (final i in invites) _inviteCard(i),
          ],
          RfSectionTitle('En curso (${active.length})'),
          if (active.isEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Crea un reto de flexiones, sentadillas, km o pasos e invita a tus amigos, o pásales el código.',
                  style: TextStyle(color: AppTheme.grey)),
            ),
          for (final c in active) _challengeCard(c),
          if (finished.isNotEmpty) ...[
            const RfSectionTitle('Terminados'),
            for (final c in finished) _challengeCard(c),
          ],
        ],
      ),
    );
  }

  Widget _inviteCard(Map<String, dynamic> i) {
    final from = (i['from'] as Map?)?['name'] ?? 'Un amigo';
    return Card(
      child: ListTile(
        leading: Text('${i['emoji'] ?? '🏆'}', style: const TextStyle(fontSize: 28)),
        title: Text(i['title'].toString()),
        subtitle: Text('$from te invitó · ${i['mode'] == 'group' ? 'grupo' : '1 vs 1'}'),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'Rechazar', onPressed: () => _answer(i, false), icon: const Icon(Icons.close)),
          FilledButton(key: ValueKey('arenaAccept_${i['id']}'), onPressed: () => _answer(i, true), child: const Text('Entrar')),
        ]),
      ),
    );
  }

  Widget _challengeCard(Map<String, dynamic> c) {
    final finished = c['status'] == 'finished';
    final leader = c['leader'] as Map?;
    final rank = c['myRank'];
    final end = DateTime.tryParse(c['endDate'].toString())?.toLocal();
    final left = end?.difference(DateTime.now());
    final when = finished
        ? (c['won'] == true ? '🏆 Ganaste' : 'Terminó')
        : left == null
            ? ''
            : left.inHours < 24
                ? 'Quedan ${left.inHours < 1 ? 'minutos' : '${left.inHours} h'}'
                : 'Quedan ${left.inDays} días';
    return Card(
      child: ListTile(
        key: ValueKey('arenaCard_${c['id']}'),
        onTap: () => _open(ArenaDetailScreen(id: c['id'].toString(), api: widget.api)),
        leading: Text('${c['emoji'] ?? '🏆'}', style: const TextStyle(fontSize: 28)),
        title: Text(c['title'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text([
          c['mode'] == 'group' ? 'Grupo · ${c['participants']} personas' : (c['participants'] == 2 ? '1 vs 1' : '1 vs 1 · esperando rival'),
          if (rank != null) 'vas $rankº con ${_fmt(c['myTotal'])} ${c['unit']}',
          if (leader != null && rank != 1) 'lidera ${leader['name']}',
        ].join(' · ')),
        trailing: Text(when, style: AppTheme.bodySmall.copyWith(color: finished ? AppTheme.gold : AppTheme.grey)),
      ),
    );
  }

  Widget _personalTab() {
    final tests = _list(_skills, 'tests');
    final overall = _skills?['overall'] as Map?;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Icon(Icons.military_tech, size: 40, color: Color(tierColorValue(overall?['color']))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(overall == null ? 'Sin nivel aún' : 'Nivel general: ${overall['name']}', style: AppTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text('Supera tu marca en cada prueba para subir de Bronce a Leyenda. Cada prueba también te sube en La Expedición (máx. 3 al día).',
                        style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
                  ]),
                ),
              ]),
            ),
          ),
          for (final t in tests) _testCard(t),
        ],
      ),
    );
  }

  Widget _testCard(Map<String, dynamic> t) {
    final tier = t['tier'] as Map?;
    final next = t['next'] as Map?;
    final done = t['done'] == true;
    final color = Color(tierColorValue(tier?['color']));
    return Card(
      child: InkWell(
        key: ValueKey('skill_${t['key']}'),
        onTap: () => _open(SkillTestScreen(test: t, api: widget.api)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('${t['emoji']}', style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 10),
              Expanded(child: Text(t['label'].toString(), style: AppTheme.titleMedium)),
              if (done)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
                  child: Text(tier?['name']?.toString() ?? '', style: TextStyle(color: color, fontWeight: FontWeight.w700)),
                ),
            ]),
            const SizedBox(height: 8),
            Text(
              done
                  ? 'Tu mejor marca: ${skillValueText(t, t['best'])}${next == null ? ' · ¡nivel máximo!' : ' · te faltan ${skillValueText(t, t['toNext'])} para ${next['name']}'}'
                  : 'Aún no la haces. Toca para empezar.',
              style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
            ),
            if (done) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: ((t['pct'] as num?) ?? 0) / 100, minHeight: 6, color: color, backgroundColor: AppTheme.border),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

String _fmt(Object? v) {
  final n = (v as num?) ?? 0;
  return n == n.roundToDouble() ? n.round().toString() : n.toStringAsFixed(n < 10 ? 2 : 1).replaceAll('.', ',');
}

/// "45 flexiones" o, en pruebas por tiempo, "1:30".
String skillValueText(Map<String, dynamic> t, Object? v) {
  final n = ((v as num?) ?? 0).round();
  if (t['kind'] == 'hold') return n >= 60 ? '${n ~/ 60}:${(n % 60).toString().padLeft(2, '0')} min' : '$n s';
  return '$n ${t['unit']}';
}

/// Cantidad de un reto con su unidad ("20 flexiones", "5,25 km").
String arenaAmount(Object? v, Object? unit) => '${_fmt(v)} ${unit ?? ''}'.trim();
