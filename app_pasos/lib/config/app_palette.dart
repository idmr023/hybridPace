import 'package:flutter/material.dart';

/// Colores de un tema completo de la app. Los usa [AppTheme]; las pantallas
/// siguen pidiendo `AppTheme.surface`, `AppTheme.primary`… y cambian solas.
///
/// Salvo el clásico, cada tema es una montaña de La Expedición. Contraste mínimo
/// comprobado en `test/app_palette_test.dart`: 4,5:1 en todo el texto.
class AppPalette {
  /// Clave que se guarda en la cuenta (`User.theme`). Mismas claves que
  /// `APP_THEMES` de `backend/utils/appTheme.js` (mantener sincronizadas).
  final String key;
  final String name;
  final String description;
  final Brightness brightness;

  final Color background, surface, surfaceAlt, border, borderStrong;

  /// Acento: lo interactivo. Se lee con blanco encima y sobre el fondo.
  final Color primary;

  /// Segundo tono del acento.
  final Color secondary;

  /// Acento sobre el color del texto (avisos flotantes, que van invertidos).
  final Color primaryInverse;

  /// Con significado: bien, aviso o logro, error.
  final Color good, gold, error;

  /// Texto principal, secundario y de ayuda.
  final Color text, textSoft, textFaint;

  /// Paisaje de la cabecera de Inicio, de lejos a cerca (vacío = sin paisaje).
  final List<Color> scene;

  const AppPalette({
    required this.key,
    required this.name,
    required this.description,
    this.brightness = Brightness.dark,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.borderStrong,
    required this.primary,
    required this.secondary,
    required this.primaryInverse,
    required this.good,
    required this.gold,
    required this.error,
    required this.text,
    required this.textSoft,
    required this.textFaint,
    this.scene = const [],
  });

  bool get isLight => brightness == Brightness.light;

  /// «Cambia solo»: el tema de la montaña de la semana.
  static const weekly = 'semana';

  static const classic = AppPalette(
    key: 'clasico',
    name: 'HybridPace',
    description: 'El de siempre: negro y naranja',
    background: Color(0xFF0B0B0C),
    surface: Color(0xFF141415),
    surfaceAlt: Color(0xFF1C1C1E),
    border: Color(0xFF2A2A2D),
    borderStrong: Color(0xFF3A3A3E),
    primary: Color(0xFFFF5A1F),
    secondary: Color(0xFFFF8A4C),
    primaryInverse: Color(0xFFB83A08),
    good: Color(0xFF2FBF71),
    gold: Color(0xFFE8B021),
    error: Color(0xFFEF5A60),
    text: Color(0xFFF2F2F2),
    textSoft: Color(0xFFA9A9AE),
    textFaint: Color(0xFF8A8A90),
  );

