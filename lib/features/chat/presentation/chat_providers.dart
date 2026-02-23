
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/chat_repository.dart';
import '../domain/chat.dart';

final firestoreProvider = Provider<FirebaseFirestore>((ref) {
  return FirebaseFirestore.instance;
});

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final firestore = ref.watch(firestoreProvider);
  return ChatRepository(firestore);
});

final chatsStreamProvider = StreamProvider.autoDispose<List<Chat>>((ref) {
  final chatRepository = ref.watch(chatRepositoryProvider);
  final userId = ref.watch(authStateChangesProvider).value?.uid;

  if (userId == null) {
    return Stream.value([]);
  }

  return chatRepository.getChatsStream(userId);
});

class ChatsScreen extends ConsumerWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chatsAsync = ref.watch(chatsStreamProvider);
    final currentUserId = ref.watch(authStateChangesProvider).value?.uid;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chats'),
      ),
      body: chatsAsync.when(
        data: (chats) => ListView.builder(
          itemCount: chats.length,
          itemBuilder: (context, index) {
            final chat = chats[index];
            final otherParticipantId = chat.participants
                .firstWhere((id) => id != currentUserId, orElse: () => '');
            final chatName =
                chat.participantNames[otherParticipantId] ?? 'Unknown User';
            return ListTile(
              title: Text(chatName),
              subtitle: Text(chat.lastMessage),
              onTap: () {
                // Navigate to chat detail screen
              },
            );
          },
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text('Error: $error')),
      ),
    );
  }
}
