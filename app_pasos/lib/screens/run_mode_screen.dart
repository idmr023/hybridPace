import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../services/club_directory.dart';
import '../services/run_features_api.dart';
import '../widgets/club_picker.dart';
import 'main_shell.dart';
import 'run_features/clubs_screen.dart';
import 'run_features/rf_common.dart';

/// Menú → Mi cuenta → ¿Cómo corres?: por mi cuenta (la app con el color de
/// HybridPace) o con uno de mis clubes como principal («modo club»: la app
/// toma su color, si usa el tema de serie, y pone lo del club primero en Inicio).
class RunModeScreen extends StatefulWidget {
  const RunModeScreen({super.key});

  @override
  State<RunModeScreen> createState() => _RunModeScreenState();
}

class _RunModeScreenState extends State<RunModeScreen> {
  final _key = GlobalKey<LoadBuilderState<List<Map<String, dynamic>>>>();
  bool _saving = false;

  Future<List<Map<String, dynamic>>> _load() async {
    final d = await RunFeaturesApi.instance.clubs();
    return [for (final c in (d['clubs'] as List? ?? const [])) Map<String, dynamic>.from(c as Map)];
  }

  /// Cambia el club principal y reabre la app: las pantallas ya abiertas no
  /// se repintan con el color nuevo.
  Future<void> _choose(String? clubId) async {
    final auth = context.read<AuthProvider>();
    if (_saving || auth.user?.club?.id == clubId) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final error = await auth.setPrimaryClub(clubId);
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    final club = auth.user?.club;
    AppTheme.apply(theme: auth.user?.theme, clubAccent: club?.accent);
    // Un tema elegido a propósito no se pierde por cambiar de club.
    final ownTheme = club != null && (auth.user?.theme ?? AppPalette.classic.key) != AppPalette.classic.key;
    messenger.showSnackBar(SnackBar(
      content: Text(club == null
          ? 'Ahora corres por tu cuenta'
          : 'Modo club: ${club.name}${ownTheme ? '. Sigues con tu tema; para ver el color del club elige «HybridPace» en Temas' : ''}'),
    ));
    navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const MainShell()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final current = context.watch<AuthProvider>().user?.club?.id;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('¿Cómo corres?')),
      body: LoadBuilder<List<Map<String, dynamic>>>(
        key: _key,
        load: _load,
        builder: (context, clubs, reload) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Text(
              'Con un team como club principal, la app toma su color y pone primero sus salidas y su meta del mes.',
              style: AppTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            ClubChoiceTile(
              key: const ValueKey('mode-solo'),
              club: const ClubChoice(id: '', name: 'Por mi cuenta'),
              subtitle: 'Con el color de HybridPace',
              selected: current == null,
              onTap: _saving ? null : () => _choose(null),
            ),
            if (clubs.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Con mi team', style: AppTheme.labelLarge),
              const SizedBox(height: 10),
            ],
            for (final c in clubs)
              ClubChoiceTile(
                club: ClubChoice(
                  id: c['_id'].toString(),
                  name: c['name'].toString(),
                  accent: (c['accent'] ?? 'orange').toString(),
                  membersCount: (c['membersCount'] as num?)?.toInt() ?? 0,
                  logoVersion: (c['logoVersion'] as num?)?.toInt() ?? 0,
                  verified: c['verified'] == true,
                ),
                selected: current == c['_id'].toString(),
                onTap: _saving ? null : () => _choose(c['_id'].toString()),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ClubsScreen()));
                await reload();
              },
              icon: const Icon(Icons.group_add_outlined),
              label: Text(clubs.isEmpty ? 'Unirme a un club o crear uno' : 'Unirme a otro club'),
            ),
          ],
        ),
      ),
    );
  }
}
