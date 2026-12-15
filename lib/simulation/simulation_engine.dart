import 'dart:async';
import 'dart:math';
import '../models/activity_log_model.dart';
import '../models/automation_model.dart';
import '../models/device_model.dart';
import '../models/energy_record_model.dart';
import '../models/notification_model.dart';
import '../models/room_model.dart';
import '../models/sensor_model.dart';
import '../repositories/activity_repository.dart';
import '../repositories/automation_repository.dart';
import '../repositories/device_repository.dart';
import '../repositories/energy_repository.dart';
import '../repositories/notification_repository.dart';
import '../repositories/room_repository.dart';
import '../repositories/scene_repository.dart';
import '../repositories/schedule_repository.dart';
import '../repositories/sensor_repository.dart';
import 'weather_engine.dart';

enum SimulationStatus { stopped, running, paused }

class SimulationSnapshot {
  final SimulationStatus status;
  final int speed;
  final DateTime simulatedTime;
  final WeatherState weather;
  final int tickCount;
  final DateTime? lastMotionAt;

  const SimulationSnapshot({
    required this.status,
    required this.speed,
    required this.simulatedTime,
    required this.weather,
    required this.tickCount,
    this.lastMotionAt,
  });

  bool get isNight => simulatedTime.hour >= 19 || simulatedTime.hour < 6;
}

class SimulationEngine {
  final RoomRepository roomRepo;
  final DeviceRepository deviceRepo;
  final SensorRepository sensorRepo;
  final AutomationRepository automationRepo;
  final SceneRepository sceneRepo;
  final ScheduleRepository scheduleRepo;
  final ActivityRepository activityRepo;
  final EnergyRepository energyRepo;
  final NotificationRepository notificationRepo;
  final WeatherEngine weatherEngine;

  final Random _rng = Random();
  Timer? _timer;
  SimulationStatus _status = SimulationStatus.stopped;
  int _speed = 1;
  DateTime _simulatedTime = DateTime.now();
  int _tickCount = 0;
  bool _isTicking = false;
  DateTime _lastMotionAt = DateTime.now();
  VoidCallback? onDataChanged;

  SimulationStatus get status => _status;

  SimulationEngine({
    required this.roomRepo,
    required this.deviceRepo,
    required this.sensorRepo,
    required this.automationRepo,
    required this.sceneRepo,
    required this.scheduleRepo,
    required this.activityRepo,
    required this.energyRepo,
    required this.notificationRepo,
    required this.weatherEngine,
    this.onDataChanged,
  });

  SimulationSnapshot get snapshot => SimulationSnapshot(
        status: _status,
        speed: _speed,
        simulatedTime: _simulatedTime,
        weather: weatherEngine.state,
        tickCount: _tickCount,
        lastMotionAt: _lastMotionAt,
      );

  bool get hasActiveTimer => _timer != null && _timer!.isActive;

  void start() {
    if (_status == SimulationStatus.running) return;
    _status = SimulationStatus.running;
    _startTimer();
    onDataChanged?.call();
  }

  void pause() {
    _timer?.cancel();
    _timer = null;
    _status = SimulationStatus.paused;
    onDataChanged?.call();
  }

  void resume() {
    if (_status == SimulationStatus.running) return;
    _status = SimulationStatus.running;
    _startTimer();
    onDataChanged?.call();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _status = SimulationStatus.stopped;
    onDataChanged?.call();
  }

  void setSpeed(int speed) {
    _speed = speed;
    if (_status == SimulationStatus.running) {
      _timer?.cancel();
      _startTimer();
    }
    onDataChanged?.call();
  }

  void setSimulatedHour(int hour) {
    _simulatedTime = DateTime(
      _simulatedTime.year,
      _simulatedTime.month,
      _simulatedTime.day,
      hour.clamp(0, 23),
      _simulatedTime.minute,
    );
    weatherEngine.updateForHour(hour);
    onDataChanged?.call();
  }

  Future<void> reset() async {
    _tickCount = 0;
    _simulatedTime = DateTime.now();
    _lastMotionAt = DateTime.now();
    weatherEngine.setCondition(WeatherCondition.sunny);
    onDataChanged?.call();
  }

