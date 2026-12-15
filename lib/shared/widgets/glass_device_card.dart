import 'package:flutter/material.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/device_model.dart';
import 'glass_card.dart';

class GlassDeviceCard extends StatelessWidget {
  final DeviceModel device;
  final bool isArabic;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  const GlassDeviceCard({
    super.key,
    required this.device,
    required this.isArabic,
    required this.onToggle,
    required this.onTap,
  });

  IconData _iconForDevice(DeviceType type) {
    switch (type) {
      case DeviceType.light:
        return Icons.lightbulb_rounded;
      case DeviceType.ac:
        return Icons.ac_unit_rounded;
      case DeviceType.fan:
        return Icons.mode_fan_off_rounded;
      case DeviceType.lock:
        return device.isLocked ? Icons.lock_rounded : Icons.lock_open_rounded;
      case DeviceType.camera:
        return Icons.videocam_rounded;
      case DeviceType.plug:
        return Icons.power_rounded;
      case DeviceType.motionSensor:
        return Icons.sensors_rounded;
      case DeviceType.doorSensor:
        return Icons.door_front_door_rounded;
    }
  }

  Color _accentForDevice() {
    if (!device.isOn) return NexusColors.textMuted;
    switch (device.type) {
      case DeviceType.light:
        return Color(device.colorHex);
      case DeviceType.ac:
        return NexusColors.cyan;
      case DeviceType.fan:
        return NexusColors.cyanBright;
      case DeviceType.lock:
        return device.isLocked ? NexusColors.emerald : NexusColors.amber;
      case DeviceType.camera:
        return device.motionDetected ? NexusColors.rose : NexusColors.blue;
      case DeviceType.plug:
        return NexusColors.indigo;
      case DeviceType.motionSensor:
        return device.motionDetected ? NexusColors.amber : NexusColors.emerald;
      case DeviceType.doorSensor:
        return device.doorState == 'OPEN'
            ? NexusColors.amber
            : NexusColors.emerald;
    }
  }

  String _subtitle() {
    switch (device.type) {
      case DeviceType.light:
        return device.isOn
            ? '${device.brightness}% • ${NexusFormatters.formatWatts(device.powerWatts)}'
            : (isArabic ? 'مطفأ' : 'Off');
      case DeviceType.ac:
        return device.isOn
            ? '${device.targetTemp.toStringAsFixed(0)}°C • ${device.acMode.toUpperCase()}'
            : (isArabic ? 'مطفأ' : 'Off');
      case DeviceType.fan:
        return device.isOn
            ? '${device.fanSpeed.toUpperCase()} • ${NexusFormatters.formatWatts(device.powerWatts)}'
            : (isArabic ? 'مطفأ' : 'Off');
      case DeviceType.lock:
        return device.isLocked
            ? (isArabic ? 'مقفل وآمن' : 'Locked & Secure')
            : (isArabic ? 'مفتوح' : 'Unlocked');
      case DeviceType.camera:
        if (!device.isOnline) return isArabic ? 'غير متصل' : 'Offline';
        return device.motionDetected
            ? (isArabic ? 'تم رصد حركة!' : 'Motion detected!')
            : (isArabic ? 'متصل • مراقبة' : 'Online • Live');
      case DeviceType.plug:
        return device.isOn
            ? NexusFormatters.formatWatts(device.powerWatts)
            : (isArabic ? 'مطفأ' : 'Off');
      case DeviceType.motionSensor:
        return device.motionDetected
            ? (isArabic ? 'حركة نشطة' : 'Motion active')
            : (isArabic ? 'لا توجد حركة' : 'Clear');
      case DeviceType.doorSensor:
        return device.doorState == 'OPEN'
            ? (isArabic ? 'مفتوح' : 'OPEN')
            : (isArabic ? 'مغلق' : 'CLOSED');
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentForDevice();
    final isActive =
        device.type == DeviceType.lock ? device.isLocked : device.isOn;

    return GlassCard(
      onTap: onTap,
      borderColor: isActive
          ? accent.withValues(alpha: 0.45)
          : NexusColors.glassBorderSubtle,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child:
                    Icon(_iconForDevice(device.type), color: accent, size: 22),
              ),
              Switch(
                value: device.type == DeviceType.lock
                    ? device.isLocked
                    : device.isOn,
                onChanged: (_) => onToggle(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  device.localizedName(isArabic),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: device.sourceMode == 'real'
                      ? NexusColors.emerald.withValues(alpha: 0.18)
                      : (device.sourceMode == 'offline'
                          ? NexusColors.rose.withValues(alpha: 0.18)
                          : NexusColors.amber.withValues(alpha: 0.18)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  device.sourceMode == 'real'
                      ? (isArabic ? 'حقيقي' : 'Real')
                      : (device.sourceMode == 'offline'
                          ? (isArabic ? 'غير متصل' : 'Offline')
                          : (isArabic ? 'محاكاة' : 'Sim')),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: device.sourceMode == 'real'
                        ? NexusColors.emerald
                        : (device.sourceMode == 'offline'
                            ? NexusColors.rose
                            : NexusColors.amber),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _subtitle(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: isActive ? accent : NexusColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
