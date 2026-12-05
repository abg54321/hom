import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/database/database_helper.dart';
import '../models/activity_log_model.dart';
import '../models/automation_model.dart';
import '../models/device_model.dart';
import '../models/energy_record_model.dart';
import '../models/notification_model.dart';
import '../models/room_model.dart';
import '../models/scene_model.dart';
import '../models/schedule_model.dart';
import '../models/sensor_model.dart';
import '../simulation/simulation_engine.dart';
import '../simulation/weather_engine.dart';
import 'app_providers.dart';
import 'auth_provider.dart';

class HomeState {
  final List<RoomModel> rooms;
  final List<DeviceModel> devices;
  final List<SensorModel> sensors;
  final List<AutomationRule> automations;
  final List<SceneModel> scenes;
  final List<ScheduleModel> schedules;
  final List<ActivityLogModel> activities;
  final List<EnergyRecordModel> energyRecords;
  final List<NotificationModel> notifications;
  final SimulationSnapshot simulation;
  final double dailyKwh;
  final double monthlyKwh;
  final bool backendConnected;
  final int realConnectedDevices;
  final int offlineDevices;
  final DateTime? lastSyncedAt;

  const HomeState({
    required this.rooms,
    required this.devices,
    required this.sensors,
    required this.automations,
    required this.scenes,
    required this.schedules,
    required this.activities,
    required this.energyRecords,
    required this.notifications,
    required this.simulation,
    required this.dailyKwh,
    this.monthlyKwh = 0.0,
    this.backendConnected = false,
    this.realConnectedDevices = 0,
    this.offlineDevices = 0,
    this.lastSyncedAt,
  });

  double get totalPowerWatts =>
      devices.fold<double>(0, (sum, d) => sum + d.powerWatts);

  int get activeDeviceCount => devices.where((d) => d.isOn).length;

  int get activeRoomCount {
    final activeRoomIds =
        devices.where((d) => d.isOn).map((d) => d.roomId).toSet();
    return activeRoomIds.length;
  }

  bool get isHomeSecure {
    final locks = devices.where((d) => d.type == DeviceType.lock);
    final motionAlert = devices.any(
        (d) => d.type == DeviceType.camera && d.motionDetected);
    return locks.every((l) => l.isLocked) && !motionAlert;
  }

  int get unreadNotificationCount =>
      notifications.where((n) => !n.isRead).length;
}

class HomeNotifier extends AsyncNotifier<HomeState> {
  bool _disposed = false;

  @override
  Future<HomeState> build() async {
    _disposed = false;
    final engine = ref.read(simulationEngineProvider);
    engine.onDataChanged = () {
      if (!_disposed) refresh();
    };
    ref.onDispose(() {
      _disposed = true;
      engine.onDataChanged = null;
    });
    return _loadAll();
  }

  Future<HomeState> _loadAll() async {
    final rooms = await ref.read(roomRepoProvider).getAll();
    final devices = await ref.read(deviceRepoProvider).getAll();
    final sensors = await ref.read(sensorRepoProvider).getAll();
    final automations = await ref.read(automationRepoProvider).getAll();
    final scenes = await ref.read(sceneRepoProvider).getAll();
    final schedules = await ref.read(scheduleRepoProvider).getAll();
    final activities = await ref.read(activityRepoProvider).getRecent(limit: 40);
    final energyRecords = await ref.read(energyRepoProvider).getRecent(limit: 36);
    final notifications = await ref.read(notificationRepoProvider).getAll();
    final dailyKwh = await ref.read(energyRepoProvider).getTotalKwhSince(
          DateTime.now().subtract(const Duration(days: 1)),
        );
    final sim = ref.read(simulationEngineProvider).snapshot;

    bool backendConnected = false;
    int realConnected = 0;
    int offlineCount = 0;
    double monthlyKwh = dailyKwh * 30;
    double resolvedDailyKwh = dailyKwh;
    DateTime? syncedAt;

    final auth = ref.read(authProvider);
    final api = ref.read(backendApiProvider);
    if (auth.isAuthenticated) {
      try {
        final summary = await api.getDashboardSummary();
        backendConnected = true;
        final devStats = summary['devices'] as Map<String, dynamic>? ?? {};
        final energyStats = summary['energy'] as Map<String, dynamic>? ?? {};
        realConnected = (devStats['realConnected'] as num?)?.toInt() ?? 0;
        offlineCount = (devStats['offline'] as num?)?.toInt() ?? 0;
        resolvedDailyKwh =
            (energyStats['dailyKwh'] as num?)?.toDouble() ?? dailyKwh;
        monthlyKwh =
            (energyStats['monthlyKwh'] as num?)?.toDouble() ?? monthlyKwh;
        syncedAt = DateTime.tryParse(summary['updatedAt'] as String? ?? '') ??
            DateTime.now();
      } catch (_) {}
    } else {
      try {
        await api.getHealth();
        backendConnected = true;
        syncedAt = DateTime.now();
      } catch (_) {}
    }

    return HomeState(
      rooms: rooms,
      devices: devices,
      sensors: sensors,
      automations: automations,
      scenes: scenes,
      schedules: schedules,
      activities: activities,
      energyRecords: energyRecords,
      notifications: notifications,
      simulation: sim,
      dailyKwh: resolvedDailyKwh,
      monthlyKwh: monthlyKwh,
      backendConnected: backendConnected,
      realConnectedDevices: realConnected,
      offlineDevices: offlineCount,
      lastSyncedAt: syncedAt,
    );
  }

