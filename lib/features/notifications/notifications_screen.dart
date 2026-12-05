import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/utils/formatters.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_card.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    final homeAsync = ref.watch(homeProvider);

    return Container(
      decoration: const BoxDecoration(gradient: NexusColors.backgroundGradient),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(l10n.tr('الإشعارات', 'Notifications')),
          actions: [
            TextButton(
              onPressed: () =>
                  ref.read(homeProvider.notifier).markNotificationsRead(),
              child: Text(l10n.tr('تحديد كمقروء', 'Mark Read')),
            ),
          ],
        ),
        body: homeAsync.when(
          loading: () => const NexusLoadingState(),
          error: (e, _) => NexusErrorState(message: e.toString()),
          data: (home) {
            if (home.notifications.isEmpty) {
              return NexusEmptyState(
                icon: Icons.notifications_none_rounded,
                title: l10n.tr('لا توجد إشعارات', 'No notifications'),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: home.notifications.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                final n = home.notifications[i];
                final color = n.severity == 'security'
                    ? NexusColors.rose
                    : (n.severity == 'warning'
                        ? NexusColors.amber
                        : NexusColors.cyan);
                return GlassCard(
                  borderColor: n.isRead
                      ? NexusColors.glassBorderSubtle
                      : color.withValues(alpha: 0.5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.notifications_active_rounded,
                              size: 18, color: color),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              n.localizedTitle(isAr),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                          ),
                          Text(
                            NexusFormatters.formatTime(n.createdAt,
                                isArabic: isAr),
                            style: const TextStyle(
                                fontSize: 11, color: NexusColors.textMuted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        n.localizedBody(isAr),
                        style: const TextStyle(
                            fontSize: 13, color: NexusColors.textSecondary),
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
