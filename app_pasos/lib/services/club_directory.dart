import 'dart:convert';

import '../config/api.dart';
import '../config/http_client.dart';

/// Dirección pública del logo de un club, o null si no tiene ([version] 0).
/// La versión va en la URL: un logo nuevo no choca con la caché del anterior.
String? clubLogoUrl(String clubId, int version) =>
    version > 0 && clubId.isNotEmpty ? '${ApiConfig.baseUrl}/public/clubs/$clubId/logo?v=$version' : null;

/// Un club que se puede elegir al crear la cuenta («Con un team running»).
class ClubChoice {
  final String id;
  final String name;

  /// Clave de `AppTheme.accents`.
  final String accent;
  final String description;
  final int membersCount;

  /// 0 = sin logo.
  final int logoVersion;

  /// HybridPace comprobó que el club es de quien dice ser.
  final bool verified;

  /// Código de invitación con que se encontró (null = salió de la lista pública).
  final String? code;

  const ClubChoice({
    required this.id,
    required this.name,
    this.accent = 'orange',
    this.description = '',
    this.membersCount = 0,
    this.logoVersion = 0,
    this.verified = false,
    this.code,
  });

  factory ClubChoice.fromJson(Map json, {String? code}) => ClubChoice(
        id: json['id'].toString(),
        name: (json['name'] ?? '').toString(),
        accent: (json['accent'] ?? 'orange').toString(),
        description: (json['description'] ?? '').toString(),
        membersCount: (json['membersCount'] as num?)?.toInt() ?? 0,
        logoVersion: (json['logoVersion'] as num?)?.toInt() ?? 0,
        verified: json['verified'] == true,
        code: code,
      );

  /// Cuerpo de `POST /clubs/join` para entrar y dejarlo como club principal.
  Map<String, dynamic> joinBody() => {if (code != null) 'code': code else 'clubId': id, 'primary': true};
}

/// Clubes visibles sin cuenta (`/api/public/clubs`): la lista pública (clubes
/// verificados que eligieron aparecer) y la búsqueda por código de invitación.
class ClubDirectory {
  const ClubDirectory();

  Future<Map<String, dynamic>> _get(String path, [Map<String, String>? q]) async {
    final res = await apiHttp
        .get(Uri.parse('${ApiConfig.baseUrl}$path').replace(queryParameters: q))
        .timeout(ApiConfig.timeout);
    Map<String, dynamic> data;
    try {
      data = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('El servidor no respondió correctamente. Verifica tu conexión.');
    }
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'No se pudo consultar');
    return data;
  }

  /// Clubes de la lista pública; [query] filtra por nombre (mín. 2 letras).
  Future<List<ClubChoice>> search([String query = '']) async {
    final q = query.trim();
    final data = await _get('/public/clubs', q.length >= 2 ? {'q': q} : null);
    return [for (final c in (data['clubs'] as List? ?? const [])) ClubChoice.fromJson(c as Map)];
  }

  /// El club de ese código de invitación (lanza si no existe).
  Future<ClubChoice> byCode(String code) async {
    final c = code.trim().toUpperCase();
    final data = await _get('/public/clubs/code/${Uri.encodeComponent(c)}');
    return ClubChoice.fromJson(data['club'] as Map, code: c);
  }
}
