import 'dart:ui';

import '../models/climber_look.dart';

/// Colores de lo que se compra en la tienda de pasos para La Expedición: la ropa
/// viste al personaje y la estela pinta el camino que ya subiste. Ids de
/// `CATALOG` en backend/services/walletService.js.
class ShopColors {
  /// Color de una ropa (`skin_*`); la clásica es la del color elegido.
  static Color? outfit(String? id) => ClimberLook.outfits[id];

  /// Colores de una estela (`trail_*`), del comienzo al final.
  static List<Color>? trail(String? id) => _trails[id];

  static const _trails = <String, List<Color>>{
    'trail_chispas': [Color(0xFFFFD166), Color(0xFFFFF3B0)],
    'trail_fuego': [Color(0xFFFF6B35), Color(0xFFEF4444), Color(0xFFFACC15)],
    'trail_arcoiris': [Color(0xFFEF4444), Color(0xFFF59E0B), Color(0xFFFACC15), Color(0xFF10B981), Color(0xFF3B82F6), Color(0xFFA855F7)],
    'trail_cometa': [Color(0xFF22D3EE), Color(0xFF3B82F6), Color(0xFFE0F2FE)],
  };
}
