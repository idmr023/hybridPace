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
/// - cinco avisos cortos **programados** en los últimos 5 s (tic + vibración,
///   se quitan solos) y uno final con pi-pi-pi-pi y cuatro vibraciones fuertes
///   (programado como alarma: Android no lo atrasa). Suenan aunque Android
///   haya cerrado la app y aunque no mires la barra.
///
/// Los sonidos van dentro del APK (`res/raw/rest_end.wav` y
/// `countdown_tick.wav`, los mismos de `assets/sounds/`). Como sonido de
/// notificación, bajan un momento el volumen de la música (no la cortan).
/// Ids 9000–9009 (el coach usa 1000–4999 y las salidas 5000–5999).
class WorkoutAlerts {
  WorkoutAlerts._();

  static const _liveId = 9000, _alarmId = 9001;

  /// Ids de los tics de la cuenta atrás: 9002 (5 s antes) … 9006 (1 s antes).
  static const _tickBaseId = 9002, countdownFrom = 5;
  static const payload = 'workout';
  static const _askedKey = 'workout_alerts_asked_v1';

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
      await _cancelAlarms(p);
      if (counting) {
        await _scheduleCountdown(p, endsAt, routineName);
        await _scheduleAlarm(p, endsAt, doneTitle ?? '¡Descanso terminado!', doneBody ?? routineName);
      }
    } catch (e) {
      debugPrint('[WorkoutAlerts] onBackground: $e');
    }
  }

  static Future<bool> _canExact(FlutterLocalNotificationsPlugin p) async {
    final android = p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return android == null || await android.canScheduleExactNotifications() == true;
  }

  /// Tics de los últimos 5 s: uno por segundo, con sonido corto y vibración,
  /// que se quitan solos. El canal es nuevo porque Android fija el sonido de
  /// un canal al crearlo.
  static Future<void> _scheduleCountdown(FlutterLocalNotificationsPlugin p, DateTime endsAt, String routineName) async {
    if (!await _canExact(p)) return; // sin alarmas exactas llegarían desordenados
    final now = DateTime.now();
    for (var s = countdownFrom; s >= 1; s--) {
      final at = endsAt.subtract(Duration(seconds: s));
      if (!at.isAfter(now.add(const Duration(milliseconds: 300)))) continue;
      await p.zonedSchedule(
        id: _tickBaseId + (countdownFrom - s),
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'workout_countdown_v1',
            'Cuenta atrás del descanso',
            channelDescription: 'Tic en los últimos 5 segundos del descanso',
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.alarm,
            sound: const RawResourceAndroidNotificationSound('countdown_tick'),
            audioAttributesUsage: AudioAttributesUsage.notification,
            enableVibration: true,
            vibrationPattern: Int64List.fromList([0, 120]),
            timeoutAfter: 1500,
            autoCancel: true,
          ),
          iOS: const DarwinNotificationDetails(presentSound: true, interruptionLevel: InterruptionLevel.timeSensitive),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        title: '$s…',
        body: 'Prepárate · $routineName',
        payload: payload,
      );
    }
  }

  static Future<void> _scheduleAlarm(FlutterLocalNotificationsPlugin p, DateTime when, String title, String body) async {
    final exact = await _canExact(p);
    await p.zonedSchedule(
      id: _alarmId,
      scheduledDate: tz.TZDateTime.from(when, tz.UTC),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          // Canal nuevo (v2): pi-pi-pi-pi propio en vez del sonido del sistema.
          'workout_alarm_v2',
          'Fin del descanso',
          channelDescription: 'Pi-pi-pi-pi cuando termina el descanso o la cuenta atrás',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          sound: const RawResourceAndroidNotificationSound('rest_end'),
          // Sonido de notificación: el sistema baja la música un momento, no la pausa.
          audioAttributesUsage: AudioAttributesUsage.notification,
          enableVibration: true,
          // Cuatro vibraciones fuertes, a la par de los pitidos.
          vibrationPattern: Int64List.fromList([0, 160, 70, 160, 70, 160, 70, 160]),
          fullScreenIntent: false,
        ),
        iOS: const DarwinNotificationDetails(presentSound: true, interruptionLevel: InterruptionLevel.timeSensitive),
      ),
      // Como alarma: Android no la atrasa aunque el teléfono esté en reposo.
      androidScheduleMode: exact ? AndroidScheduleMode.alarmClock : AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
      payload: payload,
    );
  }

  static Future<void> _cancelAlarms(FlutterLocalNotificationsPlugin p) async {
    await p.cancel(id: _alarmId);
    for (var i = 0; i < countdownFrom; i++) {
      await p.cancel(id: _tickBaseId + i);
    }
  }

  /// Vuelve a primer plano, termina o se descarta: fuera avisos.
  static Future<void> cancel() async {
    if (!CoachReminders.supported) return;
    final p = await CoachReminders.instance.plugin();
    if (p == null) return;
    try {
      await p.cancel(id: _liveId);
      await _cancelAlarms(p);
    } catch (_) {}
  }
}
