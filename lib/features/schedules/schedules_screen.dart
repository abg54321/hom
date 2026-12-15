import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../models/schedule_model.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_bottom_sheet.dart';
import '../../shared/widgets/glass_button.dart';
import '../../shared/widgets/glass_card.dart';

class SchedulesScreen extends ConsumerWidget {
  const SchedulesScreen({super.key});

  Future<void> _openCreator(
      BuildContext context, WidgetRef ref, HomeState home) async {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    if (home.devices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.tr(
            'يرجى إضافة جهاز واحد على الأقل أولاً',
            'Please add at least one device first',
          )),
        ),
      );
      return;
    }
    final nameCtrl = TextEditingController();
    TimeOfDay selectedTime = const TimeOfDay(hour: 22, minute: 0);
    String targetId = home.devices.first.id;
    String actionType = 'turn_off';
    String scheduleType = 'daily';

    try {
      await GlassBottomSheet.show(
        context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheetState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.tr('إضافة جدول زمني', 'Add Schedule'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: l10n.tr('اسم الجدول', 'Schedule Name'),
                ),
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.tr('الوقت', 'Time')),
                trailing: TextButton(
                  onPressed: () async {
                    final picked = await showTimePicker(
                      context: ctx,
                      initialTime: selectedTime,
                    );
                    if (picked != null) {
                      setSheetState(() => selectedTime = picked);
                    }
                  },
                  child: Text(selectedTime.format(ctx)),
                ),
              ),
              DropdownButtonFormField<String>(
                initialValue: scheduleType,
                dropdownColor: NexusColors.bgNavy,
                items: [
                  DropdownMenuItem(
                      value: 'daily', child: Text(l10n.tr('يومي', 'Daily'))),
                  DropdownMenuItem(
                      value: 'weekly',
                      child: Text(l10n.tr('أسبوعي', 'Weekly'))),
                  DropdownMenuItem(
                      value: 'timer', child: Text(l10n.tr('مؤقت', 'Timer'))),
                ],
                onChanged: (v) =>
                    setSheetState(() => scheduleType = v ?? 'daily'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: targetId,
                dropdownColor: NexusColors.bgNavy,
                items: home.devices
                    .map((d) => DropdownMenuItem(
                          value: d.id,
                          child: Text(d.localizedName(isAr)),
                        ))
                    .toList(),
                onChanged: (v) => setSheetState(() => targetId = v ?? targetId),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: actionType,
                dropdownColor: NexusColors.bgNavy,
                items: [
                  DropdownMenuItem(
                      value: 'turn_on',
                      child: Text(l10n.tr('تشغيل', 'Turn ON'))),
                  DropdownMenuItem(
                      value: 'turn_off',
                      child: Text(l10n.tr('إطفاء', 'Turn OFF'))),
                ],
                onChanged: (v) =>
                    setSheetState(() => actionType = v ?? 'turn_off'),
              ),
              const SizedBox(height: 16),
              GlassButton(
                label: l10n.tr('حفظ الجدول', 'Save Schedule'),
                onPressed: () async {
                  final id = 'sch_${const Uuid().v4().substring(0, 6)}';
                  final title = nameCtrl.text.trim().isEmpty
                      ? (isAr ? 'جدول تلقائي' : 'Auto Schedule')
                      : nameCtrl.text.trim();
                  await ref.read(homeProvider.notifier).upsertSchedule(
                        ScheduleModel(
                          id: id,
                          nameAr: title,
                          nameEn: title,
                          targetType: 'device',
                          targetId: targetId,
                          actionType: actionType,
                          scheduleType: scheduleType,
                          hour: selectedTime.hour,
                          minute: selectedTime.minute,
                          isEnabled: true,
                        ),
                      );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
        ),
      );
    } finally {
      nameCtrl.dispose();
    }
  }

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
          title: Text(l10n.tr('الجداول والمؤقتات', 'Schedules & Timers')),
          actions: [
            if (homeAsync.hasValue)
              IconButton(
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _openCreator(context, ref, homeAsync.value!),
              ),
          ],
        ),
        body: homeAsync.when(
          loading: () => const NexusLoadingState(),
          error: (e, _) => NexusErrorState(message: e.toString()),
          data: (home) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              GlassCard(
                borderColor: NexusColors.amber.withValues(alpha: 0.4),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: NexusColors.amber),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n.tr(
                          'تعمل الجداول داخل محرك محاكاة NEXUS النشط. في نظام Android قد يتم تقييد التنفيذ بالخلفية عند إغلاق التطبيق بالكامل.',
                          'Schedules run inside the active NEXUS simulation engine. Android OS may restrict exact background execution when the app is terminated.',
                        ),
                        style: const TextStyle(
                            fontSize: 12, color: NexusColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ...home.schedules.map((sch) {
                final timeStr =
                    '${sch.hour.toString().padLeft(2, '0')}:${sch.minute.toString().padLeft(2, '0')}';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GlassCard(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: NexusColors.cyan.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.schedule_rounded,
                              color: NexusColors.cyan),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sch.localizedName(isAr),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                              Text(
                                '$timeStr • ${sch.scheduleType.toUpperCase()}',
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: NexusColors.cyanBright),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: sch.isEnabled,
                          onChanged: (v) {
                            ref.read(homeProvider.notifier).upsertSchedule(
                                  sch.copyWith(isEnabled: v),
                                );
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              color: NexusColors.rose, size: 18),
                          onPressed: () => ref
                              .read(homeProvider.notifier)
                              .deleteSchedule(sch.id),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
