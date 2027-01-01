import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/theme.dart';
import '../models/app_features.dart';
import '../providers/auth_provider.dart';
import '../widgets/feature_tile.dart';
import '../widgets/neon_button.dart';

/// Menú → Mi cuenta → Funciones de la app: para qué usa la app esta cuenta. Lo que se
/// apaga deja de verse (pestañas, deportes y accesos); no se borra ningún dato.
class FeaturesScreen extends StatefulWidget {
  const FeaturesScreen({super.key});

  @override
  State<FeaturesScreen> createState() => _FeaturesScreenState();
}

class _FeaturesScreenState extends State<FeaturesScreen> {
  // Sin usos guardados (cuenta anterior a esta función) = todos activos.
  late final Set<String> _features = {
    ...context.read<AuthProvider>().user?.features ?? AppFeature.all.map((f) => f.id),
  };
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    final auth = context.read<AuthProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final ok = await auth.updateProfile(features: AppFeature.normalize(_features));
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) {
      messenger.showSnackBar(SnackBar(content: Text(auth.error ?? 'No se pudo guardar')));
      return;
    }
    messenger.showSnackBar(const SnackBar(content: Text('Funciones actualizadas')));
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Funciones de la app')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  Text('¿Para qué usas la app?', style: AppTheme.headlineLarge),
                  const SizedBox(height: 6),
                  Text(
                    'Lo que apagues deja de verse en la app. Tus datos no se borran: vuelven al activarlo.',
                    style: AppTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                  for (final f in AppFeature.all)
                    FeatureTile(
                      feature: f,
                      selected: _features.contains(f.id),
                      onChanged: _saving ? null : (on) => setState(() => on ? _features.add(f.id) : _features.remove(f.id)),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    'Los minijuegos, la billetera y el coach vienen siempre activos.',
                    style: AppTheme.bodySmall.copyWith(color: AppTheme.grey),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: NeonButton(
                label: _features.isEmpty ? 'Elige al menos una' : 'Guardar',
                icon: Icons.check,
                onPressed: _features.isEmpty ? null : _save,
                isLoading: _saving,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
