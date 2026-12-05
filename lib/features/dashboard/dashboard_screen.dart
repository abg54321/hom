import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/sensor_model.dart';
import '../../providers/app_providers.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/status_indicator.dart';
import '../../simulation/weather_engine.dart';
import '../activity/activity_screen.dart';
import '../energy/energy_screen.dart';
import '../notifications/notifications_screen.dart';
import '../scenes/scenes_screen.dart';
import '../schedules/schedules_screen.dart';
import '../sensors/sensors_screen.dart';

class DashboardScreen extends ConsumerWidget {
  final VoidCallback onOpenAi;
  final VoidCallback onOpenRooms;
  final VoidCallback onOpenAutomation;

  const DashboardScreen({
    super.key,
    required this.onOpenAi,
    required this.onOpenRooms,
    required this.onOpenAutomation,
  });

  IconData _weatherIcon(WeatherCondition c) {
    switch (c) {
      case WeatherCondition.sunny:
        return Icons.wb_sunny_rounded;
      case WeatherCondition.cloudy:
        return Icons.cloud_rounded;
      case WeatherCondition.rainy:
        return Icons.water_drop_rounded;
      case WeatherCondition.stormy:
        return Icons.thunderstorm_rounded;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    final homeAsync = ref.watch(homeProvider);
    final settings = ref.watch(settingsProvider);
    final tempUnit = settings.temperatureUnit;

    return homeAsync.when(
      loading: () =>
          NexusLoadingState(message: l10n.tr('جاري التحميل...', 'Loading...')),
      error: (err, _) => NexusErrorState(
        message: err.toString(),
        onRetry: () => ref.read(homeProvider.notifier).refresh(),
      ),
      data: (home) {
        final tempSen = home.sensors
            .where((s) => s.type == SensorType.temperature)
            .firstOrNull;
        final humSen = home.sensors
            .where((s) => s.type == SensorType.humidity)
            .firstOrNull;
        final aqiSen =
            home.sensors.where((s) => s.type == SensorType.aqi).firstOrNull;

        final weather = home.simulation.weather;

        return RefreshIndicator(
          color: NexusColors.cyan,
          onRefresh: () =>
              ref.read(homeProvider.notifier).refreshLiveWeather(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            children: [
              // Header
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          NexusFormatters.greeting(
                            isArabic: isAr,
                            now: home.simulation.simulatedTime,
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            color: NexusColors.cyanBright,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.tr('منزل NEXUS الذكي', 'NEXUS Smart Home'),
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const NotificationsScreen()),
                      );
                    },
                    icon: Badge(
                      isLabelVisible: home.unreadNotificationCount > 0,
                      label: Text('${home.unreadNotificationCount}'),
                      child: const Icon(Icons.notifications_rounded),
                    ),
                  ),
                  const SizedBox(width: 4),
                  GestureDetector(
                    onTap: onOpenAi,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: NexusColors.auraGradient,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        color: NexusColors.bgDeep,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Home Status & Weather Hero Card
              GlassCard(
                enableBlur: true,
                borderColor: NexusColors.glassBorder,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: NexusColors.cyan.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(
                            _weatherIcon(weather.condition),
                            color: weather.isRainDetected
                                ? NexusColors.blue
                                : NexusColors.amber,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${weather.condition.label(isAr)} • ${NexusFormatters.formatTemp(weather.outdoorTemp, unit: tempUnit)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                weather.source == 'open_meteo'
                                    ? l10n.tr(
                                        '${weather.cityName ?? "Open-Meteo"} • رياح ${weather.windSpeedKmh.toStringAsFixed(0)} كم/س${weather.isStale ? " (مخزنة)" : ""}',
                                        '${weather.cityName ?? "Open-Meteo"} • Wind ${weather.windSpeedKmh.toStringAsFixed(0)} km/h${weather.isStale ? " (Stale)" : ""}',
                                      )
                                    : weather.source == 'unavailable'
                                        ? (weather.errorMessage ??
                                            l10n.tr('لا تتوفر بيانات طقس',
                                                'Weather unavailable'))
                                        : l10n.tr(
                                            'محاكاة • ${NexusFormatters.formatTime(home.simulation.simulatedTime, isArabic: isAr)} (x${home.simulation.speed})',
                                            'Simulation • ${NexusFormatters.formatTime(home.simulation.simulatedTime, isArabic: isAr)} (x${home.simulation.speed})',
                                          ),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: weather.isStale ||
                                          weather.source == 'unavailable'
                                      ? NexusColors.amber
                                      : NexusColors.textSecondary,
                                ),
                              ),
                              if (weather.lastUpdatedAt != null)
                                Text(
                                  l10n.tr(
                                    'آخر تحديث: ${NexusFormatters.formatTime(weather.lastUpdatedAt!, isArabic: isAr)} • السيرفر: ${home.backendConnected ? "متصل" : "محلي"}',
                                    'Updated: ${NexusFormatters.formatTime(weather.lastUpdatedAt!, isArabic: isAr)} • Server: ${home.backendConnected ? "Online" : "Local"}',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: NexusColors.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        StatusIndicator(
                          label: home.isHomeSecure
                              ? l10n.tr('آمن', 'Secure')
                              : l10n.tr('تنبيه', 'Alert'),
                          isActive: home.isHomeSecure,
                          activeColor: NexusColors.emerald,
                          inactiveColor: NexusColors.rose,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        _MiniMetric(
                          icon: Icons.thermostat_rounded,
                          label: l10n.tr('الحرارة', 'Temp'),
                          value: NexusFormatters.formatTemp(
                              tempSen?.value ?? 23.5,
                              unit: tempUnit),
                          color: NexusColors.orange,
                        ),
                        _MiniMetric(
                          icon: Icons.water_drop_rounded,
                          label: l10n.tr('الرطوبة', 'Humidity'),
                          value: NexusFormatters.formatHumidity(
                              humSen?.value ?? 44),
                          color: NexusColors.cyan,
                        ),
                        _MiniMetric(
                          icon: Icons.air_rounded,
                          label: l10n.tr('الهواء', 'AQI'),
                          value: '${(aqiSen?.value ?? 32).toInt()}',
                          color: NexusColors.emerald,
                        ),
                        _MiniMetric(
                          icon: Icons.bolt_rounded,
                          label: l10n.tr('الطاقة', 'Power'),
                          value: NexusFormatters.formatWatts(
                              home.totalPowerWatts),
                          color: NexusColors.amber,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Summary Row: Active Devices, Active Rooms, Security
              Row(
                children: [
                  Expanded(
                    child: GlassCard(
                      onTap: onOpenRooms,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.devices_rounded,
                              color: NexusColors.cyan, size: 22),
                          const SizedBox(height: 8),
                          Text(
                            '${home.activeDeviceCount} / ${home.devices.length}',
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            l10n.tr('أجهزة نشطة', 'Active Devices'),
                            style: const TextStyle(
                                fontSize: 11.5,
                                color: NexusColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GlassCard(
                      onTap: onOpenRooms,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.meeting_room_rounded,
                              color: NexusColors.indigo, size: 22),
                          const SizedBox(height: 8),
                          Text(
                            '${home.activeRoomCount} / ${home.rooms.length}',
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            l10n.tr('غرف نشطة', 'Active Rooms'),
                            style: const TextStyle(
                                fontSize: 11.5,
                                color: NexusColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GlassCard(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const EnergyScreen()),
                        );
                      },
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.electric_meter_rounded,
                              color: NexusColors.emerald, size: 22),
                          const SizedBox(height: 8),
                          Text(
                            home.dailyKwh.toStringAsFixed(1),
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            l10n.tr('kWh اليوم', 'kWh Today'),
                            style: const TextStyle(
                                fontSize: 11.5,
                                color: NexusColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Quick Navigation Modules
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _QuickModuleChip(
                      icon: Icons.sensors_rounded,
                      label: l10n.tr('الحساسات', 'Sensors'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SensorsScreen()),
                      ),
                    ),
                    _QuickModuleChip(
                      icon: Icons.bolt_rounded,
                      label: l10n.tr('تحليل الطاقة', 'Energy'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const EnergyScreen()),
                      ),
                    ),
                    _QuickModuleChip(
                      icon: Icons.auto_fix_high_rounded,
                      label: l10n.tr('الأتمتة', 'Automation'),
                      onTap: onOpenAutomation,
                    ),
                    _QuickModuleChip(
                      icon: Icons.schedule_rounded,
                      label: l10n.tr('الجداول', 'Schedules'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const SchedulesScreen()),
                      ),
                    ),
                    _QuickModuleChip(
                      icon: Icons.history_rounded,
                      label: l10n.tr('السجل', 'Activity'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const ActivityScreen()),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Quick Scenes
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.tr('المشاهد السريعة', 'Quick Scenes'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ScenesScreen()),
                    ),
                    child: Text(l10n.tr('عرض الكل', 'See All')),
                  ),
                ],
              ),
              SizedBox(
                height: 86,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: home.scenes.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (ctx, i) {
                    final scene = home.scenes[i];
                    final color = Color(scene.colorHex);
                    return SizedBox(
                      width: 126,
                      child: GlassCard(
                        onTap: () async {
                          await ref
                              .read(homeProvider.notifier)
                              .activateScene(scene.id);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                l10n.tr(
                                  'تم تفعيل ${scene.nameAr}',
                                  'Activated ${scene.nameEn}',
                                ),
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                        padding: const EdgeInsets.all(12),
                        borderColor: color.withValues(alpha: 0.4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.auto_awesome_rounded,
                                color: color, size: 22),
                            const SizedBox(height: 8),
                            Text(
                              scene.localizedName(isAr),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 18),

              // AURA AI Shortcut Banner
              GlassCard(
                onTap: onOpenAi,
                borderColor: NexusColors.cyan.withValues(alpha: 0.5),
                gradient: LinearGradient(
                  colors: [
                    NexusColors.cyan.withValues(alpha: 0.18),
                    NexusColors.purple.withValues(alpha: 0.14),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: NexusColors.auraGradient,
                      ),
                      child: const Icon(Icons.mic_rounded,
                          color: NexusColors.bgDeep),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.tr('تحدث مع AURA AI', 'Talk to AURA AI'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.tr(
                              'جرب: "شغل كلوبات الطارمة" أو "فعل وضع السينما"',
                              'Try: "Turn terrace lights ON" or "Activate Cinema mode"',
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              color: NexusColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Recent Activity
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.tr('النشاط الأخير', 'Recent Activity'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ActivityScreen()),
                    ),
                    child: Text(l10n.tr('المزيد', 'More')),
                  ),
                ],
              ),
              GlassCard(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
                child: Column(
                  children: home.activities.take(4).map((act) {
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.circle,
                          size: 8, color: NexusColors.cyan),
                      title: Text(
                        act.localizedDescription(isAr),
                        style: const TextStyle(fontSize: 13),
                      ),
                      trailing: Text(
                        NexusFormatters.formatTime(act.createdAt,
                            isArabic: isAr),
                        style: const TextStyle(
                          fontSize: 11,
                          color: NexusColors.textMuted,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _MiniMetric({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
          ),
          Text(
            label,
            style:
                const TextStyle(fontSize: 11, color: NexusColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _QuickModuleChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickModuleChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GlassCard(
        onTap: onTap,
        borderRadius: 14,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: NexusColors.cyan),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
