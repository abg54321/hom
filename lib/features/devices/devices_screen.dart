import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../models/device_model.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_provider.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_bottom_sheet.dart';
import '../../shared/widgets/glass_button.dart';
import '../../shared/widgets/glass_device_card.dart';
import 'device_detail_screen.dart';

class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key});

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  DeviceType? _filter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    final homeAsync = ref.watch(homeProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(l10n.tr('الأجهزة', 'Devices')),
        actions: [
          if (homeAsync.hasValue)
            IconButton(
              icon: const Icon(Icons.add_rounded),
              onPressed: () =>
                  _showAddDeviceSheet(context, ref, homeAsync.value!),
            ),
        ],
      ),
      body: homeAsync.when(
        loading: () => const NexusLoadingState(),
        error: (e, _) => NexusErrorState(message: e.toString()),
        data: (home) {
          final filtered = _filter == null
              ? home.devices
              : home.devices.where((d) => d.type == _filter).toList();

          return Column(
            children: [
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    ChoiceChip(
                      label: Text(l10n.tr('الكل', 'All')),
                      selected: _filter == null,
                      onSelected: (_) => setState(() => _filter = null),
                    ),
                    const SizedBox(width: 8),
                    ...DeviceType.values.map((t) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(t.label(isAr)),
                            selected: _filter == t,
                            selectedColor:
                                NexusColors.cyan.withValues(alpha: 0.25),
                            onSelected: (_) => setState(() => _filter = t),
                          ),
                        )),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: filtered.isEmpty
                    ? NexusEmptyState(
                        icon: Icons.devices_other_rounded,
                        title: l10n.tr(
                            'لا توجد أجهزة مطابقة', 'No matching devices'),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.05,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (ctx, i) {
                          final dev = filtered[i];
                          return GlassDeviceCard(
                            device: dev,
                            isArabic: isAr,
                            onToggle: () => ref
                                .read(homeProvider.notifier)
                                .toggleDevice(dev),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    DeviceDetailScreen(deviceId: dev.id),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _backendTypeCode(DeviceType type) {
    switch (type) {
      case DeviceType.light:
        return 'light';
      case DeviceType.ac:
        return 'ac';
      case DeviceType.fan:
        return 'fan';
      case DeviceType.plug:
        return 'plug';
      case DeviceType.motionSensor:
        return 'sensor';
      case DeviceType.doorSensor:
        return 'door_sensor';
      case DeviceType.lock:
      case DeviceType.camera:
        return 'other';
    }
  }

  Future<void> _showAddDeviceSheet(
      BuildContext context, WidgetRef ref, HomeState home) async {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    if (home.rooms.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.tr(
            'يرجى إضافة غرفة واحدة على الأقل أولاً',
            'Please add at least one room first',
          )),
        ),
      );
      return;
    }
    final nameCtrl = TextEditingController();
    DeviceType selectedType = DeviceType.light;
    String selectedRoomId = home.rooms.first.id;
    String sourceMode = 'simulated';

    try {
      await GlassBottomSheet.show(
        context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheetState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.tr('إضافة جهاز جديد', 'Add New Device'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: l10n.tr('اسم الجهاز', 'Device Name'),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<DeviceType>(
                initialValue: selectedType,
                dropdownColor: NexusColors.bgNavy,
                items: DeviceType.values
                    .map((t) => DropdownMenuItem(
                          value: t,
                          child: Text(t.label(isAr)),
                        ))
                    .toList(),
                onChanged: (v) =>
                    setSheetState(() => selectedType = v ?? selectedType),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: selectedRoomId,
                dropdownColor: NexusColors.bgNavy,
                items: home.rooms
                    .map((r) => DropdownMenuItem(
                          value: r.id,
                          child: Text(r.localizedName(isAr)),
                        ))
                    .toList(),
                onChanged: (v) =>
                    setSheetState(() => selectedRoomId = v ?? selectedRoomId),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: sourceMode,
                dropdownColor: NexusColors.bgNavy,
                items: [
                  DropdownMenuItem(
                    value: 'simulated',
                    child: Text(
                        l10n.tr('جهاز محاكاة (Simulated)', 'Simulated Device')),
                  ),
                  DropdownMenuItem(
                    value: 'real',
                    child: Text(l10n.tr('جهاز حقيقي (Real)', 'Real Device')),
                  ),
                  DropdownMenuItem(
                    value: 'offline',
                    child:
                        Text(l10n.tr('غير متصل (Offline)', 'Offline Device')),
                  ),
                ],
                onChanged: (v) =>
                    setSheetState(() => sourceMode = v ?? 'simulated'),
              ),
              const SizedBox(height: 16),
              GlassButton(
                label: l10n.tr('حفظ الجهاز', 'Save Device'),
                onPressed: () async {
                  final title = nameCtrl.text.trim().isEmpty
                      ? selectedType.label(isAr)
                      : nameCtrl.text.trim();
                  final dev = DeviceModel(
                    id: 'dev_${const Uuid().v4().substring(0, 6)}',
                    roomId: selectedRoomId,
                    nameAr: title,
                    nameEn: title,
                    type: selectedType,
                    isOn: false,
                    powerWatts: 0,
                    state: {
                      'sourceMode': sourceMode,
                      'online': sourceMode != 'offline',
                    },
                    updatedAt: DateTime.now(),
                  );
                  await ref.read(homeProvider.notifier).updateDevice(dev);

                  if (ref.read(authProvider).isAuthenticated) {
                    try {
                      await ref.read(backendApiProvider).createDevice({
                        'name_ar': title,
                        'name_en': title,
                        'type_code': _backendTypeCode(selectedType),
                        'source_mode': sourceMode,
                        'is_online': sourceMode != 'offline',
                      });
                    } catch (_) {}
                  }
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
}