  void _startTimer() {
    _timer?.cancel();
    final intervalMs = (3000 / _speed).round().clamp(300, 3000);
    _timer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      tick();
    });
  }

  /// Calculates realistic wattage for a device based on its state.
  static double computeDeviceWatts(DeviceModel device) {
    if (!device.isOn && device.type != DeviceType.lock) return 0.0;
    switch (device.type) {
      case DeviceType.light:
        return 4.0 + 20.0 * (device.brightness / 100.0);
      case DeviceType.ac:
        if (device.acMode == 'eco') return 750.0;
        if (device.acMode == 'heat') return 1450.0;
        return 1250.0;
      case DeviceType.fan:
        if (device.fanSpeed == 'high') return 70.0;
        if (device.fanSpeed == 'low') return 25.0;
        return 45.0;
      case DeviceType.lock:
        return 3.0;
      case DeviceType.camera:
        return device.isOnline ? 8.0 : 0.0;
      case DeviceType.plug:
        return 110.0;
      case DeviceType.motionSensor:
      case DeviceType.doorSensor:
        return 1.5;
    }
  }

  /// Single simulation step: updates environment, sensors, energy, automations, schedules.
  Future<void> tick() async {
    if (_isTicking) return;
    _isTicking = true;
    try {
      await _performTick();
    } finally {
      _isTicking = false;
    }
  }

  Future<void> _performTick() async {
    _tickCount++;
    _simulatedTime = _simulatedTime.add(Duration(minutes: 5 * _speed));
    weatherEngine.updateForHour(_simulatedTime.hour);

    final rooms = await roomRepo.getAll();
    final devices = await deviceRepo.getAll();
    final sensors = await sensorRepo.getAll();
    final weather = weatherEngine.state;

    // 1. Update rooms temperature & humidity based on AC devices & weather
    final updatedRooms = <RoomModel>[];
    for (final room in rooms) {
      final roomDevices = devices.where((d) => d.roomId == room.id).toList();
      final activeAcs =
          roomDevices.where((d) => d.type == DeviceType.ac && d.isOn).toList();

      double newTemp = room.temperature;
      double newHum = room.humidity;

      if (room.isOutdoor) {
        newTemp = weather.outdoorTemp;
        newHum = weather.outdoorHumidity;
      } else if (activeAcs.isNotEmpty) {
        final target = activeAcs.first.targetTemp;
        final diff = target - newTemp;
        newTemp += diff.clamp(-0.6, 0.6);
        newHum = (newHum - 0.5).clamp(32.0, 65.0);
      } else {
        final ambient = weather.outdoorTemp - 3.0;
        newTemp += ((ambient - newTemp) * 0.08).clamp(-0.4, 0.4);
        newHum += ((weather.outdoorHumidity - newHum) * 0.05).clamp(-1.0, 1.0);
      }

      final updated = room.copyWith(
        temperature: double.parse(newTemp.toStringAsFixed(1)),
        humidity: double.parse(newHum.toStringAsFixed(1)),
      );
      updatedRooms.add(updated);
      await roomRepo.upsert(updated);
    }

    // 2. Recompute device power watts
    double totalWatts = 0.0;
    for (final dev in devices) {
      final watts = computeDeviceWatts(dev);
      totalWatts += watts;
      if ((watts - dev.powerWatts).abs() > 0.1) {
        await deviceRepo.upsert(
          dev.copyWith(powerWatts: watts, updatedAt: DateTime.now()),
        );
      }
    }

    // 3. Record energy snapshot
    final intervalHours = (5.0 * _speed) / 60.0;
    final kwh = (totalWatts / 1000.0) * intervalHours;
    await energyRepo.record(
      EnergyRecordModel(
        deviceId: null,
        roomId: null,
        watts: totalWatts,
        kwh: double.parse(kwh.toStringAsFixed(4)),
        recordedAt: _simulatedTime,
      ),
    );

    // 4. Update sensors & persist readings
    final avgIndoorTemp = updatedRooms
            .where((r) => !r.isOutdoor)
            .fold<double>(0, (s, r) => s + r.temperature) /
        max(1, updatedRooms.where((r) => !r.isOutdoor).length);
    final avgIndoorHum = updatedRooms
            .where((r) => !r.isOutdoor)
            .fold<double>(0, (s, r) => s + r.humidity) /
        max(1, updatedRooms.where((r) => !r.isOutdoor).length);

    for (final sen in sensors) {
      double newVal = sen.value;
      String status = 'normal';

      switch (sen.type) {
        case SensorType.temperature:
          newVal = double.parse(avgIndoorTemp.toStringAsFixed(1));
          if (newVal > 30) status = 'warning';
          if (newVal > 36) status = 'alert';
          break;
        case SensorType.humidity:
          newVal = double.parse(avgIndoorHum.toStringAsFixed(0));
          if (newVal > 70) status = 'warning';
          break;
        case SensorType.aqi:
          final delta =
              weather.condition == WeatherCondition.stormy ? 2.5 : -0.5;
          newVal = (sen.value + delta + (_rng.nextDouble() - 0.5) * 2)
              .clamp(15.0, 180.0);
          newVal = double.parse(newVal.toStringAsFixed(0));
          if (newVal > 100) status = 'warning';
          if (newVal > 150) status = 'alert';
          break;
        case SensorType.energy:
          newVal = totalWatts;
          if (newVal > 2500) status = 'warning';
          break;
        case SensorType.motion:
          final anyMotion = devices.any(
            (d) =>
                (d.type == DeviceType.motionSensor ||
                    d.type == DeviceType.camera) &&
                d.motionDetected,
          );
          newVal = anyMotion ? 1.0 : 0.0;
          if (anyMotion) _lastMotionAt = _simulatedTime;
          break;
        case SensorType.lightIntensity:
          final isNight = _simulatedTime.hour >= 19 || _simulatedTime.hour < 6;
          newVal = isNight
              ? 15.0
              : (weather.condition == WeatherCondition.sunny ? 820.0 : 320.0);
          break;
      }

      final updatedSen = sen.copyWith(
        value: newVal,
        status: status,
        updatedAt: _simulatedTime,
      );
      await sensorRepo.upsert(updatedSen);
      await sensorRepo.recordReading(
        SensorReading(
          sensorId: sen.id,
          value: newVal,
          recordedAt: _simulatedTime,
        ),
      );
    }

    // 5. Evaluate Automations & Schedules
    await evaluateAutomations();
    await evaluateSchedules();

    onDataChanged?.call();
  }

  Future<void> setManualSensorValue(String sensorId, double value) async {
    final sensors = await sensorRepo.getAll();
    final idx = sensors.indexWhere((s) => s.id == sensorId);
    if (idx == -1) return;
    final sen = sensors[idx];
    String status = 'normal';
    if (sen.type == SensorType.temperature && value > 30) status = 'warning';
    if (sen.type == SensorType.aqi && value > 100) status = 'warning';
    final updated = sen.copyWith(
      value: value,
      status: status,
      updatedAt: _simulatedTime,
    );
    await sensorRepo.upsert(updated);
    await sensorRepo.recordReading(
      SensorReading(
          sensorId: sensorId, value: value, recordedAt: _simulatedTime),
    );
    await evaluateAutomations();
    onDataChanged?.call();
  }

  Future<void> triggerRandomEvent() async {
    final devices = await deviceRepo.getAll();
    final cams = devices.where((d) => d.type == DeviceType.camera).toList();
    if (cams.isNotEmpty) {
      final cam = cams[_rng.nextInt(cams.length)];
      final newState = Map<String, dynamic>.from(cam.state);
      newState['motionDetected'] = true;
      await deviceRepo
          .upsert(cam.copyWith(state: newState, updatedAt: DateTime.now()));
      _lastMotionAt = _simulatedTime;
      await activityRepo.add(
        ActivityLogModel(
          eventType: 'security',
          source: 'simulation',
          descriptionAr: 'رصد حركة في ${cam.nameAr}',
          descriptionEn: 'Motion detected on ${cam.nameEn}',
          deviceId: cam.id,
          roomId: cam.roomId,
          createdAt: DateTime.now(),
        ),
      );
      await notificationRepo.add(
        NotificationModel(
          titleAr: 'تنبيه أمني',
          titleEn: 'Security Alert',
          bodyAr: 'تم رصد حركة في ${cam.nameAr}',
          bodyEn: 'Motion detected on ${cam.nameEn}',
          severity: 'security',
          createdAt: DateTime.now(),
        ),
      );
    }
    onDataChanged?.call();
  }

  Future<void> evaluateAutomations() async {
    final rules = await automationRepo.getAll();
    final sensors = await sensorRepo.getAll();
    final devices = await deviceRepo.getAll();
    final now = DateTime.now();

    for (final rule in rules) {
      if (!rule.isEnabled || rule.conditions.isEmpty) continue;
      if (rule.lastTriggeredAt != null) {
        final elapsed = now.difference(rule.lastTriggeredAt!).inSeconds;
        if (elapsed < rule.cooldownSeconds) continue;
      }

      bool allMatch = true;
      for (final cond in rule.conditions) {
        if (!_matchesCondition(cond, sensors, devices)) {
          allMatch = false;
          break;
        }
      }

      if (allMatch) {
        for (final action in rule.actions) {
          await _executeAction(
            action.type,
            action.targetId,
            action.parameters,
            source: 'automation',
          );
        }
        await automationRepo.upsert(
          rule.copyWith(
            lastTriggeredAt: now,
            executionCount: rule.executionCount + 1,
          ),
        );
        await activityRepo.add(
          ActivityLogModel(
            eventType: 'automation',
            source: 'automation',
            descriptionAr: 'تم تنفيذ قاعدة الأتمتة: ${rule.nameAr}',
            descriptionEn: 'Executed automation: ${rule.nameEn}',
            createdAt: now,
          ),
        );
      }
    }
  }

  bool _matchesCondition(
    AutomationCondition cond,
    List<SensorModel> sensors,
    List<DeviceModel> devices,
  ) {
    switch (cond.type) {
      case 'time_is':
        final isNight = _simulatedTime.hour >= 19 || _simulatedTime.hour < 6;
        return cond.value == 'night' ? isNight : !isNight;
      case 'rain_detected':
        final rain = weatherEngine.state.isRainDetected;
        return cond.value == 'true' ? rain : !rain;
      case 'temperature_gt':
        final tempSen = sensors.where((s) => s.type == SensorType.temperature);
        if (tempSen.isEmpty) return false;
        final threshold = double.tryParse(cond.value) ?? 30.0;
        return tempSen.first.value > threshold;
      case 'temperature_lt':
        final tempSen = sensors.where((s) => s.type == SensorType.temperature);
        if (tempSen.isEmpty) return false;
        final threshold = double.tryParse(cond.value) ?? 18.0;
        return tempSen.first.value < threshold;
      case 'humidity_gt':
        final humSen = sensors.where((s) => s.type == SensorType.humidity);
        if (humSen.isEmpty) return false;
        return humSen.first.value > (double.tryParse(cond.value) ?? 70.0);
      case 'aqi_gt':
        final aqiSen = sensors.where((s) => s.type == SensorType.aqi);
        if (aqiSen.isEmpty) return false;
        return aqiSen.first.value > (double.tryParse(cond.value) ?? 100.0);
      case 'no_motion_minutes':
        final mins = int.tryParse(cond.value) ?? 10;
        return _simulatedTime.difference(_lastMotionAt).inMinutes >= mins;
      case 'device_is':
        final dev = devices.where((d) => d.id == cond.targetId);
        if (dev.isEmpty) return false;
        return cond.value == 'on' ? dev.first.isOn : !dev.first.isOn;
      default:
        return false;
    }
  }

  Future<void> evaluateSchedules() async {
    final schedules = await scheduleRepo.getAll();
    for (final sch in schedules) {
      if (!sch.isEnabled) continue;
      final matchesTime = sch.hour == _simulatedTime.hour &&
          (sch.minute - _simulatedTime.minute).abs() <= 4;
      final matchesDay = sch.weekdays.contains(_simulatedTime.weekday);
      final alreadyRanRecently = sch.lastRunAt != null &&
          _simulatedTime.difference(sch.lastRunAt!).inMinutes < 30;

      if (matchesTime && matchesDay && !alreadyRanRecently) {
        await _executeAction(
          sch.actionType,
          sch.targetId,
          const {},
          source: 'schedule',
        );
        await scheduleRepo.upsert(sch.copyWith(lastRunAt: _simulatedTime));
        await activityRepo.add(
          ActivityLogModel(
            eventType: 'schedule',
            source: 'schedule',
            descriptionAr: 'تم تشغيل الجدول الزمني: ${sch.nameAr}',
            descriptionEn: 'Executed schedule: ${sch.nameEn}',
            createdAt: DateTime.now(),
          ),
        );
      }
    }
  }

  Future<void> activateScene(String sceneId, {String source = 'user'}) async {
    final scenes = await sceneRepo.getAll();
    final idx = scenes.indexWhere((s) => s.id == sceneId);
    if (idx == -1) return;
    final scene = scenes[idx];
    for (final action in scene.actions) {
      await _executeAction(
        action.actionType,
        action.deviceId,
        action.parameters,
        source: source,
      );
    }
    await activityRepo.add(
      ActivityLogModel(
        eventType: 'scene',
        source: source,
        descriptionAr: 'تم تفعيل المشهد: ${scene.nameAr}',
        descriptionEn: 'Activated scene: ${scene.nameEn}',
        createdAt: DateTime.now(),
      ),
    );
    onDataChanged?.call();
  }

  Future<void> _executeAction(
    String actionType,
    String? targetId,
    Map<String, dynamic> params, {
    required String source,
  }) async {
    if (actionType == 'activate_scene' && targetId != null) {
      await activateScene(targetId, source: source);
      return;
    }
    if (actionType == 'notify') {
      await notificationRepo.add(
        NotificationModel(
          titleAr: params['titleAr'] as String? ?? 'إشعار NEXUS',
          titleEn: params['titleEn'] as String? ?? 'NEXUS Notification',
          bodyAr: params['bodyAr'] as String? ?? 'تم تنفيذ إجراء تلقائي',
          bodyEn: params['bodyEn'] as String? ?? 'Automated action executed',
          createdAt: DateTime.now(),
        ),
      );
      return;
    }
    if (targetId == null) return;
    final devices = await deviceRepo.getAll();
    final idx = devices.indexWhere((d) => d.id == targetId);
    if (idx == -1) return;
    final dev = devices[idx];
    final state = Map<String, dynamic>.from(dev.state);
    bool isOn = dev.isOn;

    switch (actionType) {
      case 'turn_on':
        isOn = true;
        if (dev.type == DeviceType.lock) state['locked'] = true;
        break;
      case 'turn_off':
        isOn = false;
        if (dev.type == DeviceType.lock) state['locked'] = false;
        break;
      case 'lock':
        isOn = true;
        state['locked'] = true;
        break;
      case 'unlock':
        isOn = false;
        state['locked'] = false;
        break;
      case 'set_brightness':
        isOn = true;
        if (params['brightness'] != null) {
          state['brightness'] = params['brightness'];
        }
        if (params['colorHex'] != null) {
          state['colorHex'] = params['colorHex'];
        }
        break;
      case 'set_ac_temp':
        isOn = true;
        if (params['targetTemp'] != null) {
          state['targetTemp'] = (params['targetTemp'] as num).toDouble();
        }
        if (params['mode'] != null) {
          state['mode'] = params['mode'];
        }
        break;
    }

    final updated = dev.copyWith(
      isOn: isOn,
      state: state,
      updatedAt: DateTime.now(),
    );
    final finalDev = updated.copyWith(powerWatts: computeDeviceWatts(updated));
    await deviceRepo.upsert(finalDev);
  }
}

typedef VoidCallback = void Function();
