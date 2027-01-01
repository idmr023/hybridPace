import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/summit.dart';
import '../utils/summit_text.dart';
import 'coach_reminders.dart';
import 'summit_api.dart';

/// Rango de ids del aviso de La Expedición (el coach usa < 5000, las salidas
/// 5000–5999 y el descanso del gimnasio 9000–9009).
const kSummitReminderId = 6000;

/// Cuándo avisar que el avatar está por bajar: a las 18:00 del último día que
/// evita la bajada, o null si no toca o ya pasó.
DateTime? summitReminderAt(SummitState s, DateTime now) {
  final day = s.trainBy;
  if (day == null) return null;
  final at = DateTime(day.year, day.month, day.day, 18);
  return at.isAfter(now) ? at : null;
}

/// El último estado conocido de la montaña (para Inicio) y su aviso local.
class SummitLive {
  SummitLive._();
  static final instance = SummitLive._();
  static const payload = 'summit';

  final state = ValueNotifier<SummitState?>(null);

  /// Con quién quiere competir (null = lo que convenga). Se guarda en el celular.
  final rivals = ValueNotifier<Rivals?>(null);
  static const _rivalsKey = 'summit_rivals', _seenKey = 'summit_seen';

  Future<void> loadRivals() async {
    try {
      final v = (await SharedPreferences.getInstance()).getString(_rivalsKey);
      rivals.value = Rivals.values.where((r) => r.name == v).firstOrNull;
    } catch (e) {
      debugPrint('[SummitLive] $e');
    }
  }

  void chooseRivals(Rivals r) {
    rivals.value = r;
    SharedPreferences.getInstance().then((p) => p.setString(_rivalsKey, r.name)).ignore();
  }

  /// A qué altura me vi la última vez en esta montaña (null = primera vez) y
  /// anota la de ahora.
  Future<int?> lastSeen(SummitState s) async {
    final me = s.me;
    if (me == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final parts = (prefs.getString(_seenKey) ?? '').split('|');
      final mine = '${me.id}|${s.mountain.key}';
      await prefs.setString(_seenKey, '$mine|${me.altitudeM}');
      return parts.length == 3 && '${parts[0]}|${parts[1]}' == mine ? int.tryParse(parts[2]) : null;
    } catch (_) {
      return null;
    }
  }

  /// Lo pide al servidor; si falla, Inicio se queda con lo que tenía.
  Future<void> refresh([SummitApi api = const SummitApi()]) async {
    try {
      update(await api.current());
    } catch (e) {
      debugPrint('[SummitLive] $e');
    }
  }

  void update(SummitState s) {
    state.value = s;
    _schedule(s);
  }

  /// Al cerrar sesión: el avance y el aviso eran de esa cuenta.
  Future<void> clear() async {
    state.value = null;
    await _schedule(null);
  }

  Future<void> _schedule(SummitState? s) async {
    if (!CoachReminders.supported) return;
    try {
      final p = await CoachReminders.instance.plugin();
      if (p == null) return;
      await CoachReminders.cancelRange(p, kSummitReminderId, kSummitReminderId + 1);
      final at = s == null ? null : summitReminderAt(s, DateTime.now());
      if (at == null) return;
      await p.zonedSchedule(
        id: kSummitReminderId,
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'summit_reminders',
            'La Expedición',
            channelDescription: 'Aviso el día antes de que tu avatar empiece a bajar de la montaña',
            styleInformation: BigTextStyleInformation(''),
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Tu avatar se está cansando',
        body: 'Si hoy no entrenas, mañana empieza a bajar de ${s!.mountain.name}. Cuenta todo: caminar, correr, gimnasio…',
        payload: payload,
      );
    } catch (e) {
      debugPrint('[SummitLive] aviso: $e');
    }
  }
}
