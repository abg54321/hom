import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../models/automation_model.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_bottom_sheet.dart';
import '../../shared/widgets/glass_button.dart';
import '../../shared/widgets/glass_card.dart';

class AutomationScreen extends ConsumerWidget {
  const AutomationScreen({super.key});

  Future<void> _openBuilder(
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
    final condValCtrl = TextEditingController(text: '30');
    String condType = 'temperature_gt';
    String actionType = 'turn_on';
    String targetId = home.devices.first.id;

    try {
      await GlassBottomSheet.show(
        context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheetState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.tr('إنشاء قاعدة أتمتة جديدة', 'New Automation Rule'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: l10n.tr('اسم القاعدة', 'Rule Name'),
                ),
              ),
              const SizedBox(height: 12),
              Text(l10n.tr('إذا (الشرط):', 'IF (Condition):'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: condType,
                dropdownColor: NexusColors.bgNavy,
                items: [
                  DropdownMenuItem(
                    value: 'temperature_gt',
                    child: Text(l10n.tr('الحرارة أعلى من', 'Temperature >')),
                  ),
                  DropdownMenuItem(
                    value: 'time_is',
                    child:
                        Text(l10n.tr('الوقت (ليل/نهار)', 'Time (night/day)')),
                  ),
                  DropdownMenuItem(
                    value: 'rain_detected',
                    child: Text(l10n.tr('هطول المطر', 'Rain Detected')),
                  ),
                  DropdownMenuItem(
                    value: 'no_motion_minutes',
                    child: Text(l10n.tr('لا حركة (دقائق)', 'No Motion (mins)')),
                  ),
                  DropdownMenuItem(
                    value: 'aqi_gt',
                    child: Text(l10n.tr('جودة الهواء >', 'AQI >')),
                  ),
                ],
                onChanged: (v) {
                  setSheetState(() {
                    condType = v ?? 'temperature_gt';
                    condValCtrl.text = switch (condType) {
                      'time_is' => 'night',
                      'rain_detected' => 'true',
                      'temperature_gt' => '30',
                      'no_motion_minutes' => '10',
                      'aqi_gt' => '100',
                      _ => condValCtrl.text,
                    };
                  });
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: condValCtrl,
                decoration: InputDecoration(
                  labelText: l10n.tr('القيمة', 'Value'),
                ),
              ),
              const SizedBox(height: 12),
              Text(l10n.tr('فإن (الإجراء):', 'THEN (Action):'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: actionType,
                dropdownColor: NexusColors.bgNavy,
                items: [
                  DropdownMenuItem(
                    value: 'turn_on',
                    child: Text(l10n.tr('تشغيل الجهاز', 'Turn Device ON')),
                  ),
                  DropdownMenuItem(
                    value: 'turn_off',
                    child: Text(l10n.tr('إطفاء الجهاز', 'Turn Device OFF')),
                  ),
                ],
                onChanged: (v) =>
                    setSheetState(() => actionType = v ?? 'turn_on'),
              ),
              const SizedBox(height: 8),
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
              const SizedBox(height: 16),
              GlassButton(
                label: l10n.tr('حفظ القاعدة', 'Save Rule'),
                onPressed: () async {
                  final id = 'auto_${const Uuid().v4().substring(0, 6)}';
                  final title = nameCtrl.text.trim().isEmpty
                      ? (isAr ? 'قاعدة مخصصة' : 'Custom Rule')
                      : nameCtrl.text.trim();
                  final rule = AutomationRule(
                    id: id,
                    nameAr: title,
                    nameEn: title,
                    isEnabled: true,
                    conditions: [
                      AutomationCondition(
                        id: 'c_$id',
                        automationId: id,
                        type: condType,
                        value: condValCtrl.text.trim(),
                      ),
                    ],
                    actions: [
                      AutomationAction(
                        id: 'a_$id',
                        automationId: id,
                        type: actionType,
                        targetId: targetId,
                      ),
                    ],
                  );
                  await ref.read(homeProvider.notifier).upsertAutomation(rule);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
        ),
      );
    } finally {
      nameCtrl.dispose();
      condValCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    final homeAsync = ref.watch(homeProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(l10n.tr('الأتمتة الذكية', 'Automations')),
        actions: [
          if (homeAsync.hasValue)
            IconButton(
              icon: const Icon(Icons.add_rounded),
              onPressed: () => _openBuilder(context, ref, homeAsync.value!),
            ),
        ],
      ),
      body: homeAsync.when(
        loading: () => const NexusLoadingState(),
        error: (e, _) => NexusErrorState(message: e.toString()),
        data: (home) {
          if (home.automations.isEmpty) {
            return NexusEmptyState(
              icon: Icons.auto_fix_high_rounded,
              title: l10n.tr('لا توجد قواعد أتمتة', 'No automation rules'),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: home.automations.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (ctx, i) {
              final rule = home.automations[i];
              return GlassCard(
                borderColor: rule.isEnabled
                    ? NexusColors.cyan.withValues(alpha: 0.4)
                    : NexusColors.glassBorderSubtle,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            rule.localizedName(isAr),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Switch(
                          value: rule.isEnabled,
                          onChanged: (v) {
                            ref.read(homeProvider.notifier).upsertAutomation(
                                  rule.copyWith(isEnabled: v),
                                );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'IF ${rule.conditions.map((c) => "${c.type}=${c.value}").join(" & ")} → THEN ${rule.actions.map((a) => a.type).join(", ")}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: NexusColors.cyanBright,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l10n.tr(
                            'عدد التنفيذات: ${rule.executionCount}',
                            'Executions: ${rule.executionCount}',
                          ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: NexusColors.textSecondary,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              size: 18, color: NexusColors.rose),
                          onPressed: () => ref
                              .read(homeProvider.notifier)
                              .deleteAutomation(rule.id),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
