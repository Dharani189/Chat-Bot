import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../reminders/data/reminder_repository.dart';
import '../../reminders/data/reminder_model.dart';
import '../services/notification_service.dart'; // <-- fixed relative import
import '../../auth/presentation/auth_providers.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter/foundation.dart';

final reminderRepositoryProvider = Provider<ReminderRepository>((ref) {
  return ReminderRepository();
});

class RemindersScreen extends ConsumerStatefulWidget {
  static const routeName = '/reminders';
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  final _tts = FlutterTts();
  late Future<List<Reminder>> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(reminderRepositoryProvider).load();
  }

  Future<void> _reload() async {
    setState(() {
      _future = ref.read(reminderRepositoryProvider).load();
    });
  }

  Future<void> _addOrEdit({Reminder? existing}) async {
    final titleController = TextEditingController(text: existing?.title ?? '');
    DateTime scheduledAt = existing?.scheduledAt ?? DateTime.now().add(const Duration(minutes: 5));
    bool tts = existing?.tts ?? true;

    final result = await showDialog<Reminder>(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setStateDialog) {
          return AlertDialog(
            title: Text(existing == null ? 'New reminder' : 'Edit reminder'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'When: ${scheduledAt.toLocal()}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: scheduledAt,
                            firstDate: DateTime.now().subtract(const Duration(days: 0)),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (date == null) return;
                          final time = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.fromDateTime(scheduledAt),
                          );
                          if (time == null) return;
                          setStateDialog(() {
                            scheduledAt = DateTime(
                              date.year,
                              date.month,
                              date.day,
                              time.hour,
                              time.minute,
                            );
                          });
                        },
                        child: const Text('Pick time'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    value: tts,
                    onChanged: (v) => setStateDialog(() => tts = v ?? true),
                    title: const Text('Use TTS when opened'),
                    subtitle: const Text('Speaks the reminder when you open it from notification'),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              FilledButton(
                onPressed: () {
                  final rem = (existing ?? Reminder(title: titleController.text.trim(), scheduledAt: scheduledAt, tts: tts))
                      .copyWith(title: titleController.text.trim(), scheduledAt: scheduledAt, tts: tts);
                  Navigator.pop(context, rem);
                },
                child: const Text('Save'),
              )
            ],
          );
        });
      },
    );

    if (result != null) {
      final repo = ref.read(reminderRepositoryProvider);
      if (existing == null) {
        await repo.add(result);
      } else {
        await repo.update(result);
      }

      // ensure stable int id for notification scheduling (derive from string id)
      final int notifId = result.id.hashCode;

      await NotificationService.instance.scheduleNotification(
        id: notifId,
        title: result.title,
        when: result.scheduledAt,
        body: result.title,
        payload: '{"reminderId":$notifId}',
      );
      // Also persist to Firestore so a Cloud Function can deliver FCM at the time
      final userId = ref.read(authStateChangesProvider).value?.uid;
      if (userId != null) {
        await FirebaseFirestore.instance.collection('reminders').add({
          'userId': userId,
          'title': result.title,
          'scheduledAt': Timestamp.fromDate(result.scheduledAt),
          'delivered': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Scheduled: ${result.title} at ${result.scheduledAt.toLocal()}')),
      );
      await _reload();
    }
  }

  Future<void> _delete(Reminder r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete reminder?'),
        content: Text(r.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(reminderRepositoryProvider).delete(r.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reminder deleted')),
      );
      await _reload();
    }
  }

  Future<void> _speak(String text) async {
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
  }

  // when user saves a reminder (pseudo-handler)
  Future<void> _onSaveReminder(DateTime reminderTime, String title, String note) async {
    // create your reminder in Firestore / local DB first, get reminderId
    final reminderId = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    // schedule local notification (use a stable int id per reminder)
    await NotificationService.instance.scheduleReminder(
      id: reminderId,
      title: title.isNotEmpty ? title : 'Reminder',
      body: note.isNotEmpty ? note : 'You set a reminder',
      scheduledDateTime: reminderTime,
      payload: '{"reminderId":$reminderId}',
    );

    // save reminder record to Firestore/local DB as you already do
    // ...existing code...
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reminders'),
        actions: [
          IconButton(
            tooltip: 'Test notification',
            icon: const Icon(Icons.alarm_on),
            onPressed: () async {
              if (kIsWeb) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Notifications are not supported on web. Test on Android/iOS.')),
                );
                return;
              }
              final when = DateTime.now().add(const Duration(seconds: 5));
              final testId = DateTime.now().millisecondsSinceEpoch % 100000;
              await NotificationService.instance.scheduleNotification(
                id: testId,
                title: 'Test reminder (5s)',
                when: when,
                body: 'This is a test local reminder',
              );
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Scheduled test notification for ${when.toLocal()}')),
              );
            },
          ),
          IconButton(onPressed: () => _addOrEdit(), icon: const Icon(Icons.add_alert)),
        ],
      ),
      body: FutureBuilder<List<Reminder>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) {
            return const Center(child: Text('No reminders yet'));
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, i) {
              final r = items[i];
              return ListTile(
                title: Text(r.title),
                subtitle: Text('At ${r.scheduledAt.toLocal()}'),
                leading: const Icon(Icons.alarm),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    IconButton(
                      tooltip: 'Speak',
                      icon: const Icon(Icons.volume_up),
                      onPressed: () => _speak(r.title),
                    ),
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit),
                      onPressed: () => _addOrEdit(existing: r),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _delete(r),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
