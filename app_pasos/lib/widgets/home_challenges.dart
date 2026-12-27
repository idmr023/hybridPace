import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../providers/challenge_provider.dart';
import '../screens/arena/arena_create_screen.dart';
import '../screens/arena/arena_detail_screen.dart';
import '../screens/arena/arena_screen.dart';
import '../screens/duels/duels_screen.dart';
import '../services/arena_api.dart';
import 'ui_kit.dart';

/// Retos en Inicio: los que tienes activos (de cualquier tipo: flexiones,
/// km, pasos…) y los que puedes empezar con un toque. Sustituye a la vieja
/// sección «Retos de pasos». Ver docs/FRIENDS.md.
class HomeChallenges extends StatefulWidget {
  final ArenaApi api;
  const HomeChallenges({super.key, this.api = const ArenaApi()});

  @override
  State<HomeChallenges> createState() => HomeChallengesState();
}

class HomeChallengesState extends State<HomeChallenges> {
  List<Map<String, dynamic>> _active = const [];
  List<Map<String, dynamic>> _invites = const [];
  List<Map<String, dynamic>> _types = const [];

  @override
  void initState() {
    super.initState();
    reload();
  }

  /// Vuelve a pedir los retos (al refrescar Inicio o al volver de uno).
  Future<void> reload() async {
    try {
      final r = await Future.wait([widget.api.list(), widget.api.types()]);
      if (!mounted) return;
      List<Map<String, dynamic>> maps(dynamic l) => ((l as List?) ?? const []).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      setState(() {
        _active = maps(r[0]['active']);
        _invites = maps(r[0]['invites']);
        _types = maps(r[1]['types']);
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
      for (final c in _active.take(4))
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(
          'Retos',
          trailing: TextButton.icon(
            onPressed: () => Navigator.pushNamed(context, '/challenge-join'),
            icon: const Icon(Icons.login, size: 18),
            label: const Text('Unirme'),
          ),
        ),
        // Duelos: la experiencia principal de Retos, a un toque.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: InkWell(
            key: const ValueKey('home-duels'),
            borderRadius: AppTheme.corners,
            onTap: () => _open(const DuelsScreen()),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: AppTheme.panel(borderColor: AppTheme.primary.withValues(alpha: 0.6)),
              child: Row(children: [
                Icon(Icons.sports_mma_outlined, color: AppTheme.primary, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Duelos', style: AppTheme.titleMedium.copyWith(color: AppTheme.white, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('Flexiones, sentadillas… contra alguien de tu liga. La cámara cuenta; ganas o pierdes puntos.',
                        style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
                  ]),
                ),
                const Icon(Icons.chevron_right, color: AppTheme.darkGrey),
              ]),
            ),
          ),
        ),
        if (rows.isNotEmpty) RowGroup(children: rows),
        if (_active.length > 4 || rows.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: () => _open(ArenaScreen(api: widget.api)), child: const Text('Ver todos y pruebas personales')),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Text(rows.isEmpty ? 'Elige un reto y reta a tus amigos' : 'Empieza otro', style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
        ),
        SizedBox(
          height: 92,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final t in _types)
                _TypeCard(
                  key: ValueKey('reto-${t['key']}'),
                  emoji: '${t['emoji'] ?? '🏆'}',
                  label: '${t['label']}',
                  onTap: () => _open(ArenaCreateScreen(api: widget.api, initialType: t['key'].toString())),
                ),
              _TypeCard(
                key: const ValueKey('reto-apuesta'),
                emoji: '🪙',
                label: 'Pasos con apuesta',
                onTap: () => Navigator.pushNamed(context, '/challenge-create'),
              ),
              _TypeCard(
                key: const ValueKey('reto-pruebas'),
                emoji: '🎯',
                label: 'Pruebas personales',
                onTap: () => _open(ArenaScreen(api: widget.api, initialTab: 1)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _TypeCard extends StatelessWidget {
  final String emoji;
  final String label;
  final VoidCallback onTap;
  const _TypeCard({super.key, required this.emoji, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: AppTheme.corners, side: const BorderSide(color: AppTheme.border)),
        child: InkWell(
          borderRadius: AppTheme.corners,
          onTap: onTap,
          child: SizedBox(
            width: 96,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(emoji, style: const TextStyle(fontSize: 24)),
                Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTheme.bodySmall.copyWith(color: AppTheme.white, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
