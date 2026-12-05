import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/utils/formatters.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_card.dart';

class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    final homeAsync = ref.watch(homeProvider);

    return Container(
      decoration: const BoxDecoration(gradient: NexusColors.backgroundGradient),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: Text(l10n.tr('سجل النشاطات', 'Activity Log'))),
        body: homeAsync.when(
          loading: () => const NexusLoadingState(),
          error: (e, _) => NexusErrorState(message: e.toString()),
          data: (home) {
            if (home.activities.isEmpty) {
              return NexusEmptyState(
                icon: Icons.history_rounded,
                title: l10n.tr('السجل فارغ', 'No activity yet'),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: home.activities.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final log = home.activities[i];
                return GlassCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: NexusColors.cyan.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          log.source == 'aura_ai'
                              ? Icons.auto_awesome_rounded
                              : Icons.history_rounded,
                          size: 18,
                          color: NexusColors.cyan,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              log.localizedDescription(isAr),
                              style: const TextStyle(fontSize: 13.5),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${log.source.toUpperCase()} • ${NexusFormatters.formatDateTime(log.createdAt, isArabic: isAr)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: NexusColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
