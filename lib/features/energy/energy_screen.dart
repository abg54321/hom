import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/utils/formatters.dart';
import '../../providers/app_providers.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/glass_chart_card.dart';

class EnergyScreen extends ConsumerWidget {
  const EnergyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    final homeAsync = ref.watch(homeProvider);
    final settings = ref.watch(settingsProvider);

    return Container(
      decoration: const BoxDecoration(gradient: NexusColors.backgroundGradient),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar:
            AppBar(title: Text(l10n.tr('تحليل الطاقة', 'Energy Analytics'))),
        body: homeAsync.when(
          loading: () => const NexusLoadingState(),
          error: (e, _) => NexusErrorState(message: e.toString()),
          data: (home) {
            final dailyCost = home.dailyKwh * settings.electricityTariff;
            final weeklyEst = home.dailyKwh * 7;
            final monthlyEst = home.dailyKwh * 30;

            final spots = List.generate(
              home.energyRecords.length,
              (i) => FlSpot(i.toDouble(), home.energyRecords[i].watts),
            );

            // Room energy breakdown
            final roomBars = <BarChartGroupData>[];
            for (int i = 0; i < home.rooms.length; i++) {
              final r = home.rooms[i];
              final rWatts = home.devices
                  .where((d) => d.roomId == r.id)
                  .fold<double>(0, (s, d) => s + d.powerWatts);
              roomBars.add(
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: rWatts,
                      color: NexusColors.cyan,
                      width: 18,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ],
                ),
              );
            }

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: GlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l10n.tr('الاستهلاك الحالي', 'Current Draw'),
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: NexusColors.textSecondary)),
                            const SizedBox(height: 6),
                            Text(
                              NexusFormatters.formatWatts(home.totalPowerWatts),
                              style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: NexusColors.cyan),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l10n.tr('التكلفة اليومية', 'Est. Daily Cost'),
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: NexusColors.textSecondary)),
                            const SizedBox(height: 6),
                            Text(
                              NexusFormatters.formatCurrency(
                                dailyCost,
                                currency: settings.currency,
                                isArabic: isAr,
                              ),
                              style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: NexusColors.emerald),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _PeriodStat(
                        label: l10n.tr('اليومي', 'Daily'),
                        value: NexusFormatters.formatKwh(home.dailyKwh),
                      ),
                      _PeriodStat(
                        label: l10n.tr('الأسبوعي', 'Weekly'),
                        value: NexusFormatters.formatKwh(weeklyEst),
                      ),
                      _PeriodStat(
                        label: l10n.tr('الشهري', 'Monthly'),
                        value: NexusFormatters.formatKwh(monthlyEst),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                GlassChartCard(
                  title: l10n.tr('منحنى الطاقة (واط)', 'Power Timeline (W)'),
                  subtitle: l10n.tr('بيانات مسجلة من المحاكاة',
                      'Database-backed simulation records'),
                  chart: spots.isEmpty
                      ? const Center(child: Text('No records'))
                      : LineChart(
                          LineChartData(
                            gridData: const FlGridData(show: false),
                            titlesData: const FlTitlesData(show: false),
                            borderData: FlBorderData(show: false),
                            lineBarsData: [
                              LineChartBarData(
                                spots: spots,
                                isCurved: true,
                                color: NexusColors.amber,
                                barWidth: 3,
                                dotData: const FlDotData(show: false),
                                belowBarData: BarAreaData(
                                  show: true,
                                  color:
                                      NexusColors.amber.withValues(alpha: 0.16),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                const SizedBox(height: 16),
                GlassChartCard(
                  title: l10n.tr('استهلاك الغرف', 'Room Energy Comparison'),
                  chart: BarChart(
                    BarChartData(
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        leftTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (val, _) {
                              final idx = val.toInt();
                              if (idx < 0 || idx >= home.rooms.length) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  home.rooms[idx].localizedName(isAr),
                                  style: const TextStyle(fontSize: 10),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: roomBars,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PeriodStat extends StatelessWidget {
  final String label;
  final String value;

  const _PeriodStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(
                fontSize: 11.5, color: NexusColors.textSecondary)),
      ],
    );
  }
}