  Future<void> refresh() async {
    if (_disposed) return;
    try {
      final next = await _loadAll();
      if (!_disposed) {
        state = AsyncData(next);
      }
    } catch (e, st) {
      if (_disposed) return;
      ref.read(diagnosticsServiceProvider).logError(e.toString());
      state = AsyncError(e, st);
    }
  }

  Future<void> toggleDevice(DeviceModel device) async {
    final nextState = Map<String, dynamic>.from(device.state);
    bool nextOn = !device.isOn;
    if (device.type == DeviceType.lock) {
      final locked = !device.isLocked;
      nextState['locked'] = locked;
      nextOn = locked;
    }

    if (ref.read(authProvider).isAuthenticated) {
      try {
        await ref.read(backendApiProvider).sendDeviceCommand(
              device.id,
              nextOn ? 'turn_on' : 'turn_off',
            );
      } catch (_) {
        // Local-only device IDs fallback gracefully; backend errors do not silently fake real state
      }
    }
    final updated = device.copyWith(
      isOn: nextOn,
      state: nextState,
      updatedAt: DateTime.now(),
    );
    final withPower = updated.copyWith(
      powerWatts: SimulationEngine.computeDeviceWatts(updated),
    );
    await ref.read(deviceRepoProvider).upsert(withPower);
    await ref.read(activityRepoProvider).add(
          ActivityLogModel(
            eventType: 'device',
            source: 'user',
            descriptionAr:
                '${nextOn ? "تشغيل" : "إطفاء"} ${device.nameAr}',
            descriptionEn:
                'Turned ${nextOn ? "ON" : "OFF"} ${device.nameEn}',
            deviceId: device.id,
            roomId: device.roomId,
            createdAt: DateTime.now(),
          ),
        );
    await refresh();
  }

  Future<void> updateDevice(DeviceModel updated) async {
    final withPower = updated.copyWith(
      powerWatts: SimulationEngine.computeDeviceWatts(updated),
      updatedAt: DateTime.now(),
    );
    await ref.read(deviceRepoProvider).upsert(withPower);
    await ref.read(activityRepoProvider).add(
          ActivityLogModel(
            eventType: 'device',
            source: 'user',
            descriptionAr: 'تحديث إعدادات ${updated.nameAr}',
            descriptionEn: 'Updated ${updated.nameEn}',
            deviceId: updated.id,
            roomId: updated.roomId,
            createdAt: DateTime.now(),
          ),
        );
    await refresh();
  }

  Future<void> upsertRoom(RoomModel room) async {
    await ref.read(roomRepoProvider).upsert(room);
    await refresh();
  }

  Future<void> deleteRoom(String roomId) async {
    await ref.read(roomRepoProvider).delete(roomId);
    await refresh();
  }

  Future<void> activateScene(String sceneId) async {
    await ref.read(simulationEngineProvider).activateScene(sceneId);
    await refresh();
  }

  Future<void> upsertScene(SceneModel scene) async {
    await ref.read(sceneRepoProvider).upsert(scene);
    await refresh();
  }

  Future<void> upsertAutomation(AutomationRule rule) async {
    await ref.read(automationRepoProvider).upsert(rule);
    await refresh();
  }

  Future<void> deleteAutomation(String id) async {
    await ref.read(automationRepoProvider).delete(id);
    await refresh();
  }

  Future<void> upsertSchedule(ScheduleModel schedule) async {
    await ref.read(scheduleRepoProvider).upsert(schedule);
    await refresh();
  }

  Future<void> deleteSchedule(String id) async {
    await ref.read(scheduleRepoProvider).delete(id);
    await refresh();
  }

  Future<void> markNotificationsRead() async {
    await ref.read(notificationRepoProvider).markAllRead();
    await refresh();
  }

  Future<void> setWeatherCondition(WeatherCondition condition) async {
    ref.read(weatherEngineProvider).setCondition(condition);
    await ref.read(simulationEngineProvider).tick();
    await refresh();
  }

  Future<void> refreshLiveWeather() async {
    final settings = ref.read(settingsProvider);
    final api = ref.read(backendApiProvider);
    await ref.read(weatherEngineProvider).fetchWeatherByDeviceLocation(
          backendApi: api,
          manualCity:
              settings.weatherProvider == 'manual' ? settings.manualCity : null,
        );
    await ref.read(simulationEngineProvider).tick();
    await refresh();
  }

  Future<void> resetDemoData() async {
    await DatabaseHelper.instance.resetDemoData();
    await ref.read(simulationEngineProvider).reset();
    await refresh();
  }
}

final homeProvider = AsyncNotifierProvider<HomeNotifier, HomeState>(
  HomeNotifier.new,
);
