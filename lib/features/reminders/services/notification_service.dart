import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:permission_handler/permission_handler.dart';
import 'package:android_intent_plus/android_intent.dart';

class NotificationService {
  NotificationService._internal();
  static final NotificationService instance = NotificationService._internal();

  final FlutterLocalNotificationsPlugin _fln = FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    final ios = DarwinInitializationSettings(
      requestSoundPermission: false,
      requestBadgePermission: false,
      requestAlertPermission: false,
    );
    final settings = InitializationSettings(android: android, iOS: ios);

    await _fln.initialize(settings, onDidReceiveNotificationResponse: (resp) {
      if (kDebugMode) print('Notification tapped: ${resp.payload}');
    });

    await _configureLocalTimeZone();

    // Explicitly create the Android notification channel at init
    final androidPlugin = _fln
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

    const channel = AndroidNotificationChannel(
      'reminders',
      'Reminders',
      description: 'Reminder notifications',
      importance: Importance.max,
      playSound: true,
    );
    await androidPlugin?.createNotificationChannel(channel);

    // Exact alarm permission NOT requested automatically at startup to avoid
    // taking users out of the app. Provide a UI button to request later if needed.
    // if (Platform.isAndroid) {
    //   await _ensureExactAlarmPermission();
    // }
  }

  Future<void> requestPermissions() async {
    // iOS permission request
    await _fln
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);

    // Android 13+ (API 33) POST_NOTIFICATIONS permission
    // Use permission_handler to request at runtime; otherwise notifications may not show.
    try {
      if (!kIsWeb && Platform.isAndroid) {
        final status = await Permission.notification.status;
        if (!status.isGranted) {
          final result = await Permission.notification.request();
          if (kDebugMode) {
            print('POST_NOTIFICATIONS permission: $result');
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Requesting Android notification permission failed: $e');
      }
    }
  }

  /// Android 12+ requires SCHEDULE_EXACT_ALARM permission
  Future<void> _ensureExactAlarmPermission() async {
    if (Platform.isAndroid) {
      final status = await Permission.scheduleExactAlarm.status;

      if (status.isDenied || status.isRestricted) {
        if (kDebugMode) {
          print("Requesting exact alarm permission…");
        }

        // Open system settings for user to allow it
        final intent = AndroidIntent(
          action: 'android.settings.REQUEST_SCHEDULE_EXACT_ALARM',
          data: 'package:com.example.chat_app',
        );
        await intent.launch();
      } else {
        if (kDebugMode) {
          print("Exact alarm permission already granted ✅");
        }
      }
    }
  }

  Future<void> _configureLocalTimeZone() async {
    tz.initializeTimeZones();
    try {
      final dynamic tzInfo = await FlutterTimezone.getLocalTimezone();
      String? timeZoneName;

      if (tzInfo is String) {
        timeZoneName = tzInfo;
      } else {
        try {
          final dynamic json = (tzInfo as dynamic).toJson();
          if (json is Map) {
            final candidates = ['timezone', 'timeZone', 'name', 'id', 'zoneId', 'timeZoneId'];
            for (final key in candidates) {
              final v = json[key];
              if (v is String && v.isNotEmpty) {
                timeZoneName = v;
                break;
              }
            }
          }
        } catch (_) {}

        if (timeZoneName == null) {
          try {
            timeZoneName = (tzInfo as dynamic).timezone as String;
          } catch (_) {}
          try {
            timeZoneName ??= (tzInfo as dynamic).timeZone as String;
          } catch (_) {}
          try {
            timeZoneName ??= (tzInfo as dynamic).name as String;
          } catch (_) {}
          try {
            timeZoneName ??= (tzInfo as dynamic).id as String;
          } catch (_) {}
          try {
            timeZoneName ??= (tzInfo as dynamic).zoneId as String;
          } catch (_) {}
          try {
            timeZoneName ??= (tzInfo as dynamic).timeZoneId as String;
          } catch (_) {}
        }
      }

      if (timeZoneName == null) {
        throw StateError('Unable to determine timezone name from ${tzInfo.runtimeType}');
      }

      tz.setLocalLocation(tz.getLocation(timeZoneName));
    } catch (e) {
      if (kDebugMode) print('Could not get the local timezone: $e');
      tz.setLocalLocation(tz.local);
    }
  }

  NotificationDetails _notificationDetails() {
    const androidDetails = AndroidNotificationDetails(
      'reminders',
      'Reminders',
      channelDescription: 'Reminder notifications',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
    );
    const iosDetails = DarwinNotificationDetails();
    return const NotificationDetails(android: androidDetails, iOS: iosDetails);
  }

  Future<void> showNow({
    required int id,
    required String title,
    String? body,
    String? payload,
  }) async {
    final details = _notificationDetails();
    await _fln.show(id, title, body, details, payload: payload);
  }

  Future<void> scheduleNotification({
    required int id,
    required String title,
    required DateTime when,
    String? body,
    String? payload,
  }) async {
    // Normalize to local tz and roll forward if the selected time has already
    // passed today. This ensures e.g. 11:00 schedules for the next day 11:00.
    final nowTz = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduled = tz.TZDateTime.from(when, tz.local);
    if (!scheduled.isAfter(nowTz)) {
      // keep rolling to the next day until it's in the future
      scheduled = tz.TZDateTime(
        tz.local,
        nowTz.year,
        nowTz.month,
        nowTz.day,
        scheduled.hour,
        scheduled.minute,
        scheduled.second,
        scheduled.millisecond,
        scheduled.microsecond,
      );
      while (!scheduled.isAfter(nowTz)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
    }
    final details = _notificationDetails();

    if (kDebugMode) {
      print('[NotificationService] Scheduling id=$id title="$title" at $scheduled (tz=${tz.local.name})');
    }

    try {
      await _fln.zonedSchedule(
        id,
        title,
        body,
        scheduled,
        details,
        payload: payload,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: null,
      );
    } catch (e) {
      if (kDebugMode) {
        print("Exact scheduling failed, retrying with inexact mode: $e");
      }
      try {
        await _fln.zonedSchedule(
          id,
          title,
          body,
          scheduled,
          details,
          payload: payload,
          androidScheduleMode: AndroidScheduleMode.inexact,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: null,
        );
      } catch (e2) {
        if (kDebugMode) {
          print('Inexact scheduling also failed: $e2');
        }
        // Do not fire immediately; better to fail silent than incorrect time.
      }
    }
  }

  Future<void> scheduleReminder({
    required int id,
    required String title,
    required DateTime scheduledDateTime,
    String? body,
    String? payload,
  }) =>
      scheduleNotification(
        id: id,
        title: title,
        when: scheduledDateTime,
        body: body,
        payload: payload,
      );

  Future<void> cancel(int id) => _fln.cancel(id);

  Future<void> cancelAll() => _fln.cancelAll();
}
