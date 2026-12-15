import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/services/ai_client_service.dart';
import '../../providers/ai_provider.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/status_indicator.dart';

class AiAssistantScreen extends ConsumerStatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final _ctrl = TextEditingController();
  bool _listening = false;
  AiBackendStatus? _backendStatus;

  @override
  void initState() {
    super.initState();
    _checkBackend();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _checkBackend() async {
    final url = ref.read(settingsProvider).backendUrl;
    final status = await ref.read(aiClientProvider).checkHealth(url);
    if (mounted) setState(() => _backendStatus = status);
  }

  Future<void> _toggleVoice() async {
    final voice = ref.read(voiceServiceProvider);
    final lang = ref.read(settingsProvider).languageCode;
    if (_listening) {
      await voice.stopListening();
      setState(() => _listening = false);
      return;
    }
    setState(() => _listening = true);
    await voice.startListening(
      languageCode: lang,
      onResult: (words) {
        _ctrl.text = words;
      },
      onDone: () {
        if (mounted) setState(() => _listening = false);
      },
    );
  }

  void _send() {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    _ctrl.clear();
    ref.read(aiChatProvider.notifier).sendMessage(text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    final chat = ref.watch(aiChatProvider);

    final suggestions = isAr
        ? [
            'شغل ضويات الصالة',
            'خلي المكيف على 24',
            'شكد مستهلكين كهرباء اليوم؟',
            'شنو أكثر جهاز يستهلك؟',
            'شغل وضع النوم',
            'شنو حالة البيت؟',
            'طفي كل الكلوبات',
          ]
        : [
            'Turn living lights ON',
            'Set AC to 24',
            'What is today energy usage?',
            'Activate sleep mode',
            'What is home status?',
          ];

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: NexusColors.auraGradient,
              ),
              child: const Icon(Icons.auto_awesome_rounded,
                  size: 16, color: NexusColors.bgDeep),
            ),
            const SizedBox(width: 10),
            const Text('AURA AI'),
          ],
        ),
        actions: [
          if (_backendStatus != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: StatusIndicator(
                label: _backendStatus!.reachable
                    ? _backendStatus!.provider
                    : l10n.tr('محلي', 'Offline'),
                isActive: _backendStatus!.reachable,
                activeColor: NexusColors.emerald,
                inactiveColor: NexusColors.amber,
              ),
            ),
          if (chat.isSpeaking)
            IconButton(
              icon: const Icon(Icons.stop_circle_rounded,
                  color: NexusColors.rose),
              onPressed: () => ref.read(aiChatProvider.notifier).stopSpeaking(),
            ),
          IconButton(
            icon: const Icon(Icons.delete_sweep_rounded),
            onPressed: () => ref.read(aiChatProvider.notifier).clearHistory(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Quick suggestion chips
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: suggestions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) => ActionChip(
                backgroundColor: NexusColors.bgSurface,
                label:
                    Text(suggestions[i], style: const TextStyle(fontSize: 12)),
                onPressed: () {
                  ref.read(aiChatProvider.notifier).sendMessage(suggestions[i]);
                },
              ),
            ),
          ),
          const SizedBox(height: 8),

          if (chat.error != null && chat.error!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: GlassCard(
                borderColor: NexusColors.rose.withValues(alpha: 0.6),
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        color: NexusColors.rose, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        chat.error!,
                        style: const TextStyle(
                            color: NexusColors.rose, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (chat.pendingConfirmation != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: GlassCard(
                borderColor: NexusColors.rose,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: NexusColors.rose),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l10n.tr(
                              'إجراء حساس يتطلب تأكيدك قبل التنفيذ.',
                              'Sensitive action requires your confirmation.',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: () =>
                              ref.read(aiChatProvider.notifier).cancelPending(),
                          child: Text(l10n.tr('إلغاء', 'Cancel')),
                        ),
                        ElevatedButton(
                          onPressed: () => ref
                              .read(aiChatProvider.notifier)
                              .confirmPending(),
                          child: Text(l10n.tr('تأكيد', 'Confirm')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          Expanded(
            child: chat.messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: NexusColors.auraGradient,
                            ),
                            child: const Icon(Icons.auto_awesome_rounded,
                                size: 36, color: NexusColors.bgDeep),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            l10n.tr(
                              'مرحباً! أنا AURA، مساعدتك الذكية لـ NEXUS',
                              'Hello! I am AURA, your NEXUS Smart Home AI',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    itemCount: chat.messages.length,
                    itemBuilder: (ctx, i) {
                      final m = chat.messages[i];
                      final isUser = m.role == 'user';
                      return Align(
                        alignment: isUser
                            ? AlignmentDirectional.centerEnd
                            : AlignmentDirectional.centerStart,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.8,
                          ),
                          child: GlassCard(
                            padding: const EdgeInsets.all(12),
                            borderColor: isUser
                                ? NexusColors.cyan.withValues(alpha: 0.45)
                                : NexusColors.purple.withValues(alpha: 0.4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.content,
                                  style: const TextStyle(fontSize: 14),
                                ),
                                if (m.toolName != null) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'Tool: ${m.toolName}',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: NexusColors.cyanBright,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),

          if (chat.latestAnalyticsCard != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: GlassCard(
                borderColor: NexusColors.amber.withValues(alpha: 0.45),
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.tr(
                                'تحليل الطاقة الذكي', 'Smart Energy Analytics'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          Text(
                            '${((chat.latestAnalyticsCard!['daily'] as Map?)?['totalKwh'] ?? 0)} kWh • ${((chat.latestAnalyticsCard!['daily'] as Map?)?['estimatedCostIqd'] ?? 0)} IQD',
                            style: const TextStyle(
                                color: NexusColors.amber,
                                fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.bolt_rounded, color: NexusColors.amber),
                  ],
                ),
              ),
            ),

          if (chat.suggestions
              .where((s) => s['status'] == 'pending')
              .isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Builder(builder: (context) {
                final s = chat.suggestions
                    .firstWhere((e) => e['status'] == 'pending');
                return GlassCard(
                  borderColor: NexusColors.emerald.withValues(alpha: 0.45),
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s['title'] as String? ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(s['reason'] as String? ?? '',
                          style: const TextStyle(
                              fontSize: 12, color: NexusColors.textSecondary)),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => ref
                                .read(aiChatProvider.notifier)
                                .respondSuggestion(s['id'] as String, 'reject'),
                            child: Text(l10n.tr('رفض', 'Reject')),
                          ),
                          ElevatedButton(
                            onPressed: () => ref
                                .read(aiChatProvider.notifier)
                                .respondSuggestion(s['id'] as String, 'accept'),
                            child: Text(l10n.tr('قبول', 'Accept')),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ),

          if (chat.isLoading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: NexusColors.cyan),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    l10n.tr('AURA تفكر...', 'AURA is thinking...'),
                    style: const TextStyle(
                        fontSize: 12, color: NexusColors.cyanBright),
                  ),
                ],
              ),
            ),

          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 96),
            child: Row(
              children: [
                IconButton(
                  onPressed: _toggleVoice,
                  icon: Icon(
                    _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                    color: _listening ? NexusColors.rose : NexusColors.cyan,
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: _listening
                          ? l10n.tr('جاري الاستماع...', 'Listening...')
                          : l10n.tr('اكتب أمرك لـ AURA...', 'Ask AURA...'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: NexusColors.cyan,
                    foregroundColor: NexusColors.bgDeep,
                  ),
                  onPressed: _send,
                  icon: const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
