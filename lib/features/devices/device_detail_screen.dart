import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/device_model.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_provider.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_button.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/glass_dialog.dart';
import '../../shared/widgets/status_indicator.dart';

class DeviceDetailScreen extends ConsumerWidget {
  final String deviceId;

  const DeviceDetailScreen({super.key, required this.deviceId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    final homeAsync = ref.watch(homeProvider);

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
          final dev = home.devices.where((d) => d.id == deviceId).firstOrNull;
          if (dev == null) {
            return Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(),
              body: NexusEmptyState(
                icon: Icons.devices_other_rounded,
                title: l10n.tr('الجهاز غير موجود', 'Device not found'),
              ),
            );
          }

          return Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              title: Text(dev.localizedName(isAr)),
              actions: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: StatusIndicator(
                    label: dev.isOn
                        ? l10n.tr('نشط', 'ON')
                        : l10n.tr('مطفأ', 'OFF'),
                    isActive: dev.isOn,
                  ),
                ),
              ],
            ),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                GlassCard(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${dev.type.label(isAr)} • ${dev.sourceMode.toUpperCase()}',
                            style: const TextStyle(
                              color: NexusColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${NexusFormatters.formatWatts(dev.powerWatts)} • ${dev.voltage.toStringAsFixed(0)}V • ${dev.currentAmps}A',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: NexusColors.cyanBright,
                            ),
                          ),
                        ],
                      ),
                      Switch(
                        value: dev.type == DeviceType.lock
                            ? dev.isLocked
                            : dev.isOn,
                        onChanged: (_) async {
                          if (dev.type == DeviceType.lock && dev.isLocked) {
                            final ok = await GlassDialog.confirm(
                              context,
                              title:
                                  l10n.tr('تأكيد فتح القفل', 'Confirm Unlock'),
                              message: l10n.tr(
                                'هل أنت متأكد من فتح القفل الذكي؟',
                                'Are you sure you want to unlock this smart lock?',
                              ),
                              confirmLabel: l10n.tr('فتح', 'Unlock'),
                              cancelLabel: l10n.tr('إلغاء', 'Cancel'),
                              isDangerous: true,
                            );
                            if (ok != true) return;
                          }
                          await ref
                              .read(homeProvider.notifier)
                              .toggleDevice(dev);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _buildDeviceControls(context, ref, dev, l10n, isAr),
                const SizedBox(height: 16),
                GlassCard(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        l10n.tr('مصدر الجهاز', 'Device Source'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      DropdownButton<String>(
                        value: dev.sourceMode,
                        dropdownColor: NexusColors.bgNavy,
                        items: const [
                          DropdownMenuItem(
                              value: 'simulated', child: Text('SIMULATED')),
                          DropdownMenuItem(value: 'real', child: Text('REAL')),
                          DropdownMenuItem(
                              value: 'offline', child: Text('OFFLINE')),
                        ],
                        onChanged: (v) async {
                          if (v == null) return;
                          final next = Map<String, dynamic>.from(dev.state)
                            ..['sourceMode'] = v
                            ..['online'] = v != 'offline';
                          await ref.read(homeProvider.notifier).updateDevice(
                                dev.copyWith(state: next),
                              );
                          if (ref.read(authProvider).isAuthenticated) {
                            try {
                              await ref
                                  .read(backendApiProvider)
                                  .updateDeviceSource(dev.id, v);
                            } catch (_) {}
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildDeviceControls(
    BuildContext context,
    WidgetRef ref,
    DeviceModel dev,
    AppLocalizations l10n,
    bool isAr,
  ) {
    switch (dev.type) {
      case DeviceType.light:
        final colors = [
          0xFF22D3EE,
          0xFFF59E0B,
          0xFFA855F7,
          0xFF10B981,
          0xFFF43F5E,
          0xFFF8FAFC,
        ];
        return GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${l10n.tr("السطوع", "Brightness")}: ${dev.brightness}%',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Slider(
                min: 5,
                max: 100,
                value: dev.brightness.toDouble().clamp(5, 100),
                onChanged: (v) {
                  final next = Map<String, dynamic>.from(dev.state)
                    ..['brightness'] = v.round();
                  ref.read(homeProvider.notifier).updateDevice(
                        dev.copyWith(isOn: true, state: next),
                        logActivity: false,
                      );
                },
                onChangeEnd: (v) {
                  final next = Map<String, dynamic>.from(dev.state)
                    ..['brightness'] = v.round();
                  ref.read(homeProvider.notifier).updateDevice(
                        dev.copyWith(isOn: true, state: next),
                      );
                },
              ),
              const SizedBox(height: 12),
              Text(
                l10n.tr('لون الإضاءة RGB', 'RGB Light Color'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                children: colors.map((hex) {
                  final selected = dev.colorHex == hex;
                  return GestureDetector(
                    onTap: () {
                      final next = Map<String, dynamic>.from(dev.state)
                        ..['colorHex'] = hex;
                      ref.read(homeProvider.notifier).updateDevice(
                            dev.copyWith(isOn: true, state: next),
                          );
                    },
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Color(hex),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected ? Colors.white : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        );

      case DeviceType.ac:
        return GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${l10n.tr("درجة الحرارة المطلوبة", "Target Temperature")}: ${dev.targetTemp.toStringAsFixed(0)}°C',
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
              Slider(
                min: 16,
                max: 30,
                divisions: 14,
                value: dev.targetTemp.clamp(16, 30),
                onChanged: (v) {
                  final next = Map<String, dynamic>.from(dev.state)
                    ..['targetTemp'] = v;
                  ref.read(homeProvider.notifier).updateDevice(
                        dev.copyWith(isOn: true, state: next),
                        logActivity: false,
                      );
                },
                onChangeEnd: (v) {
                  final next = Map<String, dynamic>.from(dev.state)
                    ..['targetTemp'] = v;
                  ref.read(homeProvider.notifier).updateDevice(
                        dev.copyWith(isOn: true, state: next),
                      );
                },
              ),
              const SizedBox(height: 12),
              Text(l10n.tr('الوضع', 'Mode'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['cool', 'heat', 'eco'].map((m) {
                  return ChoiceChip(
                    label: Text(m.toUpperCase()),
                    selected: dev.acMode == m,
                    onSelected: (_) {
                      final next = Map<String, dynamic>.from(dev.state)
                        ..['mode'] = m;
                      ref.read(homeProvider.notifier).updateDevice(
                            dev.copyWith(isOn: true, state: next),
                          );
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Text(l10n.tr('سرعة المروحة', 'Fan Speed'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['low', 'medium', 'high', 'auto'].map((f) {
                  return ChoiceChip(
                    label: Text(f.toUpperCase()),
                    selected: dev.fanSpeed == f,
                    onSelected: (_) {
                      final next = Map<String, dynamic>.from(dev.state)
                        ..['fanSpeed'] = f;
                      ref.read(homeProvider.notifier).updateDevice(
                            dev.copyWith(state: next),
                          );
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        );

      case DeviceType.lock:
        return GlassCard(
          child: Column(
            children: [
              Icon(
                dev.isLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
                size: 56,
                color: dev.isLocked ? NexusColors.emerald : NexusColors.amber,
              ),
              const SizedBox(height: 12),
              Text(
                dev.isLocked
                    ? l10n.tr('الباب مقفل وآمن', 'Door is Locked & Secure')
                    : l10n.tr('الباب مفتوح حالياً', 'Door is Unlocked'),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              GlassButton(
                label: dev.isLocked
                    ? l10n.tr('فتح القفل', 'Unlock Door')
                    : l10n.tr('قفل الباب', 'Lock Door'),
                accentColor:
                    dev.isLocked ? NexusColors.rose : NexusColors.emerald,
                onPressed: () async {
                  if (dev.isLocked) {
                    final ok = await GlassDialog.confirm(
                      context,
                      title: l10n.tr('تأكيد أمني', 'Security Confirmation'),
                      message: l10n.tr(
                        'فتح القفل إجراء حساس. هل تريد المتابعة؟',
                        'Unlocking is a sensitive action. Continue?',
                      ),
                      confirmLabel: l10n.tr('فتح', 'Unlock'),
                      cancelLabel: l10n.tr('إلغاء', 'Cancel'),
                      isDangerous: true,
                    );
                    if (ok != true) return;
                  }
                  await ref.read(homeProvider.notifier).toggleDevice(dev);
                },
              ),
            ],
          ),
        );

      case DeviceType.camera:
        return GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 170,
                decoration: BoxDecoration(
                  color: NexusColors.bgDeep,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: dev.motionDetected
                        ? NexusColors.rose
                        : NexusColors.glassBorder,
                  ),
                ),
                child: Stack(
                  children: [
                    Center(
                      child: Icon(
                        Icons.videocam_rounded,
                        size: 52,
                        color: dev.isOnline
                            ? NexusColors.cyan.withValues(alpha: 0.7)
                            : NexusColors.textMuted,
                      ),
                    ),
                    Positioned(
                      top: 12,
                      left: 12,
                      child: StatusIndicator(
                        label: dev.isOnline
                            ? (dev.motionDetected
                                ? l10n.tr('حركة مرصودة!', 'MOTION!')
                                : l10n.tr('بث محاكاة مباشر', 'LIVE SIM'))
                            : l10n.tr('غير متصل', 'OFFLINE'),
                        isActive: dev.isOnline,
                        activeColor: dev.motionDetected
                            ? NexusColors.rose
                            : NexusColors.emerald,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: GlassButton(
                      label: l10n.tr('محاكاة حركة', 'Simulate Motion'),
                      onPressed: () {
                        final next = Map<String, dynamic>.from(dev.state)
                          ..['motionDetected'] = !dev.motionDetected;
                        ref.read(homeProvider.notifier).updateDevice(
                              dev.copyWith(state: next),
                            );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GlassButton(
                      isPrimary: false,
                      label: dev.isOnline
                          ? l10n.tr('فصل الاتصال', 'Go Offline')
                          : l10n.tr('إعادة الاتصال', 'Go Online'),
                      onPressed: () {
                        final next = Map<String, dynamic>.from(dev.state)
                          ..['online'] = !dev.isOnline;
                        ref.read(homeProvider.notifier).updateDevice(
                              dev.copyWith(state: next),
                            );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

      case DeviceType.fan:
        return GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.tr('سرعة المروحة', 'Fan Speed'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: ['low', 'medium', 'high'].map((sp) {
                  return ChoiceChip(
                    label: Text(sp.toUpperCase()),
                    selected: dev.fanSpeed == sp,
                    onSelected: (_) {
                      final next = Map<String, dynamic>.from(dev.state)
                        ..['fanSpeed'] = sp;
                      ref.read(homeProvider.notifier).updateDevice(
                            dev.copyWith(isOn: true, state: next),
                          );
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        );

      case DeviceType.doorSensor:
        return GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                dev.doorState == 'OPEN'
                    ? Icons.door_front_door_outlined
                    : Icons.door_front_door_rounded,
                size: 48,
                color: dev.doorState == 'OPEN'
                    ? NexusColors.amber
                    : NexusColors.emerald,
              ),
              const SizedBox(height: 8),
              Text(
                dev.doorState == 'OPEN'
                    ? l10n.tr('الباب مفتوح (OPEN)', 'Door OPEN')
                    : l10n.tr('الباب مغلق (CLOSED)', 'Door CLOSED'),
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              GlassButton(
                label: dev.doorState == 'OPEN'
                    ? l10n.tr('محاكاة إغلاق الباب', 'Simulate CLOSE')
                    : l10n.tr('محاكاة فتح الباب', 'Simulate OPEN'),
                onPressed: () {
                  final nextDoor = dev.doorState == 'OPEN' ? 'CLOSED' : 'OPEN';
                  final next = Map<String, dynamic>.from(dev.state)
                    ..['doorState'] = nextDoor
                    ..['lastChangedAt'] = DateTime.now().toIso8601String();
                  ref.read(homeProvider.notifier).updateDevice(
                        dev.copyWith(isOn: nextDoor == 'OPEN', state: next),
                      );
                },
              ),
            ],
          ),
        );

      case DeviceType.plug:
      case DeviceType.motionSensor:
        return GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dev.type == DeviceType.plug
                    ? l10n.tr(
                        'يعمل المقبس الذكي على قياس الطاقة لحظياً وإدارتها.',
                        'Smart Plug tracks and manages live power draw.',
                      )
                    : (dev.motionDetected
                        ? l10n.tr('تم رصد حركة في النطاق', 'Motion detected')
                        : l10n.tr('لا توجد حركة حالياً', 'No motion detected')),
                style: const TextStyle(color: NexusColors.textSecondary),
              ),
              if (dev.type == DeviceType.motionSensor) ...[
                const SizedBox(height: 12),
                GlassButton(
                  label: l10n.tr('تبديل حالة الحركة', 'Toggle Motion'),
                  onPressed: () {
                    final next = Map<String, dynamic>.from(dev.state)
                      ..['motionDetected'] = !dev.motionDetected;
                    ref.read(homeProvider.notifier).updateDevice(
                          dev.copyWith(state: next),
                        );
                  },
                ),
              ],
            ],
          ),
        );
    }
  }
}
