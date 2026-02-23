# chat_app

Real-time chat application scaffold built with Flutter + Riverpod, ready for Firebase (Auth, Firestore, Storage, FCM).

## Features (Planned)
- Email/password authentication
- 1:1 and group chats (Firestore streams)
- Media sharing (images, voice) via Firebase Storage
- User profiles (display name, photo, status)
- Push notifications (FCM)
- Presence, typing indicators, last seen
- Modern UI with light/dark themes

## Project Structure
- `lib/app.dart` — App boot, theme, router
- `lib/core/` — Theme + router
- `lib/features/auth/` — Auth UI
- `lib/features/chat/` — Chat list + room UI
- `lib/features/profile/` — Profile UI
- `lib/common/widgets/` — Reusable widgets

## Getting Started
1. Ensure Flutter is installed and on a recent stable channel.
2. Get packages:
   ```bash
   flutter pub get
   ```
3. Run on a simulator/emulator or device:
   ```bash
   flutter run
   ```
   At this stage, the app compiles with placeholder UI and no Firebase calls yet.

## Firebase Setup
This project uses Firebase. Follow these steps to configure:

1. Create a Firebase project at https://console.firebase.google.com
2. Add your apps (Android, iOS, Web) to the Firebase project.
3. Install the FlutterFire CLI (once):
   ```bash
   dart pub global activate flutterfire_cli
   ```
4. Configure Firebase for this project (run in project root):
   ```bash
   flutterfire configure
   ```
   This will generate `lib/firebase_options.dart` with `DefaultFirebaseOptions`.
5. Android: Ensure `android/app/google-services.json` exists.
6. iOS: Ensure `ios/Runner/GoogleService-Info.plist` exists.
7. Web: The CLI will update `web/index.html` and inject web options.

## Initialize Firebase
After running FlutterFire, update `lib/main.dart` to initialize Firebase:
```dart
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const ProviderScope(child: ChatApp()));
}
```

## Next Steps
- Replace `AuthGate` placeholder with `FirebaseAuth.instance.authStateChanges()`.
- Implement repositories/services for Auth, Chat, Storage using Riverpod providers.
- Add FCM setup (request permissions on iOS, handle foreground/background messages).
- Implement presence and typing indicators (Firestore/Realtime DB).
- Harden UI and add tests.
