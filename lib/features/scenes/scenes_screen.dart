import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../models/scene_model.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_bottom_sheet.dart';
import '../../shared/widgets/glass_button.dart';
import '../../shared/widgets/glass_card.dart';

class ScenesScreen extends ConsumerWidget {
  const ScenesScreen({super.key});

  Future<void> _openCreateScene(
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
    String selectedDevice = home.devices.first.id;
    String actionType = 'turn_on';

    try {
      await GlassBottomSheet.show(
        context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheetState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.tr('إنشاء مشهد مخصص', 'Create Custom Scene'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: l10n.tr('اسم المشهد', 'Scene Name'),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selectedDevice,
                dropdownColor: NexusColors.bgNavy,
                items: home.devices
                    .map((d) => DropdownMenuItem(
                          value: d.id,
                          child: Text(d.localizedName(isAr)),
                        ))
                    .toList(),
                onChanged: (v) =>
                    setSheetState(() => selectedDevice = v ?? selectedDevice),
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
                    setSheetState(() => actionType = v ?? 'turn_on'),
              ),
              const SizedBox(height: 16),
              GlassButton(
                label: l10n.tr('حفظ المشهد', 'Save Scene'),
                onPressed: () async {
                  final id = 'scene_${const Uuid().v4().substring(0, 6)}';
                  final title = nameCtrl.text.trim().isEmpty
                      ? (isAr ? 'مشهد مخصص' : 'Custom Scene')
                      : nameCtrl.text.trim();
                  final scene = SceneModel(
                    id: id,
                    nameAr: title,
                    nameEn: title,
                    iconKey: 'auto_awesome',
                    colorHex: 0xFF22D3EE,
                    actions: [
                      SceneAction(
                        id: 'sa_$id',
                        sceneId: id,
                        deviceId: selectedDevice,
                        actionType: actionType,
                      ),
                    ],
                  );
                  await ref.read(homeProvider.notifier).upsertScene(scene);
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
          title: Text(l10n.tr('المشاهد الذكية', 'Smart Scenes')),
          actions: [
            if (homeAsync.hasValue)
              IconButton(
                icon: const Icon(Icons.add_rounded),
                onPressed: () =>
                    _openCreateScene(context, ref, homeAsync.value!),
              ),
          ],
        ),
        body: homeAsync.when(
          loading: () => const NexusLoadingState(),
          error: (e, _) => NexusErrorState(message: e.toString()),
          data: (home) => GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.25,
            ),
            itemCount: home.scenes.length,
            itemBuilder: (ctx, i) {
              final scene = home.scenes[i];
              final color = Color(scene.colorHex);
              return GlassCard(
                onTap: () async {
                  await ref.read(homeProvider.notifier).activateScene(scene.id);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        l10n.tr('تم تفعيل ${scene.nameAr}',
                            'Activated ${scene.nameEn}'),
                      ),
                    ),
                  );
                },
                borderColor: color.withValues(alpha: 0.45),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.auto_awesome_rounded, color: color),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          scene.localizedName(isAr),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.tr(
                            '${scene.actions.length} إجراءات',
                            '${scene.actions.length} actions',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            color: NexusColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
