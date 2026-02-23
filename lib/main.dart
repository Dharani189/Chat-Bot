import 'package:chat_bot/utils/timezone_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'features/reminders/services/notification_service.dart';
import 'features/reminders/services/fcm_service.dart';
import 'package:flutter/foundation.dart';
import 'features/home/presentation/chat_drawer.dart';
import 'features/ai_chat/presentation/ai_chat_screen.dart';
import 'features/reminders/presentation/reminders_screen.dart';
import 'features/auth/presentation/auth_providers.dart';
import 'core/permissions/notification_permission_helper.dart';
import 'features/auth/presentation/sign_in_screen.dart';
import 'app.dart';

// Top-level background handler for FCM
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (kDebugMode) {
    print("Handling a background message: ${message.messageId}");
    print('Message data: ${message.data}');
    print('Message notification: ${message.notification}');
  }
}


void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  // Ensure timezone and notifications are ready BEFORE any scheduling happens
  try {
    await configureLocalTimeZone();
  } catch (e) {
    debugPrint('configureLocalTimeZone failed: $e');
  }
  try {
    await NotificationService.instance.init();
  } catch (e) {
    debugPrint('NotificationService.init failed: $e');
  }
  try {
    await NotificationService.instance.requestPermissions();
  } catch (e) {
    debugPrint('requestPermissions failed: $e');
  }

  // Start the app
  runApp(const ProviderScope(child: ChatApp()));

  // Remaining initialization after first frame
  WidgetsBinding.instance.addPostFrameCallback((_) {
    _postAppInit();
  });
}

Future<void> _postAppInit() async {
  try {
    await configureLocalTimeZone();
  } catch (e) {
    debugPrint('configureLocalTimeZone failed: $e');
  }
  try {
    await NotificationService.instance.init();
  } catch (e) {
    debugPrint('NotificationService.init failed: $e');
  }
  try {
    await NotificationService.instance.requestPermissions();
  } catch (e) {
    debugPrint('requestPermissions failed: $e');
  }
  // Avoid opening system settings automatically on startup.
  // If you need Exact Alarm permission, surface this in-app later.
  try {
    await FcmService().init();
  } catch (e) {
    debugPrint('FcmService init failed: $e');
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Chat',
      theme: ThemeData(useMaterial3: true),
      home: const HomeShell(),
      routes: {
        AiChatScreen.routeName: (_) => const AiChatScreen(),
        RemindersScreen.routeName: (_) => const RemindersScreen(),
      },
    );
  }
}

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateChangesProvider).value;
    // If not signed in, show sign-in UI
    if (user == null) {
      return const SignInScreen();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Flutter Chat'),
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications),
            tooltip: 'Reminders',
            onPressed: () => Navigator.of(context).pushNamed(RemindersScreen.routeName),
          ),
        ],
      ),
      drawer: const Drawer(
        child: const SafeArea(
          child: const ChatDrawer(),
        ),
      ),
      body: const Center(
        // change this to your desired home content (chat list / ai chat)
        child: Text('Welcome to Chat App'),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add reminder',
        child: const Icon(Icons.add_alert),
        onPressed: () => Navigator.of(context).pushNamed(RemindersScreen.routeName),
      ),
    );
  }
}

void _showChatsMenu(BuildContext context, WidgetRef ref) {
  final user = ref.read(authStateChangesProvider).value;
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) {
      if (user == null) {
        return const Padding(
          padding: EdgeInsets.all(16.0),
          child: Center(child: Text('Sign in to see your chats')),
        );
      }
      final sessionsAsync = ref.watch(aiChatSessionsProvider(user.uid));
      return sessionsAsync.when(
        data: (items) {
          if (items.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(16.0),
              child: Center(child: Text('No chats yet')),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final s = items[index];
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
                          await store.renameSession(user.uid, s.id, newTitle);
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
                          await store.deleteSession(user.uid, s.id);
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
        loading: () => const SizedBox(height: 240, child: Center(child: CircularProgressIndicator())),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text('Failed to load: $e'),
        ),
      );
    },
  );
}
