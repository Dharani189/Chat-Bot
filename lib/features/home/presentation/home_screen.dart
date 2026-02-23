import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:chat_bot/features/ai_chat/presentation/ai_chat_screen.dart';
import 'package:chat_bot/features/auth/presentation/auth_providers.dart';
import 'package:chat_bot/features/chat/presentation/chat_list_screen.dart';
import 'package:chat_bot/features/home/presentation/chat_drawer.dart';

class HomeScreen extends StatefulWidget {
  static const routeName = '/home';

  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const List<Widget> _widgetOptions = <Widget>[
    AiChatScreen(),
    ChatListScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chat App'),
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        actions: [
          // Reminders button
          IconButton(
            icon: const Icon(Icons.notifications),
            tooltip: 'Reminders',
            onPressed: () => Navigator.of(context).pushNamed('/reminders'),
          ),
          // ...other actions if needed...
        ],
      ),
      drawer: const Drawer(
        child: SafeArea(child: ChatDrawer()),
      ),
      body: Center(
        child: _widgetOptions.elementAt(0),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add reminder',
        child: const Icon(Icons.add_alert),
        onPressed: () => Navigator.of(context).pushNamed('/reminders'),
      ),
    );
  }
}