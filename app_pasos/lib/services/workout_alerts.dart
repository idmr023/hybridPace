import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'coach_reminders.dart';

/// Avisos del entrenamiento de gym con la app en segundo plano o cerrada
/// (Android/iOS; en web no hace nada):
/// - una notificación fija con la cuenta atrás del descanso (o el reloj del
///   entrenamiento) que se ve en la barra y abre la app al tocarla;
/// - una notificación **programada** con sonido para cuando termina el
///   descanso o la cuenta atrás, que suena aunque Android haya cerrado la app.
///
/// El sonido de la notificación es del sistema: baja un momento el volumen de
/// la música (no la corta). Ids 9000–9009 (el coach usa 1000–4999 y las
/// salidas 5000–5999).
class WorkoutAlerts {
  WorkoutAlerts._();

  static const _liveId = 9000, _alarmId = 9001;
  static const payload = 'workout';
  static const _askedKey = 'workout_alerts_asked_v1';

  /// true mientras la pantalla del entrenamiento está abierta.
  static bool screenOpen = false;

  static const _liveChannel = AndroidNotificationDetails(
    'workout_live',
    'Entrenamiento en curso',
    channelDescription: 'Cuenta atrás del descanso mientras la app está en segundo plano',
    importance: Importance.low,
    priority: Priority.low,
    playSound: false,
    enableVibration: false,
    onlyAlertOnce: true,
    ongoing: true,
    autoCancel: false,
    category: AndroidNotificationCategory.workout,
  );

  /// Una vez por instalación: explica y pide notificaciones y alarmas exactas
  /// (sin alarmas exactas, Android puede avisar minutos tarde).
  static Future<void> ensurePermissions(BuildContext context) async {
    if (!CoachReminders.supported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_askedKey) == true) return;
      await prefs.setBool(_askedKey, true);
      if (!context.mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Avisos del descanso'),
          content: const Text(
            'Para avisarte cuando termine el descanso aunque salgas de la app o el teléfono la cierre, '
            'activa las notificaciones y las alarmas exactas.\n\n'
            'El aviso baja un momento tu música, no la corta.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ahora no')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Activar')),
          ],
        ),
      );
      if (ok != true) return;
      await CoachReminders.instance.requestPermission();
      final p = await CoachReminders.instance.plugin();
      final android = p?.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null && await android.canScheduleExactNotifications() != true) {
        await android.requestExactAlarmsPermission();
      }
    } catch (e) {
      debugPrint('[WorkoutAlerts] permisos: $e');
    }
  }

  /// La app pasa a segundo plano. Con [endsAt] (descanso o cuenta atrás en
  /// curso) muestra la cuenta atrás y programa el aviso con sonido; sin él,
  /// solo el reloj del entrenamiento.
  static Future<void> onBackground({
    required String routineName,
    required DateTime startedAt,
    DateTime? endsAt,
    String? runningTitle,
    String? doneTitle,
    String? doneBody,
  }) async {
    final p = await CoachReminders.instance.plugin();
    if (p == null) return;
    try {
      final now = DateTime.now();
      final counting = endsAt != null && endsAt.isAfter(now);
      final android = AndroidNotificationDetails(
        _liveChannel.channelId,
        _liveChannel.channelName,
        channelDescription: _liveChannel.channelDescription,
        importance: _liveChannel.importance,
        priority: _liveChannel.priority,
        playSound: false,
        enableVibration: false,
        onlyAlertOnce: true,
        ongoing: true,
        autoCancel: false,
        category: AndroidNotificationCategory.workout,
        showWhen: true,
        usesChronometer: true,
        chronometerCountDown: counting,
        when: (counting ? endsAt : startedAt).millisecondsSinceEpoch,
        // La cuenta atrás se quita sola al llegar a cero (llega el aviso con sonido).
        timeoutAfter: counting ? endsAt.difference(now).inMilliseconds : null,
      );
      await p.show(
        id: _liveId,
        title: counting ? (runningTitle ?? 'Descanso') : 'Entrenamiento en curso',
        body: counting ? routineName : '$routineName · toca para volver',
        notificationDetails: NotificationDetails(android: android, iOS: const DarwinNotificationDetails(presentSound: false)),
        payload: payload,
      );
      await p.cancel(id: _alarmId);
      if (counting) await _scheduleAlarm(p, endsAt, doneTitle ?? '¡Descanso terminado!', doneBody ?? routineName);
    } catch (e) {
      debugPrint('[WorkoutAlerts] onBackground: $e');
    }
  }

  static Future<void> _scheduleAlarm(FlutterLocalNotificationsPlugin p, DateTime when, String title, String body) async {
    final android = p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final exact = android == null || await android.canScheduleExactNotifications() == true;
    await p.zonedSchedule(
      id: _alarmId,
      scheduledDate: tz.TZDateTime.from(when, tz.UTC),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'workout_alarm',
          'Fin del descanso',
          channelDescription: 'Suena cuando termina el descanso o la cuenta atrás',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          // Sonido de notificación: el sistema baja la música un momento, no la pausa.
          audioAttributesUsage: AudioAttributesUsage.notification,
          enableVibration: true,
        ),
        iOS: DarwinNotificationDetails(presentSound: true, interruptionLevel: InterruptionLevel.timeSensitive),
      ),
      androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
      payload: payload,
    );
  }

  /// Vuelve a primer plano, termina o se descarta: fuera avisos.
  static Future<void> cancel() async {
    if (!CoachReminders.supported) return;
    final p = await CoachReminders.instance.plugin();
    if (p == null) return;
    try {
      await p.cancel(id: _liveId);
      await p.cancel(id: _alarmId);
    } catch (_) {}
  }
}
