import 'dart:async';
import 'package:google_generative_ai/google_generative_ai.dart';

/// ✅ AI Chat Repository with chat memory, fallback models, and streaming support.
class AiChatRepository {
  AiChatRepository()
      : _apiKey = const String.fromEnvironment(
          'GEMINI_API_KEY',
          // ⚠️ For production, pass this with --dart-define and not hardcoded.
          defaultValue: 'AIzaSyAfOUTJZwqZrnwknhdB9QItlXpca1EiZuA',
        ),
        _modelOverride = const String.fromEnvironment('GEMINI_MODEL');

  final String _apiKey;
  final String _modelOverride;

  /// Stores conversation history for context-aware chat.
  final List<Content> _history = [];

  /// ✅ Build a generative model with fallbacks and safety settings.
  GenerativeModel _buildModel({String? model}) {
    if (_apiKey.isEmpty) {
      throw StateError(
        '❌ GEMINI_API_KEY is missing. Run the app with:\n'
        '--dart-define=GEMINI_API_KEY=YOUR_KEY',
      );
    }

    final modelName =
        model ?? (_modelOverride.isNotEmpty ? _modelOverride : 'gemini-2.5-flash');

    return GenerativeModel(
      model: modelName,
      apiKey: _apiKey,
      generationConfig: GenerationConfig(
        temperature: 0.7,
        maxOutputTokens: 2048,
      ),
      safetySettings: [
        SafetySetting(HarmCategory.harassment, HarmBlockThreshold.none),
        SafetySetting(HarmCategory.hateSpeech, HarmBlockThreshold.none),
        SafetySetting(HarmCategory.sexuallyExplicit, HarmBlockThreshold.none),
        SafetySetting(HarmCategory.dangerousContent, HarmBlockThreshold.none),
      ],
    );
  }

  /// ✅ Create a new chat session (with optional "system-like" instruction).
  ChatSession createSession({String? systemInstruction}) {
    _history.clear(); // Reset memory for a fresh chat

    if (systemInstruction != null && systemInstruction.trim().isNotEmpty) {
      _history.add(Content.text("System instruction: $systemInstruction"));
    }

    final model = _buildModel();
    return model.startChat(history: _history);
  }

  /// ✅ Create a session seeded with an existing history (e.g., from Firestore).
  /// This replaces any prior in-memory history.
  ChatSession createSessionWithHistory(List<Content> history) {
    _history
      ..clear()
      ..addAll(history);
    final model = _buildModel();
    return model.startChat(history: _history);
  }

  /// ✅ Send a message with full context and stream the model’s response.
  Stream<String> sendMessageStream(ChatSession session, String userMessage) async* {
    // Add user message to memory
    _history.add(Content.text(userMessage));

    try {
      final responseStream = session.sendMessageStream(Content.text(userMessage));

      final buffer = StringBuffer();

      await for (final event in responseStream) {
        final text = event.text;
        if (text != null && text.isNotEmpty) {
          buffer.write(text);
          yield text;
        }
      }

      // Save model's final reply to memory
      final fullReply = buffer.toString().trim();
      if (fullReply.isNotEmpty) {
        _history.add(Content.text(fullReply));
      }

      return;
    } on GenerativeAIException catch (e) {
      final msg = e.message.toLowerCase();
      final modelNotFound =
          msg.contains('model') && (msg.contains('not found') || msg.contains('unsupported'));

      if (!modelNotFound) rethrow;

      // ✅ Retry with fallback models
      final fallbacks = [
        'gemini-1.5-flash',
        'gemini-1.5-flash-8b',
        'gemini-1.5-pro',
      ];

      for (final m in fallbacks) {
        try {
          final altSession = _buildModel(model: m).startChat(history: _history);
          final resp = altSession.sendMessageStream(Content.text(userMessage));

          final buffer2 = StringBuffer();
          await for (final event in resp) {
            final text = event.text;
            if (text != null && text.isNotEmpty) {
              buffer2.write(text);
              yield text;
            }
          }

          final reply = buffer2.toString().trim();
          if (reply.isNotEmpty) {
            _history.add(Content.text(reply));
          }
          return;
        } on GenerativeAIException {
          continue; // try next fallback
        }
      }

      rethrow; // All fallback attempts failed
    }
  }

  /// ✅ Get the current chat history (for UI or debugging).
  List<Content> getHistory() => List.unmodifiable(_history);

  /// ✅ Clear chat memory manually (like a "reset chat" button).
  void clearHistory() => _history.clear();
}
