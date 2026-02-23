import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:app_settings/app_settings.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';

class NotificationPermissionHelper {
  // Request notification permission (Android 13+ / iOS)
  static Future<void> requestNotificationPermission() async {
    if (Platform.isAndroid || Platform.isIOS) {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        debugPrint('✅ Notifications permission granted');
      } else if (settings.authorizationStatus == AuthorizationStatus.denied) {
        debugPrint('❌ Notifications denied – opening settings...');
        AppSettings.openAppSettings(type: AppSettingsType.notification);
      } else {
        debugPrint('⚠️ Notification permission status: ${settings.authorizationStatus}');
      }
    }
  }

  // Check if “Exact Alarm” permission is granted (Android 12+)
  static Future<bool> hasExactAlarmPermission() async {
    if (Platform.isAndroid) {
      final granted = await Permission.scheduleExactAlarm.isGranted;
      if (granted) {
        debugPrint('✅ Exact alarm permission is granted');
      } else {
        debugPrint('⚠️ Exact alarm permission is NOT granted');
      }
      return granted;
    }
    return true;
  }

  // Open the system settings page for “Exact Alarms”
  static Future<void> openExactAlarmSettings() async {
    if (Platform.isAndroid) {
      final intent = AndroidIntent(
        action: 'android.settings.REQUEST_SCHEDULE_EXACT_ALARM',
        flags: <int>[Flag.FLAG_ACTIVITY_NEW_TASK],
      );
      await intent.launch();
    }
  }

  // Master function – call this on app startup
  static Future<void> ensureAllPermissions() async {
    await requestNotificationPermission();

    // Only check exact alarms on Android
    if (Platform.isAndroid) {
      final hasExact = await hasExactAlarmPermission();
      if (!hasExact) {
        await openExactAlarmSettings();
      }
    }
  }
}
