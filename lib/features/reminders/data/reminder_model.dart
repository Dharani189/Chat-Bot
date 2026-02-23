import 'package:uuid/uuid.dart';

class Reminder {
  final String id;
  final String title;
  final DateTime scheduledAt;
  final bool tts;

  Reminder({
    String? id,
    required this.title,
    required this.scheduledAt,
    this.tts = true,
  }) : id = id ?? const Uuid().v4();

  Reminder copyWith({String? title, DateTime? scheduledAt, bool? tts}) => Reminder(
        id: id,
        title: title ?? this.title,
        scheduledAt: scheduledAt ?? this.scheduledAt,
        tts: tts ?? this.tts,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'scheduledAt': scheduledAt.toIso8601String(),
        'tts': tts,
      };

  static Reminder fromJson(Map<String, dynamic> json) => Reminder(
        id: json['id'] as String,
        title: json['title'] as String,
        scheduledAt: DateTime.parse(json['scheduledAt'] as String),
        tts: (json['tts'] as bool?) ?? true,
      );
}
