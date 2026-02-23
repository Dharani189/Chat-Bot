import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_bot/features/auth/presentation/auth_providers.dart';
import 'package:chat_bot/features/ai_chat/presentation/ai_chat_screen.dart';
import 'package:chat_bot/features/reminders/services/notification_service.dart';

class ChatDrawer extends ConsumerWidget {
  const ChatDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateChangesProvider).value;
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header with reminder action
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Text('Your chats', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                IconButton(
                  tooltip: 'Set reminder',
                  icon: const Icon(Icons.alarm_add),
                  onPressed: () async {
                    await _showReminderDialog(context);
                  },
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Content
          Expanded(
            child: user == null
                ? const Center(child: Text('Sign in to see your chats'))
                : _ChatSessionsList(userId: user.uid),
          ),
        ],
      ),
    );
  }

  Future<void> _showReminderDialog(BuildContext context) async {
    String title = '';
    DateTime when = DateTime.now().add(const Duration(minutes: 10));
    final titleController = TextEditingController(text: title);

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setStateDialog) {
          return AlertDialog(
            title: const Text('Create reminder'),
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
                          'When: ${when.toLocal()}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final date = await showDatePicker(
                            context: ctx,
                            initialDate: when,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
                          );
                          if (date == null) return;
                          final time = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay.fromDateTime(when),
                          );
                          if (time == null) return;
                          setStateDialog(() {
                            when = DateTime(date.year, date.month, date.day, time.hour, time.minute);
                          });
                        },
                        child: const Text('Pick time'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
            ],
          );
        });
      },
    );

    if (result == true) {
      final t = titleController.text.trim().isEmpty ? 'Reminder' : titleController.text.trim();
      await NotificationService.instance.scheduleNotification(
        id: when.millisecondsSinceEpoch % 100000,
        title: t,
        when: when,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Reminder scheduled for ${when.toLocal()}')),
        );
      }
    }
  }
}

class _ChatSessionsList extends ConsumerWidget {
  const _ChatSessionsList({required this.userId});
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionsAsync = ref.watch(aiChatSessionsProvider(userId));
    return sessionsAsync.when(
      data: (sessions) {
        if (sessions.isEmpty) {
          return const Center(child: Text('No chats yet'));
        }
        return ListView.separated(
          itemCount: sessions.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final s = sessions[index];
            return ListTile(
              title: Text(
                s.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).pushNamed(
                  AiChatScreen.routeName,
                  arguments: s.id,
                );
              },
              trailing: PopupMenuButton<String>(
                onSelected: (value) async {
                  final store = ref.read(aiChatStoreProvider);
                  switch (value) {
                    case 'rename':
                      final controller = TextEditingController(text: s.title);
                      final newTitle = await showDialog<String>(
                        context: context,
                        builder: (dctx) => AlertDialog(
                          title: const Text('Rename chat'),
                          content: TextField(
                            controller: controller,
                            autofocus: true,
                            decoration: const InputDecoration(hintText: 'Title'),
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(dctx), child: const Text('Cancel')),
                            FilledButton(onPressed: () => Navigator.pop(dctx, controller.text.trim()), child: const Text('Save')),
                          ],
                        ),
                      );
                      if (newTitle != null && newTitle.isNotEmpty) {
                        await store.renameSession(userId, s.id, newTitle);
                      }
                      break;
                    case 'delete':
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (dctx) => AlertDialog(
                          title: const Text('Delete chat?'),
                          content: const Text('This will remove the chat and its messages permanently.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(dctx, false), child: const Text('Cancel')),
                            FilledButton(onPressed: () => Navigator.pop(dctx, true), child: const Text('Delete')),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await store.deleteSession(userId, s.id);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Chat deleted')),
                          );
                        }
                      }
                      break;
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'rename', child: Text('Rename')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Failed to load: $e')),
    );
  }
}
