import 'package:cloud_firestore/cloud_firestore.dart';

class AiChatMessageDto {
  final String role; // 'user' or 'model'
  final String text;
  final Timestamp createdAt;

  AiChatMessageDto({required this.role, required this.text, required this.createdAt});

  Map<String, dynamic> toJson() => {
        'role': role,
        'text': text,
        'createdAt': createdAt,
      };

  static AiChatMessageDto fromJson(Map<String, dynamic> json) => AiChatMessageDto(
        role: json['role'] as String? ?? 'model',
        text: json['text'] as String? ?? '',
        createdAt: json['createdAt'] as Timestamp? ?? Timestamp.now(),
      );
}

class AiChatSessionDto {
  final String id;
  final String title;
  final Timestamp createdAt;
  final Timestamp updatedAt;

  AiChatSessionDto({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  static AiChatSessionDto fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return AiChatSessionDto(
      id: doc.id,
      title: (data['title'] as String?)?.trim().isNotEmpty == true
          ? data['title'] as String
          : 'New Chat',
      createdAt: (data['createdAt'] as Timestamp?) ?? Timestamp.now(),
      updatedAt: (data['updatedAt'] as Timestamp?) ?? Timestamp.now(),
    );
  }
}

class AiChatStore {
  AiChatStore(this._firestore);
  final FirebaseFirestore _firestore;

  // Collections
  CollectionReference<Map<String, dynamic>> _sessionsCol(String userId) => _firestore
      .collection('ai_chats')
      .doc(userId)
      .collection('sessions');

  CollectionReference<Map<String, dynamic>> _messagesCol(
    String userId,
    String sessionId,
  ) => _sessionsCol(userId).doc(sessionId).collection('messages');

  // Sessions API
  Stream<List<AiChatSessionDto>> streamSessions(String userId) {
    return _sessionsCol(userId)
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map((d) => AiChatSessionDto.fromDoc(d)).toList());
  }

  Future<String> createSession(String userId, {String? title}) async {
    final now = FieldValue.serverTimestamp();
    final doc = await _sessionsCol(userId).add({
      'title': (title ?? 'New Chat').trim(),
      'createdAt': now,
      'updatedAt': now,
    });
    return doc.id;
  }

  Future<void> renameSession(String userId, String sessionId, String title) async {
    await _sessionsCol(userId).doc(sessionId).update({
      'title': title.trim().isEmpty ? 'New Chat' : title.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteSession(String userId, String sessionId) async {
    // Delete all messages then the session document
    final batch = _firestore.batch();
    final msgs = await _messagesCol(userId, sessionId).get();
    for (final d in msgs.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_sessionsCol(userId).doc(sessionId));
    await batch.commit();
  }

  // Messages API (per-session)
  Stream<List<AiChatMessageDto>> streamMessages(String userId, String sessionId) {
    return _messagesCol(userId, sessionId)
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snap) => snap.docs.map((d) => AiChatMessageDto.fromJson(d.data())).toList());
  }

  Future<void> addUserMessage(String userId, String sessionId, String text) async {
    final now = FieldValue.serverTimestamp();
    await _messagesCol(userId, sessionId).add({
      'role': 'user',
      'text': text,
      'createdAt': now,
    });
    // Update session updatedAt and possibly title (use first user message as title if default)
    final sessionRef = _sessionsCol(userId).doc(sessionId);
    final snap = await sessionRef.get();
    final data = snap.data() ?? {};
    final currentTitle = (data['title'] as String?) ?? '';
    final isDefault = currentTitle.trim().isEmpty || currentTitle.trim() == 'New Chat';
    final newTitle = isDefault ? _deriveTitle(text) : currentTitle;
    await sessionRef.update({
      'title': newTitle,
      'updatedAt': now,
    });
  }

  Future<void> addModelMessage(String userId, String sessionId, String text) async {
    final now = FieldValue.serverTimestamp();
    await _messagesCol(userId, sessionId).add({
      'role': 'model',
      'text': text,
      'createdAt': now,
    });
    await _sessionsCol(userId).doc(sessionId).update({'updatedAt': now});
  }

  Future<void> clearSession(String userId, String sessionId) async {
    final batch = _firestore.batch();
    final q = await _messagesCol(userId, sessionId).get();
    for (final doc in q.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
    await _sessionsCol(userId).doc(sessionId).update({'updatedAt': FieldValue.serverTimestamp()});
  }

  String _deriveTitle(String text) {
    final t = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    return t.length <= 30 ? t : '${t.substring(0, 30)}…';
  }
}
