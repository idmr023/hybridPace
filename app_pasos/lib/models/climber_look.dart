import 'package:flutter/material.dart';

/// Aspecto del avatar de La Expedición: índices de paletas. Se elige al crear la
/// cuenta y se cambia en Editar perfil. Mantener sincronizado con
/// `backend/utils/climberLook.js` (mismas claves y mismo tamaño de paleta).
class ClimberLook {
  final int skin;
  final int face;
  final int hair;
  final int hairColor;
  final int color;

  const ClimberLook({this.skin = 1, this.face = 0, this.hair = 1, this.hairColor = 0, this.color = 0});

  static const skins = <Color>[
    Color(0xFFF6D7BD),
    Color(0xFFE8B98F),
    Color(0xFFCF9468),
    Color(0xFFAD7247),
    Color(0xFF7F4F2E),
    Color(0xFF4F3120),
  ];

  static const hairColors = <Color>[
    Color(0xFF1B1B1D),
    Color(0xFF4A2E1C),
    Color(0xFF8A5A2B),
    Color(0xFFD9A441),
    Color(0xFFB5432E),
    Color(0xFFC9C9CE),
  ];

  /// Color de la ropa.
  static const colors = <Color>[
    Color(0xFFFF5A1F),
    Color(0xFF2F7DF6),
    Color(0xFF2FBF71),
    Color(0xFFE8B021),
    Color(0xFFB45CF0),
    Color(0xFFE5484D),
  ];

  static const faceCount = 5;
  static const hairCount = 6;

  static const faceNames = ['Tranquila', 'Sonriente', 'Decidida', 'Pícara', 'Concentrada'];
  static const hairNames = ['Sin pelo', 'Corto', 'Copete', 'Largo', 'Moño', 'Rizado'];

  Color get skinColor => skins[skin.clamp(0, skins.length - 1)];
  Color get hairTint => hairColors[hairColor.clamp(0, hairColors.length - 1)];
  Color get clothes => colors[color.clamp(0, colors.length - 1)];

  factory ClimberLook.fromJson(dynamic json) {
    if (json is! Map) return const ClimberLook();
    int pick(String key, int count, int fallback) {
      final v = json[key];
      return v is num && v >= 0 && v < count ? v.toInt() : fallback;
    }

    return ClimberLook(
      skin: pick('skin', skins.length, 1),
      face: pick('face', faceCount, 0),
      hair: pick('hair', hairCount, 1),
      hairColor: pick('hairColor', hairColors.length, 0),
      color: pick('color', colors.length, 0),
    );
  }

  Map<String, dynamic> toJson() => {'skin': skin, 'face': face, 'hair': hair, 'hairColor': hairColor, 'color': color};

  ClimberLook copyWith({int? skin, int? face, int? hair, int? hairColor, int? color}) => ClimberLook(
        skin: skin ?? this.skin,
        face: face ?? this.face,
        hair: hair ?? this.hair,
        hairColor: hairColor ?? this.hairColor,
        color: color ?? this.color,
      );

  @override
  bool operator ==(Object other) =>
      other is ClimberLook &&
      other.skin == skin &&
      other.face == face &&
      other.hair == hair &&
      other.hairColor == hairColor &&
      other.color == color;

  @override
  int get hashCode => Object.hash(skin, face, hair, hairColor, color);
}
