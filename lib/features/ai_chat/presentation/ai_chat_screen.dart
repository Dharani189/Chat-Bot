import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../ai_chat/data/ai_chat_repository.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../features/ai_chat/data/ai_chat_store.dart';
import '../../../features/auth/presentation/auth_providers.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../../../features/reminders/data/reminder_repository.dart';
import '../../../features/reminders/data/reminder_model.dart';
import '../../../features/reminders/services/notification_service.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/foundation.dart';

final aiChatRepositoryProvider = Provider<AiChatRepository>((ref) {
  return AiChatRepository();
});

final aiChatStoreProvider = Provider<AiChatStore>((ref) {
  return AiChatStore(FirebaseFirestore.instance);
});

// Stream all sessions for a user
final aiChatSessionsProvider =
    StreamProvider.family<List<AiChatSessionDto>, String>((ref, userId) {
  final store = ref.watch(aiChatStoreProvider);
  return store.streamSessions(userId);
});

// Stream messages for the selected session id (requires a non-null sessionId)
final aiChatSessionMessagesProvider =
    StreamProvider.family<List<AiChatMessageDto>, ({String userId, String sessionId})>(
        (ref, args) {
  final store = ref.watch(aiChatStoreProvider);
  return store.streamMessages(args.userId, args.sessionId);
});

class AiChatScreen extends ConsumerStatefulWidget {
  static const routeName = '/ai-chat';
  const AiChatScreen({super.key});

