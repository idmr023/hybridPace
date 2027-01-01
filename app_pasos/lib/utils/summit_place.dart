import 'dart:ui';

/// Cómo son las montañas que se ven a lo lejos.
enum RidgeStyle { peaks, dunes, rounded, volcano, stripes }

/// El paisaje de cada montaña de La Expedición: el cielo, el suelo y lo que hay
/// alrededor tienen el color del lugar donde está (no el del tema de la app).
/// Claves de `MOUNTAINS` en `backend/utils/summit.js`; una montaña nueva sin
/// paisaje propio usa el de su tipo. Ver docs/EXPEDICION.md.
class SummitPlace {
  final String key;

  /// Cielo, del horizonte hacia arriba: cuanto más subes, más del último ves.
  final List<Color> sky;
  final Color farRidge, nearRidge;

  /// Nieve de las cumbres de atrás (null = sin nieve).
  final Color? snow;
  final Color ground;
  final Color cloud;
  final Color sun;
  final bool stars;
  final RidgeStyle ridge;

  /// Color de cada tramo de la montaña, para que se vea bien sobre este cielo.
  final Map<String, Color> zones;

  /// Plantas de la parte baja: árbol, cactus o ichu (pasto de altura).
  final String plant;
  final Color plantColor;

  const SummitPlace({
    required this.key,
    required this.sky,
    required this.farRidge,
    required this.nearRidge,
    this.snow,
    required this.ground,
    required this.cloud,
    required this.sun,
    this.stars = false,
    this.ridge = RidgeStyle.peaks,
    required this.zones,
    required this.plant,
    required this.plantColor,
  });

  Color zone(String kind) => zones[kind] ?? zones['base']!;

  /// Áncash: celeste de laguna glaciar y la Cordillera Blanca detrás.
  static const huascaran = SummitPlace(
    key: 'huascaran',
    sky: [Color(0xFFCDE8EC), Color(0xFF7FC0D6), Color(0xFF2F82AE)],
    farRidge: Color(0xFF9DC3D6),
    nearRidge: Color(0xFF5E93AE),
    snow: Color(0xFFF7FCFF),
    ground: Color(0xFF7C9152),
    cloud: Color(0xFFF3FAFC),
    sun: Color(0xFFFFE6A3),
    zones: {
      'base': Color(0xFF6F8A4A),
      'frio': Color(0xFF7F8C99),
      'nieve': Color(0xFFEAF3F8),
      'pared': Color(0xFF6B7683),
      'calor': Color(0xFFB48A55),
      'lluvia': Color(0xFF4E8068),
    },
    plant: 'ichu',
    plantColor: Color(0xFFC9B45A),
  );

  /// Nazca: arena y cielo de atardecer en el desierto.
  static const nazca = SummitPlace(
    key: 'cerro_blanco',
    sky: [Color(0xFFFBE2B0), Color(0xFFF3B36B), Color(0xFFDD7F3F)],
    farRidge: Color(0xFFE2AC63),
    nearRidge: Color(0xFFC98B45),
    ground: Color(0xFFDDAF6B),
    cloud: Color(0xFFFDEFD0),
    sun: Color(0xFFFFF3C4),
    ridge: RidgeStyle.dunes,
    zones: {
      'base': Color(0xFFD9A55B),
      'calor': Color(0xFFE8BE7C),
      'frio': Color(0xFFC79A6B),
      'nieve': Color(0xFFF7E9CC),
      'pared': Color(0xFFB9783C),
      'lluvia': Color(0xFFA98B5A),
    },
    plant: 'cactus',
    plantColor: Color(0xFF5E7D3E),
  );

