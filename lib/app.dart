import 'package:flutter/material.dart';
import 'package:chat_bot/features/auth/presentation/auth_gate.dart';
import 'package:chat_bot/features/chat/presentation/chat_room_screen.dart';
import 'package:chat_bot/features/home/presentation/home_screen.dart';
import 'package:chat_bot/features/profile/presentation/profile_screen.dart';
import 'package:chat_bot/features/auth/presentation/sign_in_screen.dart';
import 'package:chat_bot/features/auth/presentation/sign_up_screen.dart';
import 'package:chat_bot/features/ai_chat/presentation/ai_chat_screen.dart';
import 'package:chat_bot/features/reminders/presentation/reminders_screen.dart';
import 'package:chat_bot/features/chat/presentation/chat_list_screen.dart';

class ChatApp extends StatelessWidget {
  const ChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chat App',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const AuthGate(),
      routes: {
        '/reminders': (_) => const RemindersScreen(),
        HomeScreen.routeName: (context) => const HomeScreen(),
        ChatRoomScreen.routeName: (context) => const ChatRoomScreen(),
        ProfileScreen.routeName: (context) => const ProfileScreen(),
        SignInScreen.routeName: (context) => const SignInScreen(),
        SignUpScreen.routeName: (context) => const SignUpScreen(),
        AiChatScreen.routeName: (context) => const AiChatScreen(),
        ChatListScreen.routeName: (context) => const ChatListScreen(),
      },
    );
  }
}

