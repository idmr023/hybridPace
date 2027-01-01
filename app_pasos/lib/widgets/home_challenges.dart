import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../providers/challenge_provider.dart';
import '../screens/arena/arena_detail_screen.dart';
import '../screens/arena/arena_screen.dart';
import '../services/arena_api.dart';
import 'ui_kit.dart';

/// Retos en Inicio: solo los que están en curso (de cualquier tipo: flexiones,
/// km, pasos…) y las invitaciones por responder; sin nada de eso, no ocupa
/// sitio. Empezar uno: Duelos y Retos (Inicio → Buscar). Ver docs/FRIENDS.md.
class HomeChallenges extends StatefulWidget {
  final ArenaApi api;
  const HomeChallenges({super.key, this.api = const ArenaApi()});

  @override
  State<HomeChallenges> createState() => HomeChallengesState();
}

class HomeChallengesState extends State<HomeChallenges> {
  List<Map<String, dynamic>> _active = const [];
  List<Map<String, dynamic>> _invites = const [];

  @override
  void initState() {
    super.initState();
    reload();
  }

  /// Vuelve a pedir los retos (al refrescar Inicio o al volver de uno).
  Future<void> reload() async {
    try {
      final r = await widget.api.list();
      if (!mounted) return;
      List<Map<String, dynamic>> maps(dynamic l) => ((l as List?) ?? const []).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      setState(() {
        _active = maps(r['active']);
        _invites = maps(r['invites']);
      });
    } catch (_) {
      // Sin conexión: la sección queda con lo último que cargó.
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) {
    final wagers = context.watch<ChallengeProvider?>()?.challenges ?? const [];
    final me = context.read<AuthProvider?>()?.user?.id;
    final rows = <Widget>[
      for (final inv in _invites)
        NavRow(
          icon: Icons.mail_outline,
          iconColor: AppTheme.secondary,
          title: '${inv['emoji'] ?? '🏆'} ${inv['title']}',
          subtitle: 'Te invitó ${(inv['from'] as Map?)?['displayName'] ?? 'un amigo'} · toca para responder',
          onTap: () => _open(ArenaScreen(api: widget.api)),
        ),
      for (final c in _active.take(3))
        NavRow(
          icon: Icons.emoji_events_outlined,
          iconColor: AppTheme.primary,
          title: '${c['emoji'] ?? '🏆'} ${c['title']}',
          subtitle: [
            if (c['myRank'] != null) 'Vas ${c['myRank']}.º de ${c['participants']}' else '${c['participants']} participantes',
            '${c['myTotal']} ${c['unit'] ?? ''}'.trim(),
          ].join(' · '),
          onTap: () => _open(ArenaDetailScreen(id: c['id'].toString(), api: widget.api)),
        ),
      for (final w in wagers)
        NavRow(
          icon: Icons.directions_walk,
          iconColor: AppTheme.primary,
          title: '👟 Pasos con apuesta · ${w.code}',
          subtitle: () {
            final other = w.creator?.id == me ? w.opponent : w.creator;
            return other == null ? 'Esperando rival' : 'vs ${other.displayName}';
          }(),
          onTap: () => Navigator.pushNamed(context, '/challenge-room', arguments: w.id),
        ),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 4, 0),
          child: Row(children: [
            Expanded(child: Semantics(header: true, child: Text('Tus retos', style: AppTheme.titleLarge))),
            TextButton(onPressed: () => _open(ArenaScreen(api: widget.api)), child: const Text('Ver todos')),
          ]),
        ),
        RowGroup(children: rows),
      ],
    );
  }
}