  @override
  ConsumerState<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends ConsumerState<AiChatScreen> {
  final _inputController = TextEditingController();
  final _messages = <_ChatMessage>[];
  late ChatSession _session;
  StreamSubscription<String>? _streamSub;
  bool _sending = false;

  // Voice: Speech-to-Text
  final SpeechToText _speech = SpeechToText();
  bool _listening = false;
  double _inputLevel = 0.0; // For simple glow intensity

  // Voice: Text-to-Speech
  final FlutterTts _tts = FlutterTts();

  // Session management state
  String? _lastSeedUserId;
  String? _lastSeedSessionId;
  bool _seededFromHistory = false;
  String? _currentSessionId; // Can be null for a new, unsaved session
  bool _isNewUnsavedSession = false;
  // If navigated with a specific sessionId argument, capture and select it once
  String? _desiredSessionIdFromRoute;
  bool _checkedRouteArgsOnce = false;

  @override
  void initState() {
    super.initState();
    // Session will be created once we know the user and have history.
    // Configure TTS sensible defaults
    () async {
      try {
        await _tts.setLanguage('en-US');
        await _tts.setSpeechRate(0.5);
        await _tts.setVolume(1.0);
        await _tts.setPitch(1.0);
      } catch (_) {
        // ignore configuration errors; defaults will be used
      }
    }();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _streamSub?.cancel();
    // Stop any ongoing TTS
    unawaited(_tts.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Read route argument (only once per widget lifecycle)
    if (!_checkedRouteArgsOnce) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is String && args.trim().isNotEmpty) {
        _desiredSessionIdFromRoute = args.trim();
      }
      _checkedRouteArgsOnce = true;
    }
    final authAsync = ref.watch(authStateChangesProvider);
    final user = authAsync.asData?.value;

    // Not signed in -> ask to sign in
    if (user == null) {
      return const Scaffold(
        body: Center(child: Text('Please sign in to use the AI Assistant.')),
      );
    }

    // Watch sessions list
    final sessionsAsync = ref.watch(aiChatSessionsProvider(user.uid));

    // Ensure we always have a chat session per-user even if history hasn't loaded yet
    if (_lastSeedUserId != user.uid) {
      final repo = ref.read(aiChatRepositoryProvider);
      _session = repo.createSessionWithHistory(const []);
      _lastSeedUserId = user.uid;
      _seededFromHistory = false;
      _messages.clear();
      _currentSessionId = null;
      _lastSeedSessionId = null;
      _isNewUnsavedSession = true; // Start with a new, unsaved session
    }

    // Handle sessions stream: select first session if none selected; create if empty
    sessionsAsync.whenData((sessions) {
      // If a route specified a desired session, prefer that when available
      if (_desiredSessionIdFromRoute != null &&
          sessions.any((s) => s.id == _desiredSessionIdFromRoute)) {
        final id = _desiredSessionIdFromRoute!;
        _desiredSessionIdFromRoute = null; // consume one-time arg
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _isNewUnsavedSession = false;
            _selectSessionInternal(user.uid, id);
          });
        });
        return;
      }

      if (_isNewUnsavedSession) {
        // Do nothing, we are already in a new unsaved session state.
      } else if (_currentSessionId != null && sessions.any((s) => s.id == _currentSessionId)) {
        // keep current selection
      } else if (sessions.isNotEmpty) {
        // if nothing selected, fall back to the most recent existing session
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _selectSessionInternal(user.uid, sessions.first.id);
          });
        });
      } else {
        // no sessions exist (e.g., after deleting all) -> go to new session state
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _newSession(user.uid);
        });
      }
    });

    final isWide = MediaQuery.of(context).size.width >= 600;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Assistant'),
      ),
      body: isWide
          ? Row(
              children: [
                // Sidebar sessions list (wide screens only)
                SizedBox(
                  width: 280,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Text('Your Chats', style: Theme.of(context).textTheme.titleMedium),
                      ),
                      Expanded(
                        child: sessionsAsync.when(
                          data: (sessions) {
                            return ListView.builder(
                              itemCount: sessions.length,
                              itemBuilder: (context, index) {
                                final s = sessions[index];
                                final selected = s.id == _currentSessionId;
                                return ListTile(
                                  selected: selected,
                                  title: Text(
                                    s.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    _relativeTime(s.updatedAt.toDate()),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                  onTap: () => _switchSession(user.uid, s.id),
                                  trailing: PopupMenuButton<String>(
                                    onSelected: (value) {
                                      switch (value) {
                                        case 'rename':
                                          _renameSessionDialog(user.uid, s.id, s.title);
                                          break;
                                        case 'clear':
                                          _clearSession(user.uid, s.id);
                                          break;
                                        case 'delete':
                                          _deleteSession(user.uid, s.id);
                                          break;
                                      }
                                    },
                                    itemBuilder: (context) => const [
                                      PopupMenuItem(value: 'rename', child: Text('Rename')),
                                      PopupMenuItem(value: 'clear', child: Text('Clear messages')),
                                      PopupMenuItem(value: 'delete', child: Text('Delete chat')),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                          loading: () => const Center(child: CircularProgressIndicator()),
                          error: (e, _) => Center(child: Text('Failed to load sessions: $e')),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: OutlinedButton.icon(
                          onPressed: () => _newSession(user.uid),
                          icon: const Icon(Icons.add),
                          label: const Text('New chat'),
                        ),
                      ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                // Chat area
                Expanded(child: _buildChatArea(context, user.uid)),
              ],
            )
          : _buildChatArea(context, user.uid),
    );
  }

  Widget _buildChatArea(BuildContext context, String userId) {
    final sessionId = _currentSessionId;
    // If we are in a new, unsaved session (no sessionId yet), render the chat UI
    // instead of showing a loading spinner. This avoids getting stuck on a spinner
    // right after login or when creating a brand new chat.
    if (sessionId == null && _isNewUnsavedSession) {
      return Column(
        children: [
          Expanded(child: _buildMessagesList(context)),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(userId),
                      decoration: const InputDecoration(
                        hintText: 'Ask me anything... (Gemini)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildMicButton(),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _sending ? null : () => _send(userId),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    } else if (sessionId == null) {
      // Not a new unsaved session but no session id selected yet -> temporary loading
      return const Center(child: CircularProgressIndicator());
    }

    final messagesAsync = ref.watch(
        aiChatSessionMessagesProvider((userId: userId, sessionId: sessionId)));

    // When messages for the selected session arrive, seed the local UI and model once
    messagesAsync.whenData((items) {
      if (!_seededFromHistory || _lastSeedSessionId != sessionId) {
        final repo = ref.read(aiChatRepositoryProvider);
        final historyContent = <Content>[];
        final local = <_ChatMessage>[];
        for (final m in items) {
          historyContent.add(Content.text(m.text));
          local.add(_ChatMessage(
            role: m.role == 'user' ? MessageRole.user : MessageRole.model,
            text: m.text,
          ));
        }
        _session = repo.createSessionWithHistory(historyContent);

        final hasGenerating = _messages.any((m) => m.isGenerating);
        setState(() {
          if (!hasGenerating) {
            _messages
              ..clear()
              ..addAll(local);
          }
          _seededFromHistory = true;
          _lastSeedSessionId = sessionId;
        });
      }
    });

    return Column(
      children: [
        Expanded(
          child: _isNewUnsavedSession
              ? _buildMessagesList(context)
              : messagesAsync.when(
                  data: (_) => _buildMessagesList(context),
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Text(
                          'Failed to load history (you can still chat):\n$e',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Expanded(child: _buildMessagesList(context)),
                    ],
                  ),
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _inputController,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(userId),
                    decoration: const InputDecoration(
                      hintText: 'Ask me anything... (Gemini)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _buildMicButton(),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: _sending ? null : () => _send(userId),
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMessagesList(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final m = _messages[index];
        final isUser = m.role == MessageRole.user;
        return Align(
          alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(12),
            constraints: const BoxConstraints(maxWidth: 720),
            decoration: BoxDecoration(
              color: isUser
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: isUser
                ? Text(m.text)
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: m.isGenerating
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  _ShimmerText('Generating…')
                                ],
                              )
                            : Text(m.text),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Read aloud',
                        icon: const Icon(Icons.volume_up),
                        onPressed: () => _speak(m.text),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Future<void> _send(String userId) async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _sending) return;

    // If currently listening, stop before sending
    if (_listening) {
      try {
        await _speech.stop();
      } catch (_) {}
      setState(() {
        _listening = false;
        _inputLevel = 0.0;
      });
    }

    final store = ref.read(aiChatStoreProvider);
    String sessionId;
    // Capture the state BEFORE we mutate it, so we can decide which
    // model session to use for streaming the first response.
    final wasNewUnsaved = _isNewUnsavedSession;

    if (_isNewUnsavedSession) {
      // This is the first message in a new chat. Create the session now.
      final newId = await store.createSession(userId, title: _deriveTitle(text));
      if (!mounted) return;
      setState(() {
        _currentSessionId = newId;
        _isNewUnsavedSession = false;
      });
      sessionId = newId;
    } else {
      sessionId = _currentSessionId!;
    }

    setState(() {
      _messages.add(_ChatMessage(role: MessageRole.user, text: text));
      _inputController.clear();
      _sending = true;
    });

    final repo = ref.read(aiChatRepositoryProvider);
    // Save user message to Firestore
    unawaited(store.addUserMessage(userId, sessionId, text));

    // Intercept reminder-like messages and schedule notification instead of calling Gemini
    final reminderRepo = ReminderRepository();
    final parsed = reminderRepo.parseFromText(text);
    final lower = text.toLowerCase();
    final isReminderIntent = lower.contains('remind me') || lower.contains('set a reminder');
    if (parsed != null) {
      final reminder = Reminder(title: parsed.title, scheduledAt: parsed.when);
      await reminderRepo.add(reminder);
      if (!kIsWeb) {
        await NotificationService.instance.scheduleNotification(
          id: reminder.id.hashCode,
          title: reminder.title,
          when: reminder.scheduledAt,
        );
      }
      final confirm =
          'Reminder set: "${reminder.title}" at ${reminder.scheduledAt.toLocal()}';
      setState(() {
        _messages.add(_ChatMessage(role: MessageRole.model, text: confirm));
        _sending = false;
      });
      unawaited(store.addModelMessage(userId, sessionId, confirm));
      if (kIsWeb && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Notifications are not supported on web. Test on Android/iOS.')),
        );
      }
      return; // Do not call Gemini
    } else if (isReminderIntent) {
      // Ask user to manually pick date/time
      final manual = await _createReminderManually(initialTitle: _guessReminderTitle(text));
      if (manual != null) {
        await reminderRepo.add(manual);
        if (!kIsWeb) {
          await NotificationService.instance.scheduleNotification(
            id: manual.id.hashCode,
            title: manual.title,
            when: manual.scheduledAt,
          );
        }
        final confirm = 'Reminder set: "${manual.title}" at ${manual.scheduledAt.toLocal()}';
        if (mounted) {
          setState(() {
            _messages.add(_ChatMessage(role: MessageRole.model, text: confirm));
            _sending = false;
          });
          unawaited(store.addModelMessage(userId, sessionId, confirm));
          if (kIsWeb) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Notifications are not supported on web. Test on Android/iOS.')),
            );
          }
        }
        return; // handled as reminder
      }
      // If user cancelled the picker, fall through to normal chat
    }

    // Add model placeholder immediately on the left
    final aiMsg = _ChatMessage(role: MessageRole.model, text: 'Generating…', isGenerating: true);
    final aiId = aiMsg.id;
    setState(() => _messages.add(aiMsg));

    try {
      // For the very first message of a brand-new chat, start a fresh
      // model session regardless of the current mutated state.
      final chatSession = wasNewUnsaved ? repo.createSession() : _session;

  _streamSub = repo.sendMessageStream(chatSession, text).listen((chunk) {
        setState(() {
          final idx = _messages.indexWhere((m) => m.id == aiId);
          if (idx == -1) return; // message list changed (e.g., session switch)
          final current = _messages[idx];
          if (current.isGenerating) {
            _messages[idx] = current.copyWith(text: chunk, isGenerating: false);
          } else {
            _messages[idx] = current.copyWith(text: current.text + chunk);
          }
        });
      }, onError: (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('AI error: $e')),
        );
      }, onDone: () {
        setState(() => _sending = false);
        // Persist the final AI message
        final aiIdx = _messages.indexWhere((m) => m.id == aiId);
        final reply = aiIdx != -1 ? _messages[aiIdx].text : '';
        if (reply.isNotEmpty) {
          unawaited(store.addModelMessage(userId, sessionId, reply));
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('AI error: $e')),
        );
      }
      setState(() => _sending = false);
    }
  }

  void _switchSession(String userId, String sessionId) {
    if (_currentSessionId == sessionId) return;
    setState(() {
      _selectSessionInternal(userId, sessionId);
    });
  }

  void _selectSessionInternal(String userId, String sessionId) {
    _streamSub?.cancel();
    _streamSub = null;
    _currentSessionId = sessionId;
    _seededFromHistory = false;
    _lastSeedSessionId = null;
    _messages.clear();
    // Create a fresh model chat for this session; the actual history is added when stream arrives
    final repo = ref.read(aiChatRepositoryProvider);
    _session = repo.createSessionWithHistory(const []);
  }

  Future<void> _newSession(String userId) async {
    await _streamSub?.cancel();
    setState(() {
      _messages.clear();
      _currentSessionId = null;
      _lastSeedSessionId = null;
      _seededFromHistory = false;
      _sending = false;
      _isNewUnsavedSession = true;
      final repo = ref.read(aiChatRepositoryProvider);
      _session = repo.createSessionWithHistory(const []);
    });
  }


  Future<void> _renameSessionDialog(String userId, String sessionId, String currentTitle) async {
    final controller = TextEditingController(text: currentTitle);
    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Rename chat'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Title'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, controller.text),
                child: const Text('Save')),
          ],
        );
      },
    );

    if (result != null) {
      final store = ref.read(aiChatStoreProvider);
      await store.renameSession(userId, sessionId, result);
    }
  }

  Future<void> _deleteSession(String userId, String sessionId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete chat?'),
        content: const Text('This will remove the chat and its messages permanently.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      final store = ref.read(aiChatStoreProvider);
      await store.deleteSession(userId, sessionId);
      if (!mounted) return;
      // Let the sessions stream pick next session; clear current selection if deleted
      if (_currentSessionId == sessionId) {
        setState(() {
          _currentSessionId = null;
          _messages.clear();
          _seededFromHistory = false;
          _lastSeedSessionId = null;
        });
      }
    }
  }

  Future<void> _clearSession(String userId, String sessionId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear messages?'),
        content: const Text('This will remove all messages in this chat.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true), child: const Text('Clear')),
        ],
      ),
    );
    if (ok == true) {
      final store = ref.read(aiChatStoreProvider);
      await store.clearSession(userId, sessionId);
      if (!mounted) return;
      setState(() {
        _messages.clear();
        _seededFromHistory = false;
        _lastSeedSessionId = null;
      });
    }
  }

  String _deriveTitle(String firstMessage) {
    // Simple title derivation logic
    if (firstMessage.length > 30) {
      return '${firstMessage.substring(0, 30)}...';
    }
    return firstMessage;
  }

  String _relativeTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  // ===== Voice helpers =====
  Widget _buildMicButton() {
    final glow = _listening ? (10.0 + (_inputLevel.clamp(0.0, 10.0) * 1.2)) : 0.0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: _listening
            ? [
                BoxShadow(
                  color: Theme.of(context).colorScheme.primary.withOpacity(0.5),
                  blurRadius: glow,
                  spreadRadius: glow / 2,
                )
              ]
            : const [],
      ),
      child: IconButton(
        tooltip: _listening ? 'Stop listening' : 'Start voice input',
        icon: Icon(_listening ? Icons.mic : Icons.mic_none),
        color: _listening ? Theme.of(context).colorScheme.primary : null,
        onPressed: _toggleListening,
      ),
    );
  }

  Future<void> _toggleListening() async {
    if (_listening) {
      await _stopListening();
    } else {
      await _startListening();
    }
  }

  Future<void> _startListening() async {
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            setState(() {
              _listening = false;
              _inputLevel = 0.0;
            });
          }
        },
        onError: (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Speech error: ${e.errorMsg}')),
          );
          setState(() {
            _listening = false;
            _inputLevel = 0.0;
          });
        },
      );
      if (!available) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Speech recognition not available')),
        );
        return;
      }

      setState(() {
        _listening = true;
        _inputLevel = 0.0;
      });

      await _speech.listen(
        listenMode: ListenMode.dictation,
        onResult: (result) {
          final words = result.recognizedWords;
          if (words.isNotEmpty) {
            _inputController.text = words;
            _inputController.selection = TextSelection.fromPosition(
              TextPosition(offset: _inputController.text.length),
            );
          }
        },
        onSoundLevelChange: (level) {
          setState(() => _inputLevel = level);
        },
        cancelOnError: true,
        partialResults: true,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to start listening: $e')),
      );
      setState(() {
        _listening = false;
        _inputLevel = 0.0;
      });
    }
  }

  Future<void> _stopListening() async {
    try {
      await _speech.stop();
    } catch (_) {}
    setState(() {
      _listening = false;
      _inputLevel = 0.0;
    });
  }

  Future<void> _speak(String text) async {
    if (text.trim().isEmpty) return;
    try {
      await _tts.stop(); // interrupt any ongoing speech
      await _tts.speak(text);
    } catch (_) {
      // ignore
    }
  }

  // ===== Reminder helpers =====
  Future<Reminder?> _createReminderManually({String? initialTitle}) async {
    String title = initialTitle?.trim() ?? '';
    DateTime when = DateTime.now().add(const Duration(minutes: 5));
    final titleController = TextEditingController(text: title);

    final result = await showDialog<Reminder>(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setStateDialog) {
          return AlertDialog(
            title: const Text('Create reminder'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'When: ${when.toLocal()}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: when,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (date == null) return;
                          final time = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.fromDateTime(when),
                          );
                          if (time == null) return;
                          setStateDialog(() {
                            when = DateTime(date.year, date.month, date.day, time.hour, time.minute);
                          });
                        },
                        child: const Text('Pick time'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              FilledButton(
                onPressed: () {
                  final t = titleController.text.trim();
                  if (t.isEmpty) return;
                  Navigator.pop(context, Reminder(title: t, scheduledAt: when));
                },
                child: const Text('Save'),
              ),
            ],
          );
        });
      },
    );

    return result;
  }

  String _guessReminderTitle(String input) {
    final text = input.toLowerCase();
    int start = -1;
    final a = text.indexOf('remind me to');
    final b = text.indexOf('set a reminder to');
    if (a != -1) start = a + 'remind me to'.length;
    if (b != -1) start = b + 'set a reminder to'.length;
    if (start == -1) return '';
    return input.substring(start).trim();
  }

  // Lightweight shimmer text without extra packages
  // Uses an animated gradient mask that sweeps horizontally
}

