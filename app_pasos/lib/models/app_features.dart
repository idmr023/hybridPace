import 'package:flutter/material.dart';

/// Un uso de la app que cada cuenta activa o desactiva (al crear la cuenta y
/// luego en Menú → Mi cuenta → Funciones de la app). Los minijuegos, la billetera y el
/// coach no están aquí: vienen siempre activos.
///
/// Mantener los ids sincronizados con `FEATURES` de `backend/utils/signup.js`.
class AppFeature {
  final String id;
  final String label;
  final String description;
  final IconData icon;
  const AppFeature(this.id, this.label, this.description, this.icon);

  static const run = 'run';
  static const trail = 'trail';
  static const ride = 'ride';
  static const swim = 'swim';
  static const gym = 'gym';
  static const steps = 'steps';
  static const nutrition = 'nutrition';
  static const body = 'body';

  /// Los que viven en la pestaña Deportes (mismos ids que su selector).
  static const sports = [run, trail, ride, swim];

  static const all = [
    AppFeature(run, 'Correr', 'Carreras en vivo, plan y récords', Icons.directions_run),
    AppFeature(trail, 'Trail', 'Montaña, desnivel y rutas .gpx', Icons.terrain),
    AppFeature(ride, 'Bici', 'Salidas en vivo y rodadas', Icons.directions_bike),
    AppFeature(swim, 'Nadar', 'Series, técnica y estilos', Icons.pool),
    AppFeature(gym, 'Entrenar en gimnasio', 'Rutinas, pesos y descansos', Icons.fitness_center),
    AppFeature(steps, 'Retos entre amigos', 'Amigos, pasos y retos con ellos', Icons.emoji_events_outlined),
    AppFeature(nutrition, 'Nutrición', 'Comidas, agua y plan de carrera', Icons.restaurant_outlined),
    AppFeature(body, 'Peso y medidas', 'Tendencia y objetivo de peso', Icons.monitor_weight_outlined),
  ];

  /// Deja solo ids válidos, en el orden de [all].
  static List<String> normalize(Iterable<String> ids) => [
        for (final f in all)
          if (ids.contains(f.id)) f.id,
      ];
}
