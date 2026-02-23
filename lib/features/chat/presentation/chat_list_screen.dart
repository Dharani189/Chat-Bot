
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/auth_providers.dart';
import 'chat_providers.dart';
import 'chat_room_screen.dart';
import '../../profile/presentation/profile_screen.dart';

class ChatListScreen extends ConsumerWidget {
  static const routeName = '/chats';
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chatsAsyncValue = ref.watch(chatsStreamProvider);
    final currentUserId = ref.watch(authStateChangesProvider).value?.uid;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chats'),
        actions: [
          IconButton(
            icon: const Icon(Icons.person),
            onPressed: () =>
                Navigator.of(context).pushNamed(ProfileScreen.routeName),
          )
        ],
      ),
      body: chatsAsyncValue.when(
        data: (chats) {
          if (chats.isEmpty) {
            return const Center(
              child: Text('No chats yet. Start a new conversation!'),
            );
          }
          return ListView.separated(
            itemCount: chats.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final chat = chats[index];
              // Determine the other participant's ID
              final otherParticipantId = chat.participants
                  .firstWhere((id) => id != currentUserId, orElse: () => '');

              // Get other participant's details from the chat document
              final chatName =
                  chat.participantNames[otherParticipantId] ?? 'Unknown User';
              final photoUrl = chat.participantPhotoUrls[otherParticipantId];

              return ListTile(
                leading: CircleAvatar(
                  backgroundImage:
                      photoUrl != null ? NetworkImage(photoUrl) : null,
                  child: photoUrl == null ? const Icon(Icons.person) : null,
                ),
                title: Text(chatName),
                subtitle: Text(
                  chat.lastMessage,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.of(context).pushNamed(
                  ChatRoomScreen.routeName,
                  arguments: ChatRoomArgs(chatId: chat.id, chatName: chatName),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Text('Error loading chats: $error'),
        ),
      ),
      // No FAB here; AI chat is available as the front page now.
    );
  }
}

