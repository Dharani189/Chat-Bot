import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'reminder_model.dart';

class ReminderRepository {
  static const _storageKey = 'reminders_v1';

  Future<List<Reminder>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    return list.map(Reminder.fromJson).toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
  }

  Future<void> saveAll(List<Reminder> items) async {
    final prefs = await SharedPreferences.getInstance();
    final data = jsonEncode(items.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey, data);
  }

  Future<void> add(Reminder reminder) async {
    final list = await load();
    list.add(reminder);
    await saveAll(list);
  }

  Future<void> update(Reminder reminder) async {
    final list = await load();
    final idx = list.indexWhere((r) => r.id == reminder.id);
    if (idx != -1) {
      list[idx] = reminder;
      await saveAll(list);
    }
  }

  Future<void> delete(String id) async {
    final list = await load();
    list.removeWhere((r) => r.id == id);
    await saveAll(list);
  }

  // Very simple natural-language parsing for phrases like:
  // "Remind me to take medicine at 8 PM" or
  // "Set a reminder to call mom tomorrow at 10 AM"
  ParsedReminder? parseFromText(String input, {DateTime? now}) {
    final text = input.toLowerCase().trim();
    now ??= DateTime.now();

    final isReminder = text.contains('remind me') || text.contains('set a reminder');
    if (!isReminder) return null;

    // Relative duration: "in 5 minutes", "in 2 hours", "in 3 days"
    final relReg = RegExp(r'in\s+(\d{1,3})\s*(minute|minutes|hour|hours|day|days)');
    final relMatch = relReg.firstMatch(text);
    if (relMatch != null) {
      final qty = int.tryParse(relMatch.group(1) ?? '0') ?? 0;
      final unit = relMatch.group(2) ?? 'minutes';
      Duration delta;
      switch (unit) {
        case 'minute':
        case 'minutes':
          delta = Duration(minutes: qty);
          break;
        case 'hour':
        case 'hours':
          delta = Duration(hours: qty);
          break;
        case 'day':
        case 'days':
          delta = Duration(days: qty);
          break;
        default:
          delta = Duration(minutes: qty);
      }
      final when = now.add(delta);
      // Extract a rough title (after 'remind me to' or 'set a reminder to')
      String title = _extractTitle(input);
      title = title.isEmpty ? 'Reminder' : title;
      return ParsedReminder(title: title, when: when);
    }

    // Extract time: e.g., 8 pm, 10:30 am
    final timeReg = RegExp(r'(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?');
    final timeMatch = timeReg.firstMatch(text);

    // Determine base day: today or tomorrow
    bool isTomorrow = text.contains('tomorrow');
    bool isToday = text.contains('today');

    // Extract title roughly between "remind me to" and "at <time>"
    String title = _extractTitle(input);
    if (timeMatch != null) {
      final m = timeMatch.group(0)!;
      final cut = title.toLowerCase().indexOf(m);
      if (cut != -1) {
        title = title.substring(0, cut).trim();
      }
    }
    title = title.isEmpty ? 'Reminder' : title;

    if (timeMatch == null) {
      // No explicit time provided. Use sensible defaults.
      // - If 'tomorrow' specified: 9:00 AM tomorrow
      // - If 'today' specified: next full hour today (or +1h)
      // - Otherwise: return null (to allow UI to prompt for a time)
      String title = _extractTitle(input);
      title = title.isEmpty ? 'Reminder' : title;

      if (isTomorrow) {
        final base = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
        final when = DateTime(base.year, base.month, base.day, 9, 0);
        return ParsedReminder(title: title, when: when);
      }
      if (isToday) {
        final nextHour = now.add(const Duration(hours: 1));
        final when = DateTime(now.year, now.month, now.day, nextHour.hour, 0);
        if (when.isAfter(now)) {
          return ParsedReminder(title: title, when: when);
        }
      }
      return null; // Let caller handle prompting for time
    }

    int hour = int.parse(timeMatch.group(1)!);
    int minute = int.tryParse(timeMatch.group(2) ?? '0') ?? 0;
    final meridian = timeMatch.group(3);

    if (meridian != null) {
      final isPM = meridian.toLowerCase() == 'pm';
      if (hour == 12) {
        hour = isPM ? 12 : 0;
      } else if (isPM) {
        hour += 12;
      }
    }

    DateTime date = DateTime(now.year, now.month, now.day, hour, minute);
    if (isTomorrow) {
      date = date.add(const Duration(days: 1));
    } else if (!isToday && date.isBefore(now)) {
      // Assume tomorrow if the time already passed today
      date = date.add(const Duration(days: 1));
    }

    return ParsedReminder(title: title, when: date);
  }
}

class ParsedReminder {
  final String title;
  final DateTime when;
  ParsedReminder({required this.title, required this.when});
}

String _extractTitle(String input) {
  final text = input.toLowerCase();
  String title = input;
  final toIdx = text.indexOf('remind me to');
  final setIdx = text.indexOf('set a reminder to');
  int startIdx = -1;
  if (toIdx != -1) startIdx = toIdx + 'remind me to'.length;
  if (setIdx != -1) startIdx = setIdx + 'set a reminder to'.length;
  if (startIdx != -1) {
    title = input.substring(startIdx).trim();
  }
  return title;
}
