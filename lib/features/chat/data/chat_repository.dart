import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/chat.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(FirebaseFirestore.instance);
});

class ChatRepository {
  final FirebaseFirestore _firestore;

  ChatRepository(this._firestore);

  Stream<List<Chat>> getChatsStream(String userId) {
    return _firestore
        .collection('chats')
        .where('participants', arrayContains: userId)
        .orderBy('lastMessageTimestamp', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) => Chat.fromFirestore(doc)).toList();
    });
  }

  /// Starts or retrieves a 1:1 chat by recipient email.
  /// Returns a map with keys: 'chatId' and 'chatName' (recipient display name).
  Future<Map<String, String>> startChatWithEmail({
    required String currentUserId,
    required String recipientEmail,
  }) async {
    // 1) Look up recipient user by email
    final usersQuery = await _firestore
        .collection('users')
        .where('email', isEqualTo: recipientEmail)
        .limit(1)
        .get();

    if (usersQuery.docs.isEmpty) {
      throw Exception('No user found with that email.');
    }

    final recipientDoc = usersQuery.docs.first;
    final recipientId = recipientDoc.id;
    final recipientName = (recipientDoc.data()['displayName'] ??
            recipientDoc.data()['name'] ??
            recipientDoc.data()['username'] ??
            recipientDoc.data()['email'] ??
            'User')
        .toString();
    final recipientPhotoUrl = recipientDoc.data()['photoUrl'];

    if (recipientId == currentUserId) {
      throw Exception('You cannot start a chat with yourself.');
    }

    // 2) Try to find an existing chat between the two users
    final existing = await _firestore
        .collection('chats')
        .where('participants', arrayContains: currentUserId)
        .get();

    for (final doc in existing.docs) {
      final parts = List<String>.from(doc.data()['participants'] ?? []);
      if (parts.length == 2 && parts.contains(recipientId)) {
        return {
          'chatId': doc.id,
          'chatName': recipientName,
        };
      }
    }

    // 3) Create a new chat document
    final now = FieldValue.serverTimestamp();
    final chatRef = await _firestore.collection('chats').add({
      'participants': [currentUserId, recipientId],
      'participantNames': {
        currentUserId: 'You',
        recipientId: recipientName,
      },
      'participantPhotoUrls': {
        if (recipientPhotoUrl != null) recipientId: recipientPhotoUrl,
      },
      'lastMessage': '',
      'lastMessageTimestamp': now,
      'lastMessageSenderId': '',
    });

    return {
      'chatId': chatRef.id,
      'chatName': recipientName,
    };
  }
}
