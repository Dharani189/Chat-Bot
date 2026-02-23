import 'package:flutter/material.dart';
import '../../features/auth/presentation/auth_gate.dart';
import '../../features/auth/presentation/sign_in_screen.dart';
import '../../features/auth/presentation/sign_up_screen.dart';
import '../../features/chat/presentation/chat_list_screen.dart';
import '../../features/chat/presentation/chat_room_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/ai_chat/presentation/ai_chat_screen.dart';
import '../../features/reminders/presentation/reminders_screen.dart';

class AppRouter {
  static const String initialRoute = '/';

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case '/':
        return MaterialPageRoute(builder: (_) => const AuthGate());
      case SignInScreen.routeName:
        return MaterialPageRoute(builder: (_) => const SignInScreen());
      case SignUpScreen.routeName:
        return MaterialPageRoute(builder: (_) => const SignUpScreen());
      case ChatListScreen.routeName:
        return MaterialPageRoute(builder: (_) => const ChatListScreen());
      case ChatRoomScreen.routeName:
        final args = settings.arguments as ChatRoomArgs?;
        return MaterialPageRoute(builder: (_) => ChatRoomScreen(args: args));
      case AiChatScreen.routeName:
        return MaterialPageRoute(builder: (_) => const AiChatScreen());
      case RemindersScreen.routeName:
        return MaterialPageRoute(builder: (_) => const RemindersScreen());
      case ProfileScreen.routeName:
        return MaterialPageRoute(builder: (_) => const ProfileScreen());
      default:
        return MaterialPageRoute(
          builder: (_) => Scaffold(
            body: Center(child: Text('No route defined for ${settings.name}')),
          ),
        );
    }
  }
}
