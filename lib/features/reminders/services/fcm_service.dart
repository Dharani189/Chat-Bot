import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'notification_service.dart';

class FcmService {
  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;

  Future<void> init() async {
    // Request permissions for iOS and web
    await _firebaseMessaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    // Get the token and save it to Firestore
    await _saveTokenToDatabase();

    // Listen for token refreshes
    _firebaseMessaging.onTokenRefresh.listen((token) {
      _saveTokenToDatabase(token: token);
    });

    // Handle foreground messages
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      if (kDebugMode) {
        print('Got a message whilst in the foreground!');
        print('Message data: ${message.data}');
      }

      if (message.notification != null) {
        if (kDebugMode) {
          print('Message also contained a notification: ${message.notification}');
        }
        // Show a local notification while in foreground
        final title = message.notification?.title ?? 'Notification';
        final body = message.notification?.body;
        final id = DateTime.now().millisecondsSinceEpoch % 100000;
        NotificationService.instance.showNow(id: id, title: title, body: body);
      }
    });
  }

  Future<void> _saveTokenToDatabase({String? token}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final tokenToSave = token ?? await _firebaseMessaging.getToken();
    if (tokenToSave == null) return;

    await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .set({'fcmToken': tokenToSave}, SetOptions(merge: true));
  }
}
