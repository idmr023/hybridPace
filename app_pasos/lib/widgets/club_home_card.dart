import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/user.dart';
import '../screens/run_features/clubs_screen.dart';
import '../screens/run_features/outings/club_outings_screen.dart';
import '../screens/run_features/rf_common.dart';
import '../services/club_directory.dart';
import '../services/run_features_api.dart';
import 'club_picker.dart';
import 'ui_kit.dart';

/// Inicio en «modo club»: el team de la cuenta, su meta del mes y la próxima
/// salida. Tocar abre el club.
class ClubHomeCard extends StatefulWidget {
  final UserClub club;

  /// Solo para tests; por defecto `GET /clubs/:id`.
  final Future<Map<String, dynamic>> Function(String id)? load;

  const ClubHomeCard({super.key, required this.club, this.load});

  @override
  State<ClubHomeCard> createState() => _ClubHomeCardState();
}

class _ClubHomeCardState extends State<ClubHomeCard> {
  late Future<Map<String, dynamic>> _data = _fetch();

  Future<Map<String, dynamic>> _fetch() => (widget.load ?? RunFeaturesApi.instance.club)(widget.club.id);

  @override
  void didUpdateWidget(ClubHomeCard old) {
    super.didUpdateWidget(old);
    if (old.club.id != widget.club.id) _data = _fetch();
  }

  /// Vuelve a pedir los datos (al deslizar para refrescar Inicio).
  void reload() => setState(() => _data = _fetch());

  Future<void> _open() async {
    await pushScreen(context, ClubDetailScreen(clubId: widget.club.id));
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) {
    final club = widget.club;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      decoration: AppTheme.accentPanel(),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClubBadge(name: club.name, color: AppTheme.primary, logoUrl: clubLogoUrl(club.id, club.logoVersion)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('TU TEAM', style: AppTheme.labelLarge),
                          Row(
                            children: [
                              Flexible(child: Text(club.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.titleLarge)),
                              if (club.verified) const VerifiedMark(size: 18),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: AppTheme.darkGrey),
                  ],
                ),
                FutureBuilder<Map<String, dynamic>>(
                  future: _data,
                  builder: (context, snap) {
                    final d = snap.data;
                    // Sin datos (cargando o sin red) queda solo la cabecera.
                    if (d == null) return const SizedBox.shrink();
                    final month = d['month'] as Map?;
                    final outings = (d['outings'] as List? ?? const []).cast<Map>();
                    final live = (d['live'] as List? ?? const []).length;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (month != null) ...[
                          const SizedBox(height: 14),
                          RfProgressBar(percent: (month['percent'] as num? ?? 0).toDouble(), color: AppTheme.primary),
                          const SizedBox(height: 4),
                          Text('Este mes: ${fmtKm(month['km'] as num?)} de ${month['goalKm']} km', style: AppTheme.bodySmall),
                        ],
                        if (live > 0) ...[
                          const SizedBox(height: 8),
                          Text(live == 1 ? '1 compañero corriendo en vivo' : '$live compañeros corriendo en vivo', style: AppTheme.bodySmall.copyWith(color: AppTheme.primary)),
                        ],
                        const SizedBox(height: 12),
                        Text('PRÓXIMA SALIDA', style: AppTheme.labelLarge),
                        if (outings.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('Sin salidas programadas', style: AppTheme.bodySmall.copyWith(color: AppTheme.grey)),
                          )
                        else
                          OutingTile(o: outings.first, onTap: _open),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
