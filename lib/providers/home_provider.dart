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
  final bool arduinoConnected;
  final String? arduinoBoard;
  final bool arduinoDhtConnected;
  final double? arduinoVoltage;
  final double? arduinoCurrent;
  final double? arduinoPowerWatts;
  final bool arduinoActiveLow;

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
    this.arduinoConnected = false,
    this.arduinoBoard,
    this.arduinoDhtConnected = false,
    this.arduinoVoltage,
    this.arduinoCurrent,
    this.arduinoPowerWatts,
    this.arduinoActiveLow = false,
  });

  double get totalPowerWatts =>
      arduinoConnected && arduinoPowerWatts != null
          ? arduinoPowerWatts!
          : devices.fold<double>(0, (sum, d) => sum + d.powerWatts);

  int get activeDeviceCount => devices.where((d) => d.isOn).length;

  int get activeRoomCount {
    final activeRoomIds =
        devices.where((d) => d.isOn).map((d) => d.roomId).toSet();
    return activeRoomIds.length;
  }

  bool get isHomeSecure {
    final locks = devices.where((d) => d.type == DeviceType.lock);
    final motionAlert =
        devices.any((d) => d.type == DeviceType.camera && d.motionDetected);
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
    final activities =
        await ref.read(activityRepoProvider).getRecent(limit: 40);
    final energyRecords =
        await ref.read(energyRepoProvider).getRecent(limit: 36);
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
    bool arduinoConnected = false;
    String? arduinoBoard;
    bool arduinoDhtConnected = false;
    double? arduinoVoltage;
    double? arduinoCurrent;
    double? arduinoPowerWatts;
    bool arduinoActiveLow = false;
    List<SensorModel> resolvedSensors = sensors;

    final auth = ref.read(authProvider);
    final api = ref.read(backendApiProvider);

    // Poll live Arduino sensors directly (works with or without cloud login)
    try {
      final ard = await api.getArduinoSensors();
      backendConnected = true;
      arduinoConnected = ard['connected'] == true;
      arduinoBoard = ard['board'] as String? ?? 'Arduino Uno R3';
      arduinoDhtConnected = ard['dhtConnected'] == true;
      arduinoActiveLow = ard['activeLow'] == true;
      arduinoVoltage = (ard['voltage'] as num?)?.toDouble();
      arduinoCurrent = (ard['current'] as num?)?.toDouble();
      arduinoPowerWatts = (ard['powerWatts'] as num?)?.toDouble();
      syncedAt = DateTime.now();

      if (arduinoConnected) {
        final nowTs = DateTime.now();
        final sensorRepo = ref.read(sensorRepoProvider);
        final ardTemp = (ard['temp'] as num?)?.toDouble();
        final ardHum = (ard['humidity'] as num?)?.toDouble();
        final ardAqi = (ard['aqi'] as num?)?.toDouble();

        final updatedList = <SensorModel>[];
        for (final s in sensors) {
          double? nextVal;
          String nextStatus = 'normal';
          if (s.type == SensorType.temperature && ardTemp != null) {
            nextVal = ardTemp;
            nextStatus = ardTemp > 32 ? 'warning' : 'normal';
          } else if (s.type == SensorType.humidity && ardHum != null) {
            nextVal = ardHum;
            nextStatus = (ardHum > 70 || ardHum < 25) ? 'warning' : 'normal';
          } else if (s.type == SensorType.aqi && ardAqi != null) {
            nextVal = ardAqi;
            nextStatus =
                ardAqi > 150 ? 'alert' : (ardAqi > 80 ? 'warning' : 'normal');
          } else if (s.type == SensorType.energy && arduinoPowerWatts != null) {
            nextVal = arduinoPowerWatts;
            nextStatus = arduinoPowerWatts > 2200 ? 'warning' : 'normal';
          }

          if (nextVal != null) {
            final updatedSensor = s.copyWith(
              value: nextVal,
              status: nextStatus,
              updatedAt: nowTs,
            );
            await sensorRepo.upsert(updatedSensor);
            await sensorRepo.recordReading(
              SensorReading(
                sensorId: s.id,
                value: nextVal,
                recordedAt: nowTs,
              ),
            );
            updatedList.add(updatedSensor);
          } else {
            updatedList.add(s);
          }
        }
        resolvedSensors = updatedList;
        if (arduinoPowerWatts != null) {
          resolvedDailyKwh =
              double.parse(((arduinoPowerWatts / 1000) * 6).toStringAsFixed(2));
          monthlyKwh = resolvedDailyKwh * 30;
        }
        realConnected = (ard['devices'] as List?)?.length ?? 8;
      }
    } catch (_) {}

    if (auth.isAuthenticated) {
      try {
        final summary = await api.getDashboardSummary();
        backendConnected = true;
        final devStats = summary['devices'] as Map<String, dynamic>? ?? {};
        final energyStats = summary['energy'] as Map<String, dynamic>? ?? {};
        realConnected = (devStats['realConnected'] as num?)?.toInt() ?? realConnected;
        offlineCount = (devStats['offline'] as num?)?.toInt() ?? 0;
        resolvedDailyKwh =
            (energyStats['dailyKwh'] as num?)?.toDouble() ?? resolvedDailyKwh;
        monthlyKwh =
            (energyStats['monthlyKwh'] as num?)?.toDouble() ?? monthlyKwh;
        syncedAt = DateTime.tryParse(summary['updatedAt'] as String? ?? '') ??
            DateTime.now();
      } catch (_) {}
    } else if (!backendConnected) {
      try {
        await api.getHealth();
        backendConnected = true;
        syncedAt = DateTime.now();
      } catch (_) {}
    }

    return HomeState(
      rooms: rooms,
      devices: devices,
      sensors: resolvedSensors,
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
      arduinoConnected: arduinoConnected,
      arduinoBoard: arduinoBoard,
      arduinoDhtConnected: arduinoDhtConnected,
      arduinoVoltage: arduinoVoltage,
      arduinoCurrent: arduinoCurrent,
      arduinoPowerWatts: arduinoPowerWatts,
      arduinoActiveLow: arduinoActiveLow,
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
    if (device.sourceMode == 'offline') {
      return;
    }
    final nextState = Map<String, dynamic>.from(device.state);
    bool nextOn = !device.isOn;
    if (device.type == DeviceType.lock) {
      final locked = !device.isLocked;
      nextState['locked'] = locked;
      nextOn = locked;
    }

    if (ref.read(authProvider).isAuthenticated) {
      try {
        final res = await ref.read(backendApiProvider).sendDeviceCommand(
              device.id,
              nextOn ? 'turn_on' : 'turn_off',
            );
        // Never optimistically flip a REAL hardware device before hardware confirms execution
        if (device.sourceMode == 'real' &&
            res['hardwareAcknowledged'] == false) {
          await refresh();
          return;
        }
      } catch (_) {
        if (device.sourceMode == 'real') {
          // Do not falsely toggle real hardware locally when backend/hardware rejects or is unreachable
          return;
        }
      }
    } else {
      // Allow direct local Arduino Wi-Fi/USB bridge control without cloud login
      try {
        final res =
            await ref.read(backendApiProvider).sendDirectArduinoCommand(
                  device.id,
                  nextOn ? 'turn_on' : 'turn_off',
                );
        if (device.sourceMode == 'real' &&
            res['hardwareAcknowledged'] == false) {
          await refresh();
          return;
        }
      } catch (_) {
        if (device.sourceMode == 'real') {
          return;
        }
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
            descriptionAr: '${nextOn ? "تشغيل" : "إطفاء"} ${device.nameAr}',
            descriptionEn: 'Turned ${nextOn ? "ON" : "OFF"} ${device.nameEn}',
            deviceId: device.id,
            roomId: device.roomId,
            createdAt: DateTime.now(),
          ),
        );
    await refresh();
  }

  Future<void> updateDevice(DeviceModel updated,
      {bool logActivity = true}) async {
    final withPower = updated.copyWith(
      powerWatts: SimulationEngine.computeDeviceWatts(updated),
      updatedAt: DateTime.now(),
    );
    await ref.read(deviceRepoProvider).upsert(withPower);
    if (logActivity) {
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
    }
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

  Future<void> setAllArduinoRelays(bool on) async {
    try {
      await ref.read(backendApiProvider).setArduinoAll(on);
    } catch (_) {}
    final devices = await ref.read(deviceRepoProvider).getAll();
    for (final dev in devices) {
      if (dev.type == DeviceType.light ||
          dev.type == DeviceType.plug ||
          dev.type == DeviceType.ac) {
        final updated = dev.copyWith(isOn: on, updatedAt: DateTime.now());
        await ref.read(deviceRepoProvider).upsert(
              updated.copyWith(
                powerWatts: SimulationEngine.computeDeviceWatts(updated),
              ),
            );
      }
    }
    await refresh();
  }

  Future<void> setArduinoRelayMode(bool activeLow) async {
    try {
      await ref.read(backendApiProvider).setArduinoRelayMode(activeLow);
    } catch (_) {}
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
