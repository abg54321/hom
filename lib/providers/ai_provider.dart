import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/ai_message_model.dart';
import 'app_providers.dart';
import 'auth_provider.dart';
import 'home_provider.dart';

class AiChatState {
  final List<AiMessageModel> messages;
  final bool isLoading;
  final bool isSpeaking;
  final String? error;
  final Map<String, dynamic>? pendingConfirmation;
  final Map<String, dynamic>? latestAnalyticsCard;
  final Map<String, dynamic>? latestActionCard;
  final List<Map<String, dynamic>> suggestions;

  const AiChatState({
    this.messages = const [],
    this.isLoading = false,
    this.isSpeaking = false,
    this.error,
    this.pendingConfirmation,
    this.latestAnalyticsCard,
    this.latestActionCard,
    this.suggestions = const [],
  });

  AiChatState copyWith({
    List<AiMessageModel>? messages,
    bool? isLoading,
    bool? isSpeaking,
    String? error,
    Map<String, dynamic>? pendingConfirmation,
    Map<String, dynamic>? latestAnalyticsCard,
    Map<String, dynamic>? latestActionCard,
    List<Map<String, dynamic>>? suggestions,
    bool clearPending = false,
    bool clearCards = false,
  }) {
    return AiChatState(
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      error: error,
      pendingConfirmation: clearPending
          ? null
          : (pendingConfirmation ?? this.pendingConfirmation),
      latestAnalyticsCard:
          clearCards ? null : (latestAnalyticsCard ?? this.latestAnalyticsCard),
      latestActionCard:
          clearCards ? null : (latestActionCard ?? this.latestActionCard),
      suggestions: clearCards ? const [] : (suggestions ?? this.suggestions),
    );
  }
}

class AiChatNotifier extends StateNotifier<AiChatState> {
  final Ref ref;

  AiChatNotifier(this.ref) : super(const AiChatState()) {
    loadHistory();
  }

  Future<void> loadHistory() async {
    final list = await ref.read(aiRepoProvider).getHistory();
    state = state.copyWith(messages: list);
  }

  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty) return;
    final settings = ref.read(settingsProvider);
    final auth = ref.read(authProvider);

    final userMsg = AiMessageModel(
      role: 'user',
      content: text.trim(),
      createdAt: DateTime.now(),
    );
    await ref.read(aiRepoProvider).addMessage(userMsg);
    state = state.copyWith(
      messages: [...state.messages, userMsg],
      isLoading: true,
      error: null,
    );

    try {
      String replyText = '';
      String providerUsed = 'offline_fallback';
      String? toolName;
      Map<String, dynamic>? pending;
      Map<String, dynamic>? analyticsCard;
      Map<String, dynamic>? actionCard;
      List<Map<String, dynamic>> suggestions = state.suggestions;

      if (auth.isAuthenticated) {
        try {
          final res =
              await ref.read(backendApiProvider).sendAuraMessage(text.trim());
          replyText = res['reply'] as String? ?? '';
          providerUsed = res['provider'] as String? ?? 'iraqi_nlu';
          toolName = (res['structuredIntent'] as Map?)?['intent'] as String?;
          if (res['requiresConfirmation'] == true) {
            pending = res['pendingAction'] as Map<String, dynamic>?;
          }
          analyticsCard = res['analyticsCard'] as Map<String, dynamic>?;
          actionCard = res['actionCard'] as Map<String, dynamic>?;
          suggestions = (res['suggestions'] as List<dynamic>? ?? [])
              .cast<Map<String, dynamic>>();
        } catch (_) {
          // Fall through to local offline assistant
        }
      }

      if (replyText.isEmpty) {
        final recent = state.messages.length > 10
            ? state.messages.sublist(state.messages.length - 10)
            : state.messages;
        final history =
            recent.map((m) => {'role': m.role, 'content': m.content}).toList();
        final resp = await ref.read(aiClientProvider).sendMessage(
              backendUrl: settings.backendUrl,
              message: text.trim(),
              isArabic: settings.isArabic,
              history: history,
            );
        replyText = resp.reply;
        providerUsed = resp.provider;
        toolName = resp.executedTools.isNotEmpty
            ? resp.executedTools.join(', ')
            : null;
        pending = resp.pendingAction;
      }

      final assistantMsg = AiMessageModel(
        role: 'assistant',
        content: replyText,
        toolName: toolName,
        provider: providerUsed,
        createdAt: DateTime.now(),
      );
      await ref.read(aiRepoProvider).addMessage(assistantMsg);

      state = state.copyWith(
        messages: [...state.messages, assistantMsg],
        isLoading: false,
        pendingConfirmation: pending,
        latestAnalyticsCard: analyticsCard,
        latestActionCard: actionCard,
        suggestions: suggestions,
      );

      await ref.read(homeProvider.notifier).refresh();

      if (settings.voiceAutoSpeak && replyText.isNotEmpty) {
        state = state.copyWith(isSpeaking: true);
        await ref
            .read(voiceServiceProvider)
            .speak(replyText, languageCode: settings.languageCode);
        state = state.copyWith(isSpeaking: false);
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> stopSpeaking() async {
    await ref.read(voiceServiceProvider).stopSpeaking();
    state = state.copyWith(isSpeaking: false);
  }

  Future<void> respondSuggestion(String id, String decision) async {
    try {
      await ref.read(backendApiProvider).respondAuraSuggestion(id, decision);
      final updated = state.suggestions
          .map((s) => s['id'] == id ? {...s, 'status': '${decision}ed'} : s)
          .toList();
      state = state.copyWith(suggestions: updated);
      await ref.read(homeProvider.notifier).refresh();
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  Future<void> confirmPending() async {
    final pending = state.pendingConfirmation;
    if (pending == null) return;
    state = state.copyWith(isLoading: true, error: null);
    try {
      if (ref.read(authProvider).isAuthenticated && pending['intent'] != null) {
        final res =
            await ref.read(backendApiProvider).confirmAuraAction(pending);
        final msg = AiMessageModel(
          role: 'assistant',
          content: res['reply'] as String? ?? 'Confirmed.',
          provider: 'aura_backend',
          createdAt: DateTime.now(),
        );
        await ref.read(aiRepoProvider).addMessage(msg);
        state = state.copyWith(
          messages: [...state.messages, msg],
          isLoading: false,
          clearPending: true,
        );
      } else {
        await ref.read(aiClientProvider).confirmAndExecutePending(pending);
        state = state.copyWith(isLoading: false, clearPending: true);
      }
      await ref.read(homeProvider.notifier).refresh();
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  void cancelPending() {
    state = state.copyWith(clearPending: true);
  }

  Future<void> clearHistory() async {
    await ref.read(aiRepoProvider).clearHistory();
    if (ref.read(authProvider).isAuthenticated) {
      try {
        await ref.read(backendApiProvider).clearAuraHistory();
      } catch (_) {}
    }
    state = state.copyWith(
      messages: [],
      clearPending: true,
      clearCards: true,
      error: null,
    );
  }
}

final aiChatProvider =
    StateNotifierProvider<AiChatNotifier, AiChatState>((ref) {
  return AiChatNotifier(ref);
});
