import 'app_features.dart';
import 'climber_look.dart';

/// Club principal de la cuenta («modo club»): la app toma su color de acento
/// (clave de `AppTheme.accents`) y pone lo del club primero en Inicio.
class UserClub {
  final String id;
  final String name;
  final String accent;

  /// 0 = sin logo (ver `clubLogoUrl`).
  final int logoVersion;

  /// HybridPace comprobó que el club es de quien dice ser.
  final bool verified;
  const UserClub({required this.id, required this.name, this.accent = 'orange', this.logoVersion = 0, this.verified = false});

  static UserClub? fromJson(dynamic json) {
    if (json is! Map || json['id'] == null) return null;
    return UserClub(
      id: json['id'].toString(), name: (json['name'] ?? '').toString(), accent: (json['accent'] ?? 'orange').toString(),
      logoVersion: (json['logoVersion'] as num?)?.toInt() ?? 0,
      verified: json['verified'] == true,
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'accent': accent, 'logoVersion': logoVersion, 'verified': verified};
}

class User {
  final String id;
  final String username;
  final String displayName;
  final String role;

  /// 'athlete' | 'coach' (Sprint 10): por dónde entra. Ver docs/PUBLIC_WEB.md.
  final String accountType;
  final String avatar;

  /// Aspecto del avatar de La Expedición (caras y colores).
  final ClimberLook look;

  /// Tema de la app (clave de `AppPalette`, o «semana»); null = el clásico.
  final String? theme;
  final int xp;
  final int level;
  final String title;
  final double weight;
  final double height;
  final String goal;
  final bool hasStrava;
  final String email;

  /// Usos de la app activos en esta cuenta (ids de [AppFeature]). `null` =
  /// todos (cuentas anteriores a esta función).
  final List<String>? features;

  /// «¿Cómo corres?»: null = por mi cuenta; un club = modo club.
  final UserClub? club;

  User({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    this.accountType = 'athlete',
    required this.avatar,
    this.look = const ClimberLook(),
    this.theme,
    this.xp = 0,
    this.level = 0,
    this.title = '',
    this.weight = 0,
    this.height = 0,
    this.goal = 'general',
    this.hasStrava = false,
    this.email = '',
    this.features,
    this.club,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] ?? json['_id'] ?? '',
      username: json['username'] ?? '',
      displayName: json['displayName'] ?? json['username'] ?? '',
      role: json['role'] ?? 'user',
      accountType: json['accountType'] ?? 'athlete',
      avatar: json['avatar'] ?? 'runner',
      look: ClimberLook.fromJson(json['look']),
      theme: json['theme'] as String?,
      xp: json['xp'] ?? 0,
      level: json['level'] ?? 0,
      title: json['title'] ?? '',
      weight: (json['weight'] as num?)?.toDouble() ?? 0,
      height: (json['height'] as num?)?.toDouble() ?? 0,
      goal: json['goal'] ?? 'general',
      hasStrava: json['hasStrava'] ?? (json['strava'] != null && json['strava']['accessToken'] != null && json['strava']['accessToken'] != ''),
      email: json['email'] ?? '',
      features: json['features'] is List && (json['features'] as List).isNotEmpty
          ? AppFeature.normalize((json['features'] as List).whereType<String>())
          : null,
      club: UserClub.fromJson(json['club']),
    );
  }

  /// ¿Esta cuenta usa [feature] (id de [AppFeature])?
  bool uses(String feature) => features == null || features!.contains(feature);

  /// ¿Usa algún deporte de la pestaña Deportes?
  bool get usesSports => AppFeature.sports.any(uses);

  bool get isCoach => accountType == 'coach';

  /// Administrador de la plataforma (revisa verificaciones de clubes). El
  /// servidor lo comprueba en cada petición; aquí solo decide qué se muestra.
  bool get isAdmin => role == 'admin';

  /// Lo que se guarda en el almacenamiento seguro (sesión).
  Map<String, dynamic> toStorageJson() => {
        'id': id,
        'username': username,
        'displayName': displayName,
        'role': role,
        'accountType': accountType,
        'avatar': avatar,
        'look': look.toJson(),
        if (theme != null) 'theme': theme,
        'xp': xp,
        'level': level,
        'title': title,
        'weight': weight,
        'height': height,
        'goal': goal,
        'hasStrava': hasStrava,
        'email': email,
        if (features != null) 'features': features,
        if (club != null) 'club': club!.toJson(),
      };

  User copyWith({
    String? id,
    String? username,
    String? displayName,
    String? role,
    String? accountType,
    String? avatar,
    ClimberLook? look,
    String? theme,
    int? xp,
    int? level,
    String? title,
    double? weight,
    double? height,
    String? goal,
    bool? hasStrava,
    String? email,
    List<String>? features,
    UserClub? club,
  }) {
    return User(
      id: id ?? this.id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      role: role ?? this.role,
      accountType: accountType ?? this.accountType,
      avatar: avatar ?? this.avatar,
      look: look ?? this.look,
      theme: theme ?? this.theme,
      xp: xp ?? this.xp,
      level: level ?? this.level,
      title: title ?? this.title,
      weight: weight ?? this.weight,
      height: height ?? this.height,
      goal: goal ?? this.goal,
      hasStrava: hasStrava ?? this.hasStrava,
      email: email ?? this.email,
      features: features ?? this.features,
      club: club ?? this.club,
    );
  }
}
