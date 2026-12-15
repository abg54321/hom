import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/utils/formatters.dart';
import '../../providers/app_providers.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/glass_device_card.dart';
import '../devices/device_detail_screen.dart';

class RoomDetailScreen extends ConsumerWidget {
  final String roomId;

  const RoomDetailScreen({super.key, required this.roomId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    final homeAsync = ref.watch(homeProvider);
    final tempUnit = ref.watch(settingsProvider).temperatureUnit;

    return Container(
      decoration: const BoxDecoration(gradient: NexusColors.backgroundGradient),
      child: homeAsync.when(
        loading: () => const Scaffold(
          backgroundColor: Colors.transparent,
          body: NexusLoadingState(),
        ),
        error: (e, _) => Scaffold(
          backgroundColor: Colors.transparent,
          body: NexusErrorState(message: e.toString()),
        ),
        data: (home) {
          final room = home.rooms.where((r) => r.id == roomId).firstOrNull;
          if (room == null) {
            return Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(),
              body: NexusEmptyState(
                icon: Icons.error_outline,
                title: l10n.tr('الغرفة غير موجودة', 'Room not found'),
              ),
            );
          }

          final devices =
              home.devices.where((d) => d.roomId == room.id).toList();
          final watts = devices.fold<double>(0, (s, d) => s + d.powerWatts);

          return Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(title: Text(room.localizedName(isAr))),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                GlassCard(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _Stat(
                        label: l10n.tr('الحرارة', 'Temp'),
                        value: NexusFormatters.formatTemp(room.temperature,
                            unit: tempUnit),
                        color: NexusColors.orange,
                      ),
                      _Stat(
                        label: l10n.tr('الرطوبة', 'Humidity'),
                        value: NexusFormatters.formatHumidity(room.humidity),
                        color: NexusColors.cyan,
                      ),
                      _Stat(
                        label: l10n.tr('الطاقة', 'Power'),
                        value: NexusFormatters.formatWatts(watts),
                        color: NexusColors.amber,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.power_settings_new_rounded),
                        label: Text(l10n.tr('تشغيل الكل', 'All ON')),
                        onPressed: () async {
                          for (final d in devices) {
                            if (!d.isOn) {
                              await ref
                                  .read(homeProvider.notifier)
                                  .toggleDevice(d);
                            }
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.power_off_rounded),
                        label: Text(l10n.tr('إطفاء الكل', 'All OFF')),
                        onPressed: () async {
                          for (final d in devices) {
                            if (d.isOn) {
                              await ref
                                  .read(homeProvider.notifier)
                                  .toggleDevice(d);
                            }
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.05,
                  ),
                  itemCount: devices.length,
                  itemBuilder: (ctx, i) {
                    final dev = devices[i];
                    return GlassDeviceCard(
                      device: dev,
                      isArabic: isAr,
                      onToggle: () =>
                          ref.read(homeProvider.notifier).toggleDevice(dev),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DeviceDetailScreen(deviceId: dev.id),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _Stat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
              fontSize: 18, fontWeight: FontWeight.w800, color: color),
        ),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(
                fontSize: 12, color: NexusColors.textSecondary)),
      ],
    );
  }
}
