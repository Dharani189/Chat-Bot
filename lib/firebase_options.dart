import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    return const FirebaseOptions(
      apiKey: 'AIzaSyAyhJl-bvnjHiWQac0M52whjBgY2zyawxA',
      appId: '1:655350336703:android:2076a100dfacf6f88aca0a',
      messagingSenderId: '655350336703',
      projectId: 'chat-app-ef9a0',
      storageBucket: 'chat-app-ef9a0.firebasestorage.app',
      authDomain: 'chat-app-ef9a0.firebaseapp.com',
    );
  }
}