class _ShimmerText extends StatefulWidget {
  final String text;
  const _ShimmerText(this.text);

  @override
  State<_ShimmerText> createState() => _ShimmerTextState();
}

class _ShimmerTextState extends State<_ShimmerText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = Theme.of(context).colorScheme.onSurface.withOpacity(0.35);
    final highlight = Theme.of(context).colorScheme.onSurface.withOpacity(0.85);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        // Shift from -1.0 to 2.0 to fully sweep across text bounds
        final t = _ctrl.value * 3 - 1;
        return ShaderMask(
          shaderCallback: (bounds) {
            final width = bounds.width;
            final gradient = LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                baseColor,
                baseColor,
                highlight,
                baseColor,
                baseColor,
              ],
              stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
            );
            final shift = t * width; // slide across
            // Create a wider rect and shift it left-right to simulate shimmer sweep
            final rect = Rect.fromLTWH(-shift, 0, width * 3, bounds.height);
            return gradient.createShader(rect);
          },
          blendMode: BlendMode.srcIn,
          child: Text(widget.text,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontStyle: FontStyle.italic)),
        );
      },
    );
  }
}

enum MessageRole { user, model }

class _ChatMessage {
  final String id;
  final MessageRole role;
  final String text;
  final bool isGenerating;
  _ChatMessage({String? id, required this.role, required this.text, this.isGenerating = false})
      : id = id ?? const Uuid().v4();

  _ChatMessage copyWith({String? id, MessageRole? role, String? text, bool? isGenerating}) =>
      _ChatMessage(
        id: id ?? this.id,
        role: role ?? this.role,
        text: text ?? this.text,
        isGenerating: isGenerating ?? this.isGenerating,
      );
}
