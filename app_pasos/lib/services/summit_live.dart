import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/summit.dart';
import 'coach_reminders.dart';
import 'summit_api.dart';

/// Rango de ids del aviso de La Cumbre (el coach usa < 5000, las salidas
/// 5000–5999 y el descanso del gimnasio 9000–9009).
const kSummitReminderId = 6000;

/// Resumen de mi subida para la tarjeta de Inicio.
String summitProgressText(SummitState s) {
  final me = s.me;
  if (me == null) return '${s.mountain.name}: súbelo entrenando, con tus amigos';
  if (s.lastWeek != null) return 'Tienes un premio de la semana pasada por cobrar';
  if (s.canClaim) return '¡Hiciste cumbre en ${s.mountain.name}! Cobra tu premio';
  if (me.summited) return 'Hiciste cumbre en ${s.mountain.name}';
  if (me.frac <= 0) return '${s.mountain.name}: entrena hoy y empieza a subir';
  return '${s.mountain.name} · vas al ${(me.frac * 100).floor()} %';
}

/// Cuándo avisar que el avatar está por bajar: a las 18:00 del último día que
/// evita la bajada, o null si no toca o ya pasó.
DateTime? summitReminderAt(SummitState s, DateTime now) {
  final day = s.trainBy;
  if (day == null) return null;
  final at = DateTime(day.year, day.month, day.day, 18);
  return at.isAfter(now) ? at : null;
}

/// El último estado conocido del cerro (para Inicio) y su aviso local.
class SummitLive {
  SummitLive._();
  static final instance = SummitLive._();
  static const payload = 'summit';

  final state = ValueNotifier<SummitState?>(null);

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
            'La Cumbre',
            channelDescription: 'Aviso el día antes de que tu avatar empiece a bajar del cerro',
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