  static const nevado = AppPalette(
    key: 'nevado',
    name: 'Nevado',
    description: 'Claro, como la nieve del Huascarán',
    brightness: Brightness.light,
    background: Color(0xFFF3F7FB),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFE6EEF6),
    border: Color(0xFFD3DEE9),
    borderStrong: Color(0xFFA9B9C9),
    primary: Color(0xFF1767AE),
    secondary: Color(0xFF0B6B8A),
    primaryInverse: Color(0xFF8CC4F5),
    good: Color(0xFF14703F),
    gold: Color(0xFF835600),
    error: Color(0xFFBE2430),
    text: Color(0xFF10202F),
    textSoft: Color(0xFF43566A),
    textFaint: Color(0xFF586B7E),
    scene: [Color(0xFFFFD98A), Color(0xFFD5E3F0), Color(0xFFB4CCE2), Color(0xFF7FA6C9), Color(0xFFFFFFFF)],
  );

  static const desierto = AppPalette(
    key: 'desierto',
    name: 'Desierto',
    description: 'Claro y cálido, como la Gran Duna de Nazca',
    brightness: Brightness.light,
    background: Color(0xFFFBF3E4),
    surface: Color(0xFFFFFBF2),
    surfaceAlt: Color(0xFFF2E4C9),
    border: Color(0xFFE6D5B4),
    borderStrong: Color(0xFFC9B388),
    primary: Color(0xFFB2450F),
    secondary: Color(0xFF8A5200),
    primaryInverse: Color(0xFFFFB07A),
    good: Color(0xFF3B6626),
    gold: Color(0xFF815300),
    error: Color(0xFFB3261E),
    text: Color(0xFF33220E),
    textSoft: Color(0xFF634E33),
    textFaint: Color(0xFF72593A),
    scene: [Color(0xFFF08A3C), Color(0xFFF3DDB2), Color(0xFFE9C687), Color(0xFFD9A55B), Color(0xFFFFF0CF)],
  );

  static const volcan = AppPalette(
    key: 'volcan',
    name: 'Volcán',
    description: 'Oscuro y rojo brasa, como el Misti',
    background: Color(0xFF130A09),
    surface: Color(0xFF1E1210),
    surfaceAlt: Color(0xFF291916),
    border: Color(0xFF3B2521),
    borderStrong: Color(0xFF5A3A34),
    primary: Color(0xFFF0442D),
    secondary: Color(0xFFFF9466),
    primaryInverse: Color(0xFFB32712),
    good: Color(0xFF45C07A),
    gold: Color(0xFFF0B429),
    error: Color(0xFFFF7A86),
    text: Color(0xFFF8EEEB),
    textSoft: Color(0xFFC4ADA7),
    textFaint: Color(0xFFA68C85),
    scene: [Color(0xFF5C1E15), Color(0xFF2C1613), Color(0xFF421D17), Color(0xFF5E271D), Color(0xFFF0442D)],
  );

  static const selva = AppPalette(
    key: 'selva',
    name: 'Selva',
    description: 'Verde profundo, como Machu Picchu',
    background: Color(0xFF07130D),
    surface: Color(0xFF0E1F16),
    surfaceAlt: Color(0xFF152B1F),
    border: Color(0xFF213C2D),
    borderStrong: Color(0xFF345845),
    primary: Color(0xFF1E9E58),
    secondary: Color(0xFF6FD08F),
    primaryInverse: Color(0xFF0B6B37),
    good: Color(0xFFA5D65A),
    gold: Color(0xFFE9BE3D),
    error: Color(0xFFF2686C),
    text: Color(0xFFEEF7F0),
    textSoft: Color(0xFFABC2B3),
    textFaint: Color(0xFF86A091),
    scene: [Color(0xFFE9D9A0), Color(0xFF10291C), Color(0xFF174029), Color(0xFF1F5A38), Color(0xFF6E8F7C)],
  );

  static const arcoiris = AppPalette(
    key: 'arcoiris',
    name: 'Arcoíris',
    description: 'Ciruela y franjas de color, como Vinicunca',
    background: Color(0xFF150D17),
    surface: Color(0xFF201524),
    surfaceAlt: Color(0xFF2C1D32),
    border: Color(0xFF3E2B45),
    borderStrong: Color(0xFF5C4264),
    primary: Color(0xFFE64C86),
    secondary: Color(0xFFF4A259),
    primaryInverse: Color(0xFFB0205A),
    good: Color(0xFF4FC3A1),
    gold: Color(0xFFF2C14E),
    error: Color(0xFFFF7A6B),
    text: Color(0xFFF9F0F8),
    textSoft: Color(0xFFC8B2CA),
    textFaint: Color(0xFFA68DA8),
    scene: [Color(0xFFF2C14E), Color(0xFF2A1A30), Color(0xFFB4475B), Color(0xFFE0A24C), Color(0xFF4E9A86), Color(0xFF7B4A8C)],
  );

  static const noche = AppPalette(
    key: 'noche',
    name: 'Noche',
    description: 'Azul de luna, como el Alpamayo',
    background: Color(0xFF090F1E),
    surface: Color(0xFF101930),
    surfaceAlt: Color(0xFF182340),
    border: Color(0xFF24325A),
    borderStrong: Color(0xFF3C4D7E),
    primary: Color(0xFF5B7CF8),
    secondary: Color(0xFF8FB3FF),
    primaryInverse: Color(0xFF2A48C0),
    good: Color(0xFF3CC48A),
    gold: Color(0xFFF0C04A),
    error: Color(0xFFF2686C),
    text: Color(0xFFEEF2FB),
    textSoft: Color(0xFFAEBAD6),
    textFaint: Color(0xFF8896B7),
    scene: [Color(0xFFF3EFD8), Color(0xFF131F3D), Color(0xFF1C2C56), Color(0xFF2A4079), Color(0xFFBFD0F5)],
  );

  /// Todos, en el orden en que se ofrecen.
  static const all = [classic, nevado, desierto, volcan, selva, arcoiris, noche];

  static AppPalette byKey(String? key) => all.where((p) => p.key == key).firstOrNull ?? classic;

  /// Tema de cada montaña, en el mismo orden en que rotan en el servidor
  /// (`MOUNTAINS` de `backend/utils/summit.js`; lo comprueba
  /// `backend/tests/appTheme.test.js`).
  static const _byMountain = [nevado, desierto, volcan, selva, arcoiris, noche];

  /// Nombre de las montañas, en el mismo orden.
  static const mountainNames = ['Huascarán', 'Gran Duna', 'Misti', 'Montaña Machu Picchu', 'Vinicunca', 'Alpamayo'];

  /// Qué montaña toca la semana de [now] (de lunes a lunes, hora de Lima).
  static int mountainIndex(DateTime now) {
    const day = Duration.millisecondsPerDay;
    const lima = 5 * Duration.millisecondsPerHour;
    final days = (now.toUtc().millisecondsSinceEpoch - lima) ~/ day;
    final monday = days - (days + 3) % 7; // el 1 de enero de 1970 fue jueves
    return ((monday * day + lima) ~/ (7 * day)) % _byMountain.length;
  }

  static AppPalette ofWeek(DateTime now) => _byMountain[mountainIndex(now)];
}