  /// Arequipa: cielo rosado de la tarde, piedra volcánica y sillar.
  static const arequipa = SummitPlace(
    key: 'misti',
    sky: [Color(0xFFFAD3BC), Color(0xFFE58C7C), Color(0xFF9E4458)],
    farRidge: Color(0xFFC07B7C),
    nearRidge: Color(0xFF8A4B58),
    snow: Color(0xFFFBE9E2),
    ground: Color(0xFFD8C3AE),
    cloud: Color(0xFFFCE4D8),
    sun: Color(0xFFFFD08A),
    ridge: RidgeStyle.volcano,
    zones: {
      'base': Color(0xFF9A7B62),
      'calor': Color(0xFFB98058),
      'frio': Color(0xFF7D6A70),
      'nieve': Color(0xFFF3EAE8),
      'pared': Color(0xFF5E4249),
      'lluvia': Color(0xFF6F7B66),
    },
    plant: 'ichu',
    plantColor: Color(0xFFD9B65C),
  );

  /// Machu Picchu: verde de ceja de selva, con neblina.
  static const machuPicchu = SummitPlace(
    key: 'machu_picchu',
    sky: [Color(0xFFE6EFD3), Color(0xFF9CCDB0), Color(0xFF4C9784)],
    farRidge: Color(0xFF7FB292),
    nearRidge: Color(0xFF3F7F5D),
    ground: Color(0xFF34693F),
    cloud: Color(0xFFF4F8EA),
    sun: Color(0xFFFFF0B5),
    ridge: RidgeStyle.rounded,
    zones: {
      'base': Color(0xFF5C8F45),
      'lluvia': Color(0xFF2F7A57),
      'pared': Color(0xFF7D8479),
      'calor': Color(0xFFA08A4E),
      'frio': Color(0xFF6E8A86),
      'nieve': Color(0xFFE6EFEA),
    },
    plant: 'tree',
    plantColor: Color(0xFF1F6A3C),
  );

  /// Cusco, a 5.000 m: lila de altura y laderas con franjas de colores.
  static const vinicunca = SummitPlace(
    key: 'vinicunca',
    sky: [Color(0xFFF7DDE0), Color(0xFFC79CCB), Color(0xFF7457A3)],
    farRidge: Color(0xFFB27FA8),
    nearRidge: Color(0xFFA85468),
    snow: Color(0xFFFBF1F8),
    ground: Color(0xFFB98E4E),
    cloud: Color(0xFFFBEBF0),
    sun: Color(0xFFFFE3A1),
    ridge: RidgeStyle.stripes,
    zones: {
      'base': Color(0xFFB4803E),
      'calor': Color(0xFFD2A04A),
      'frio': Color(0xFFB4475B),
      'nieve': Color(0xFFF1E6EC),
      'pared': Color(0xFF4E9A86),
      'lluvia': Color(0xFF7B8A55),
    },
    plant: 'ichu',
    plantColor: Color(0xFFD8B04C),
  );

  /// El Alpamayo de noche, con luna y estrellas.
  static const alpamayo = SummitPlace(
    key: 'alpamayo',
    sky: [Color(0xFF4C6DB4), Color(0xFF27407F), Color(0xFF111F48)],
    farRidge: Color(0xFF5876B8),
    nearRidge: Color(0xFF34508F),
    snow: Color(0xFFD5E1FA),
    ground: Color(0xFF2C4474),
    cloud: Color(0xFF7F99D0),
    sun: Color(0xFFF6F1DA),
    stars: true,
    zones: {
      'base': Color(0xFF4E6A8C),
      'frio': Color(0xFF7088B4),
      'nieve': Color(0xFFDCE7FB),
      'pared': Color(0xFF8AA0CC),
      'calor': Color(0xFF8A7E7A),
      'lluvia': Color(0xFF43708A),
    },
    plant: 'ichu',
    plantColor: Color(0xFF8C9A6E),
  );

  static const all = [huascaran, nazca, arequipa, machuPicchu, vinicunca, alpamayo];

  static SummitPlace of(String key, String kind) =>
      all.where((p) => p.key == key).firstOrNull ??
      switch (kind) {
        'duna' => nazca,
        'volcan' => arequipa,
        'selva' => machuPicchu,
        'puna' => vinicunca,
        _ => huascaran,
      };
}
