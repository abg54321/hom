import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../models/sensor_model.dart';
import '../../providers/app_providers.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_bottom_sheet.dart';
import '../../shared/widgets/glass_button.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/glass_chart_card.dart';
import '../../shared/widgets/glass_sensor_card.dart';
import '../../simulation/simulation_engine.dart';
import '../../simulation/weather_engine.dart';

class SensorsScreen extends ConsumerStatefulWidget {
  const SensorsScreen({super.key});

  @override
  ConsumerState<SensorsScreen> createState() => _SensorsScreenState();
}

class _SensorsScreenState extends ConsumerState<SensorsScreen> {
  String _selectedSensorId = 'sen_temp_home';

  void _showManualAdjustSheet(BuildContext context, SensorModel sensor) {
    final l10n = AppLocalizations.of(context);
    double val = sensor.value;
    final maxVal = sensor.type == SensorType.temperature
        ? 45.0
        : (sensor.type == SensorType.aqi ? 200.0 : 100.0);

    GlassBottomSheet.show(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${l10n.tr("تعديل قيمة الحساس", "Adjust Sensor")}: ${sensor.localizedName(l10n.isArabic)}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Text(
              '${val.toStringAsFixed(1)} ${sensor.unit}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: NexusColors.cyan,
              ),
            ),
            Slider(
              min: 0,
              max: maxVal,
              value: val.clamp(0, maxVal),
              onChanged: (v) => setSheetState(() => val = v),
            ),
            const SizedBox(height: 10),
            GlassButton(
              label: l10n.tr('تطبيق', 'Apply'),
              onPressed: () async {
                await ref
                    .read(simulationEngineProvider)
                    .setManualSensorValue(sensor.id, val);
                await ref.read(homeProvider.notifier).refresh();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    final homeAsync = ref.watch(homeProvider);
    final sim = ref.read(simulationEngineProvider);

    return Container(
      decoration: const BoxDecoration(gradient: NexusColors.backgroundGradient),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
            title: Text(l10n.tr('الحساسات والمحاكاة', 'Sensors & Simulation'))),
        body: homeAsync.when(
          loading: () => const NexusLoadingState(),
          error: (e, _) => NexusErrorState(message: e.toString()),
          data: (home) {
            final snap = home.simulation;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Live Arduino Sensors Hardware Banner
                GlassCard(
                  borderColor: home.arduinoConnected
                      ? NexusColors.emerald.withValues(alpha: 0.5)
                      : NexusColors.glassBorderSubtle,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.memory_rounded,
                            color: home.arduinoConnected
                                ? NexusColors.emerald
                                : NexusColors.cyan,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              home.arduinoConnected
                                  ? l10n.tr(
                                      'حساسات الأردوينو الحية متصلة (${home.arduinoBoard ?? "Arduino"})',
                                      'Arduino Live Sensors Connected',
                                    )
                                  : l10n.tr(
                                      'منافذ حساسات الأردوينو (غير متصل حالياً)',
                                      'Arduino Sensor Pins (Offline)',
                                    ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: l10n.tr('تحديث فوري', 'Refresh Now'),
                            icon: const Icon(Icons.sync_rounded,
                                color: NexusColors.cyan),
                            onPressed: () =>
                                ref.read(homeProvider.notifier).refresh(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.tr(
                          'D10: حساس الحرارة والرطوبة (DHT11)  •  A0: جودة الهواء (MQ-135)  •  A1: الطاقة والتيار (ACS712)  •  D2–D9: المصابيح والريليهات',
                          'D10: Temp & Humidity (DHT11)  •  A0: Air Quality (MQ-135)  •  A1: Power/Current (ACS712)  •  D2–D9: Relays',
                        ),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: NexusColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Simulation Engine Controls
                GlassCard(
                  borderColor: NexusColors.glassBorder,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            l10n.tr('محرك المحاكاة', 'Simulation Engine'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                          Text(
                            '${snap.status.name.toUpperCase()} • ${snap.tickCount} ticks',
                            style: const TextStyle(
                              fontSize: 12,
                              color: NexusColors.cyanBright,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            icon: Icon(
                              snap.status == SimulationStatus.running
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                            label: Text(
                              snap.status == SimulationStatus.running
                                  ? l10n.tr('إيقاف مؤقت', 'Pause')
                                  : l10n.tr('تشغيل', 'Start'),
                            ),
                            onPressed: () {
                              if (snap.status == SimulationStatus.running) {
                                sim.pause();
                              } else {
                                sim.start();
                              }
                            },
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.stop_rounded),
                            label: Text(l10n.tr('إيقاف', 'Stop')),
                            onPressed: sim.stop,
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.restart_alt_rounded),
                            label: Text(l10n.tr('تصفير', 'Reset')),
                            onPressed: sim.reset,
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.bolt_rounded),
                            label: Text(l10n.tr('حدث عشوائي', 'Random Event')),
                            onPressed: sim.triggerRandomEvent,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text(l10n.tr('السرعة:', 'Speed:'),
                              style: const TextStyle(fontSize: 13)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children:
                                    AppConstants.simulationSpeeds.map((sp) {
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      label: Text('x$sp'),
                                      selected: snap.speed == sp,
                                      onSelected: (_) => sim.setSpeed(sp),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(l10n.tr('الطقس:', 'Weather:'),
                              style: const TextStyle(fontSize: 13)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: WeatherCondition.values.map((w) {
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      label: Text(w.label(isAr)),
                                      selected: snap.weather.condition == w,
                                      onSelected: (_) => ref
                                          .read(homeProvider.notifier)
                                          .setWeatherCondition(w),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Sensor Grid
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.25,
                  ),
                  itemCount: home.sensors.length,
                  itemBuilder: (ctx, i) {
                    final sen = home.sensors[i];
                    return GlassSensorCard(
                      sensor: sen,
                      isArabic: isAr,
                      onTap: () {
                        setState(() => _selectedSensorId = sen.id);
                        _showManualAdjustSheet(context, sen);
                      },
                    );
                  },
                ),
                const SizedBox(height: 16),

                // Historical Readings Chart
                FutureBuilder<List<SensorReading>>(
                  future: ref
                      .read(sensorRepoProvider)
                      .getReadings(_selectedSensorId),
                  builder: (ctx, snapshot) {
                    final readings = snapshot.data ?? [];
                    final spots = List.generate(
                      readings.length,
                      (i) => FlSpot(i.toDouble(), readings[i].value),
                    );

                    return GlassChartCard(
                      title:
                          l10n.tr('القراءات التاريخية', 'Historical Readings'),
                      subtitle: home.sensors
                              .where((s) => s.id == _selectedSensorId)
                              .firstOrNull
                              ?.localizedName(isAr) ??
                          '',
                      chart: spots.isEmpty
                          ? Center(
                              child: Text(
                                l10n.tr(
                                    'لا توجد بيانات كافية', 'No readings yet'),
                                style: const TextStyle(
                                    color: NexusColors.textSecondary),
                              ),
                            )
                          : LineChart(
                              LineChartData(
                                gridData: const FlGridData(show: false),
                                titlesData: const FlTitlesData(show: false),
                                borderData: FlBorderData(show: false),
                                lineBarsData: [
                                  LineChartBarData(
                                    spots: spots,
                                    isCurved: true,
                                    color: NexusColors.cyan,
                                    barWidth: 3,
                                    dotData: const FlDotData(show: false),
                                    belowBarData: BarAreaData(
                                      show: true,
                                      color: NexusColors.cyan
                                          .withValues(alpha: 0.16),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
