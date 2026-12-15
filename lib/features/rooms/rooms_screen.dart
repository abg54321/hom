import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/utils/formatters.dart';
import '../../models/room_model.dart';
import '../../providers/app_providers.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_bottom_sheet.dart';
import '../../shared/widgets/glass_button.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/glass_dialog.dart';
import 'room_detail_screen.dart';

class RoomsScreen extends ConsumerWidget {
  const RoomsScreen({super.key});

  IconData _roomIcon(String key) {
    switch (key) {
      case 'bedroom':
        return Icons.bed_rounded;
      case 'kitchen':
        return Icons.kitchen_rounded;
      case 'garage':
        return Icons.garage_rounded;
      case 'terrace':
        return Icons.deck_rounded;
      default:
        return Icons.weekend_rounded;
    }
  }

  Future<void> _showRoomEditor(BuildContext context, WidgetRef ref,
      {RoomModel? room}) async {
    final l10n = AppLocalizations.of(context);
    final arCtrl = TextEditingController(text: room?.nameAr ?? '');
    final enCtrl = TextEditingController(text: room?.nameEn ?? '');
    String iconKey = room?.iconKey ?? 'living';
    bool isOutdoor = room?.isOutdoor ?? false;

    try {
      await GlassBottomSheet.show(
        context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                room == null
                    ? l10n.tr('إضافة غرفة جديدة', 'Add New Room')
                    : l10n.tr('تعديل الغرفة', 'Edit Room'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: arCtrl,
                decoration: InputDecoration(
                  labelText: l10n.tr('الاسم بالعربية', 'Arabic Name'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: enCtrl,
                decoration: InputDecoration(
                  labelText: l10n.tr('الاسم بالإنجليزية', 'English Name'),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: iconKey,
                dropdownColor: NexusColors.bgNavy,
                items: const [
                  DropdownMenuItem(
                      value: 'living', child: Text('Living / صالة')),
                  DropdownMenuItem(
                      value: 'bedroom', child: Text('Bedroom / نوم')),
                  DropdownMenuItem(
                      value: 'kitchen', child: Text('Kitchen / مطبخ')),
                  DropdownMenuItem(
                      value: 'garage', child: Text('Garage / كراج')),
                  DropdownMenuItem(
                      value: 'terrace', child: Text('Terrace / طارمة')),
                ],
                onChanged: (v) => setState(() => iconKey = v ?? 'living'),
              ),
              SwitchListTile(
                title: Text(l10n.tr('مساحة خارجية', 'Outdoor Space')),
                value: isOutdoor,
                onChanged: (v) => setState(() => isOutdoor = v),
              ),
              const SizedBox(height: 12),
              GlassButton(
                label: l10n.tr('حفظ', 'Save'),
                onPressed: () async {
                  if (arCtrl.text.trim().isEmpty &&
                      enCtrl.text.trim().isEmpty) {
                    return;
                  }
                  final model = RoomModel(
                    id: room?.id ?? 'room_${const Uuid().v4().substring(0, 6)}',
                    nameAr: arCtrl.text.trim().isEmpty
                        ? enCtrl.text.trim()
                        : arCtrl.text.trim(),
                    nameEn: enCtrl.text.trim().isEmpty
                        ? arCtrl.text.trim()
                        : enCtrl.text.trim(),
                    iconKey: iconKey,
                    temperature: room?.temperature ?? 24.0,
                    humidity: room?.humidity ?? 45.0,
                    isOutdoor: isOutdoor,
                    sortOrder: room?.sortOrder ?? 10,
                  );
                  await ref.read(homeProvider.notifier).upsertRoom(model);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
        ),
      );
    } finally {
      arCtrl.dispose();
      enCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.isArabic;
    final homeAsync = ref.watch(homeProvider);
    final tempUnit = ref.watch(settingsProvider).temperatureUnit;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(l10n.tr('الغرف', 'Rooms')),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _showRoomEditor(context, ref),
          ),
        ],
      ),
      body: homeAsync.when(
        loading: () => const NexusLoadingState(),
        error: (e, _) => NexusErrorState(message: e.toString()),
        data: (home) {
          if (home.rooms.isEmpty) {
            return NexusEmptyState(
              icon: Icons.meeting_room_outlined,
              title: l10n.tr('لا توجد غرف', 'No rooms yet'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: home.rooms.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (ctx, i) {
              final room = home.rooms[i];
              final devs =
                  home.devices.where((d) => d.roomId == room.id).toList();
              final activeCount = devs.where((d) => d.isOn).length;
              final watts = devs.fold<double>(0, (s, d) => s + d.powerWatts);

              return GlassCard(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => RoomDetailScreen(roomId: room.id),
                    ),
                  );
                },
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        gradient: NexusColors.cyanBlueGradient,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(_roomIcon(room.iconKey),
                          color: NexusColors.bgDeep, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            room.localizedName(isAr),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${NexusFormatters.formatTemp(room.temperature, unit: tempUnit)} • ${NexusFormatters.formatHumidity(room.humidity)} • ${NexusFormatters.formatWatts(watts)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: NexusColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.tr(
                              '$activeCount من ${devs.length} أجهزة نشطة',
                              '$activeCount of ${devs.length} devices active',
                            ),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: NexusColors.cyanBright,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      color: NexusColors.bgNavy,
                      onSelected: (v) async {
                        if (v == 'edit') {
                          _showRoomEditor(context, ref, room: room);
                        } else if (v == 'delete') {
                          final ok = await GlassDialog.confirm(
                            context,
                            title: l10n.tr('حذف الغرفة', 'Delete Room'),
                            message: l10n.tr(
                              'سيتم حذف الغرفة وأجهزتها. هل أنت متأكد؟',
                              'This will delete the room and its devices. Continue?',
                            ),
                            confirmLabel: l10n.tr('حذف', 'Delete'),
                            cancelLabel: l10n.tr('إلغاء', 'Cancel'),
                            isDangerous: true,
                          );
                          if (ok == true) {
                            await ref
                                .read(homeProvider.notifier)
                                .deleteRoom(room.id);
                          }
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(l10n.tr('تعديل', 'Edit')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(l10n.tr('حذف', 'Delete')),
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
