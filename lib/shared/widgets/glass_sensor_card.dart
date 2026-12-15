import 'package:flutter/material.dart';
import '../../app/theme/nexus_colors.dart';
import '../../models/sensor_model.dart';
import 'glass_card.dart';

class GlassSensorCard extends StatelessWidget {
  final SensorModel sensor;
  final bool isArabic;
  final VoidCallback? onTap;

  const GlassSensorCard({
    super.key,
    required this.sensor,
    required this.isArabic,
    this.onTap,
  });

  IconData _iconForSensor(SensorType type) {
    switch (type) {
      case SensorType.temperature:
        return Icons.thermostat_rounded;
      case SensorType.humidity:
        return Icons.water_drop_rounded;
      case SensorType.aqi:
        return Icons.air_rounded;
      case SensorType.energy:
        return Icons.bolt_rounded;
      case SensorType.motion:
        return Icons.directions_run_rounded;
      case SensorType.lightIntensity:
        return Icons.wb_sunny_rounded;
    }
  }

  Color _colorForStatus() {
    switch (sensor.status) {
      case 'alert':
        return NexusColors.rose;
      case 'warning':
        return NexusColors.amber;
      default:
        return NexusColors.cyan;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _colorForStatus();
    final valStr = sensor.type == SensorType.motion
        ? (sensor.value >= 1
            ? (isArabic ? 'حركة' : 'Motion')
            : (isArabic ? 'هادئ' : 'Clear'))
        : '${sensor.value.toStringAsFixed(sensor.type == SensorType.temperature ? 1 : 0)} ${sensor.unit}';

    return GlassCard(
      onTap: onTap,
      borderColor: color.withValues(alpha: 0.35),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child:
                    Icon(_iconForSensor(sensor.type), color: color, size: 20),
              ),
              const Spacer(),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            valStr,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sensor.localizedName(isArabic),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: NexusColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
