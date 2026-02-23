import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Configure the timezone database and set the local location.
/// Must be called before scheduling any zoned notifications.
Future<void> configureLocalTimeZone() async {
  // Initialize timezone database once.
  try {
    tz.initializeTimeZones();
  } catch (_) {
    // It's safe if called multiple times; ignore.
  }

  String timeZoneName = 'Etc/UTC';
  try {
    // FlutterTimezone.getLocalTimezone() (v5+) returns a TimezoneInfo object.
    // Safely extract a name string from whatever is returned.
    final tzResult = await FlutterTimezone.getLocalTimezone();

    String? extracted;
    try {
      // prefer `.name` if present
      final dynamic dyn = tzResult;
      extracted = dyn?.name?.toString();
    } catch (_) {
      // fallback to toString()
      extracted = tzResult?.toString();
    }

    if (extracted != null && extracted.isNotEmpty) {
      timeZoneName = extracted;
    }

    debugPrint('Detected local timezone: $timeZoneName');
  } catch (e) {
    debugPrint('Failed to get local timezone, defaulting to UTC. Error: $e');
  }

  try {
    final location = tz.getLocation(timeZoneName);
    tz.setLocalLocation(location);
    debugPrint('Set local timezone location to: $timeZoneName');
  } catch (e) {
    debugPrint('Failed to set timezone "$timeZoneName". Falling back to UTC. Error: $e');
    tz.setLocalLocation(tz.getLocation('Etc/UTC'));
  }
}