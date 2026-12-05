import 'package:sqflite/sqflite.dart';
import '../../models/activity_log_model.dart';
import '../../models/automation_model.dart';
import '../../models/device_model.dart';
import '../../models/energy_record_model.dart';
import '../../models/notification_model.dart';
import '../../models/room_model.dart';
import '../../models/scene_model.dart';
import '../../models/schedule_model.dart';
import '../../models/sensor_model.dart';

class DatabaseSeedData {
  DatabaseSeedData._();

  static Future<void> seedAll(DatabaseExecutor db) async {
    final now = DateTime.now();

    // 1. Default 5 Rooms
    final rooms = [
      const RoomModel(
        id: 'room_living',
        nameAr: 'غرفة المعيشة',
        nameEn: 'Living Room',
        iconKey: 'living',
        temperature: 23.5,
        humidity: 44.0,
        isOutdoor: false,
        sortOrder: 0,
      ),
      const RoomModel(
        id: 'room_bedroom',
        nameAr: 'غرفة النوم',
        nameEn: 'Bedroom',
        iconKey: 'bedroom',
        temperature: 22.0,
        humidity: 46.0,
        isOutdoor: false,
        sortOrder: 1,
      ),
      const RoomModel(
        id: 'room_kitchen',
        nameAr: 'المطبخ',
        nameEn: 'Kitchen',
        iconKey: 'kitchen',
        temperature: 25.0,
        humidity: 48.0,
        isOutdoor: false,
        sortOrder: 2,
      ),
      const RoomModel(
        id: 'room_garage',
        nameAr: 'الكراج',
        nameEn: 'Garage',
        iconKey: 'garage',
        temperature: 28.0,
        humidity: 40.0,
        isOutdoor: false,
        sortOrder: 3,
      ),
      const RoomModel(
        id: 'room_terrace',
        nameAr: 'الطارمة',
        nameEn: 'Terrace',
        iconKey: 'terrace',
        temperature: 31.0,
        humidity: 36.0,
        isOutdoor: true,
        sortOrder: 4,
      ),
    ];

    for (final room in rooms) {
      await db.insert('rooms', room.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }

    // 2. Devices across rooms
    final devices = [
      DeviceModel(
        id: 'dev_living_light',
        roomId: 'room_living',
        nameAr: 'إضاءة غرفة المعيشة',
        nameEn: 'Living Room Light',
        type: DeviceType.light,
        isOn: true,
        powerWatts: 18,
        state: {'brightness': 85, 'colorHex': 0xFF22D3EE},
        updatedAt: now,
      ),
      DeviceModel(
        id: 'dev_living_ac',
        roomId: 'room_living',
        nameAr: 'مكيف غرفة المعيشة',
        nameEn: 'Living Room AC',
        type: DeviceType.ac,
        isOn: true,
        powerWatts: 1250,
        state: {'targetTemp': 23.0, 'mode': 'cool', 'fanSpeed': 'auto'},
        updatedAt: now,
      ),
      DeviceModel(
        id: 'dev_living_plug',
        roomId: 'room_living',
        nameAr: 'مقبس التلفاز الذكي',
        nameEn: 'Smart TV Plug',
        type: DeviceType.plug,
        isOn: true,
        powerWatts: 110,
        state: {},
        updatedAt: now,
      ),
      DeviceModel(
        id: 'dev_bedroom_light',
        roomId: 'room_bedroom',
        nameAr: 'إضاءة غرفة النوم',
        nameEn: 'Bedroom Light',
        type: DeviceType.light,
        isOn: false,
        powerWatts: 0,
        state: {'brightness': 60, 'colorHex': 0xFFA855F7},
        updatedAt: now,
      ),
      DeviceModel(
        id: 'dev_bedroom_ac',
        roomId: 'room_bedroom',
        nameAr: 'مكيف غرفة النوم',
        nameEn: 'Bedroom AC',
        type: DeviceType.ac,
        isOn: false,
        powerWatts: 0,
        state: {'targetTemp': 22.0, 'mode': 'eco', 'fanSpeed': 'low'},
        updatedAt: now,
      ),
      DeviceModel(
        id: 'dev_kitchen_light',
        roomId: 'room_kitchen',
        nameAr: 'إضاءة المطبخ',
        nameEn: 'Kitchen Light',
        type: DeviceType.light,
        isOn: true,
        powerWatts: 22,
        state: {'brightness': 95, 'colorHex': 0xFFF8FAFC},
        updatedAt: now,
      ),
      DeviceModel(
        id: 'dev_kitchen_plug',
        roomId: 'room_kitchen',
        nameAr: 'مقبس القهوة الذكي',
        nameEn: 'Coffee Maker Plug',
        type: DeviceType.plug,
        isOn: false,
        powerWatts: 0,
        state: {},
        updatedAt: now,
      ),
      DeviceModel(
        id: 'dev_garage_lock',
        roomId: 'room_garage',
        nameAr: 'قفل الكراج الذكي',
        nameEn: 'Garage Smart Lock',
        type: DeviceType.lock,
        isOn: true,
        powerWatts: 3,
        state: {'locked': true},
        updatedAt: now,
      ),
      DeviceModel(
        id: 'dev_garage_cam',
        roomId: 'room_garage',
        nameAr: 'كاميرا الكراج',
        nameEn: 'Garage Camera',
        type: DeviceType.camera,
        isOn: true,
        powerWatts: 8,
        state: {'online': true, 'motionDetected': false},
        updatedAt: now,
      ),
      DeviceModel(
        id: 'dev_terrace_light',
        roomId: 'room_terrace',
        nameAr: 'كلوبات الطارمة',
        nameEn: 'Terrace Lights',
        type: DeviceType.light,
        isOn: false,
        powerWatts: 0,
        state: {'brightness': 100, 'colorHex': 0xFFF59E0B},
        updatedAt: now,
      ),
      DeviceModel(
        id: 'dev_terrace_cam',
        roomId: 'room_terrace',
        nameAr: 'كاميرا الطارمة',
        nameEn: 'Terrace Camera',
        type: DeviceType.camera,
        isOn: true,
        powerWatts: 8,
        state: {'online': true, 'motionDetected': false},
        updatedAt: now,
      ),
      DeviceModel(
        id: 'dev_living_motion',
        roomId: 'room_living',
        nameAr: 'مستشعر حركة الصالة',
        nameEn: 'Living Motion Sensor',
        type: DeviceType.motionSensor,
        isOn: true,
        powerWatts: 1,
        state: {'motionDetected': true},
        updatedAt: now,
      ),
    ];

    for (final dev in devices) {
      await db.insert('devices', dev.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }

    // 3. Sensors
    final sensors = [
      SensorModel(
        id: 'sen_temp_home',
        roomId: 'room_living',
        nameAr: 'حرارة المنزل',
        nameEn: 'Home Temperature',
        type: SensorType.temperature,
        value: 23.5,
        unit: '°C',
        updatedAt: now,
      ),
      SensorModel(
        id: 'sen_humidity_home',
        roomId: 'room_living',
        nameAr: 'رطوبة المنزل',
        nameEn: 'Home Humidity',
        type: SensorType.humidity,
        value: 44.0,
        unit: '%',
        updatedAt: now,
      ),
      SensorModel(
        id: 'sen_aqi_home',
        roomId: null,
        nameAr: 'جودة الهواء',
        nameEn: 'Air Quality Index',
        type: SensorType.aqi,
        value: 32.0,
        unit: 'AQI',
        updatedAt: now,
      ),
      SensorModel(
        id: 'sen_energy_home',
        roomId: null,
        nameAr: 'الاستهلاك اللحظي',
        nameEn: 'Live Power Usage',
        type: SensorType.energy,
        value: 1420.0,
        unit: 'W',
        updatedAt: now,
      ),
      SensorModel(
        id: 'sen_motion_home',
        roomId: 'room_living',
        nameAr: 'مستشعر الحركة',
        nameEn: 'Motion Sensor',
        type: SensorType.motion,
        value: 1.0,
        unit: '',
        updatedAt: now,
      ),
      SensorModel(
        id: 'sen_light_terrace',
        roomId: 'room_terrace',
        nameAr: 'شدة الإضاءة الخارجية',
        nameEn: 'Outdoor Light Intensity',
        type: SensorType.lightIntensity,
        value: 450.0,
        unit: 'lux',
        updatedAt: now,
      ),
    ];

    for (final sen in sensors) {
      await db.insert('sensors', sen.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }

    // Initial sensor reading history (last 8 hours)
    for (int i = 7; i >= 0; i--) {
      final t = now.subtract(Duration(hours: i));
      await db.insert('sensor_readings', {
        'sensor_id': 'sen_temp_home',
        'value': 22.5 + (i % 3) * 0.6,
        'recorded_at': t.toIso8601String(),
      });
      await db.insert('sensor_readings', {
        'sensor_id': 'sen_humidity_home',
        'value': 42.0 + (i % 4) * 1.5,
        'recorded_at': t.toIso8601String(),
      });
      await db.insert('sensor_readings', {
        'sensor_id': 'sen_aqi_home',
        'value': 28.0 + (i % 5) * 3.0,
        'recorded_at': t.toIso8601String(),
      });
      await db.insert(
        'energy_records',
        EnergyRecordModel(
          deviceId: 'dev_living_ac',
          roomId: 'room_living',
          watts: 900 + (i % 4) * 180.0,
          kwh: 0.9 + (i % 4) * 0.18,
          recordedAt: t,
        ).toMap(),
      );
    }

    // 4. Predefined 6 Scenes
    final scenes = [
      const SceneModel(
        id: 'scene_cinema',
        nameAr: 'وضع السينما',
        nameEn: 'Cinema Mode',
        iconKey: 'movie',
        colorHex: 0xFFA855F7,
        isPredefined: true,
        actions: [
          SceneAction(
            id: 'sa_cin_1',
            sceneId: 'scene_cinema',
            deviceId: 'dev_living_light',
            actionType: 'set_brightness',
            parameters: {'brightness': 20, 'colorHex': 0xFFA855F7},
          ),
          SceneAction(
            id: 'sa_cin_2',
            sceneId: 'scene_cinema',
            deviceId: 'dev_living_plug',
            actionType: 'turn_on',
          ),
          SceneAction(
            id: 'sa_cin_3',
            sceneId: 'scene_cinema',
            deviceId: 'dev_kitchen_light',
            actionType: 'turn_off',
          ),
        ],
      ),
      const SceneModel(
        id: 'scene_sleep',
        nameAr: 'وضع النوم',
        nameEn: 'Sleep Mode',
        iconKey: 'bedtime',
        colorHex: 0xFF6366F1,
        isPredefined: true,
        actions: [
          SceneAction(
            id: 'sa_slp_1',
            sceneId: 'scene_sleep',
            deviceId: 'dev_living_light',
            actionType: 'turn_off',
          ),
          SceneAction(
            id: 'sa_slp_2',
            sceneId: 'scene_sleep',
            deviceId: 'dev_bedroom_light',
            actionType: 'turn_off',
          ),
          SceneAction(
            id: 'sa_slp_3',
            sceneId: 'scene_sleep',
            deviceId: 'dev_bedroom_ac',
            actionType: 'set_ac_temp',
            parameters: {'targetTemp': 22.0, 'mode': 'eco'},
          ),
          SceneAction(
            id: 'sa_slp_4',
            sceneId: 'scene_sleep',
            deviceId: 'dev_garage_lock',
            actionType: 'lock',
          ),
        ],
      ),
      const SceneModel(
        id: 'scene_away',
        nameAr: 'وضع الخروج',
        nameEn: 'Away Mode',
        iconKey: 'shield',
        colorHex: 0xFFF43F5E,
        isPredefined: true,
        actions: [
          SceneAction(
            id: 'sa_awy_1',
            sceneId: 'scene_away',
            deviceId: 'dev_living_light',
            actionType: 'turn_off',
          ),
          SceneAction(
            id: 'sa_awy_2',
            sceneId: 'scene_away',
            deviceId: 'dev_living_ac',
            actionType: 'turn_off',
          ),
          SceneAction(
            id: 'sa_awy_3',
            sceneId: 'scene_away',
            deviceId: 'dev_kitchen_light',
            actionType: 'turn_off',
          ),
          SceneAction(
            id: 'sa_awy_4',
            sceneId: 'scene_away',
            deviceId: 'dev_garage_lock',
            actionType: 'lock',
          ),
          SceneAction(
            id: 'sa_awy_5',
            sceneId: 'scene_away',
            deviceId: 'dev_garage_cam',
            actionType: 'turn_on',
          ),
        ],
      ),
      const SceneModel(
        id: 'scene_morning',
        nameAr: 'صباح الخير',
        nameEn: 'Good Morning',
        iconKey: 'wb_sunny',
        colorHex: 0xFFF59E0B,
        isPredefined: true,
        actions: [
          SceneAction(
            id: 'sa_morn_1',
            sceneId: 'scene_morning',
            deviceId: 'dev_living_light',
            actionType: 'set_brightness',
            parameters: {'brightness': 100, 'colorHex': 0xFFF8FAFC},
          ),
          SceneAction(
            id: 'sa_morn_2',
            sceneId: 'scene_morning',
            deviceId: 'dev_kitchen_plug',
            actionType: 'turn_on',
          ),
          SceneAction(
            id: 'sa_morn_3',
            sceneId: 'scene_morning',
            deviceId: 'dev_terrace_light',
            actionType: 'turn_off',
          ),
        ],
      ),
      const SceneModel(
        id: 'scene_eco',
        nameAr: 'توفير الطاقة',
        nameEn: 'Energy Saving',
        iconKey: 'eco',
        colorHex: 0xFF10B981,
        isPredefined: true,
        actions: [
          SceneAction(
            id: 'sa_eco_1',
            sceneId: 'scene_eco',
            deviceId: 'dev_living_ac',
            actionType: 'set_ac_temp',
            parameters: {'targetTemp': 25.0, 'mode': 'eco'},
          ),
          SceneAction(
            id: 'sa_eco_2',
            sceneId: 'scene_eco',
            deviceId: 'dev_living_light',
            actionType: 'set_brightness',
            parameters: {'brightness': 50},
          ),
          SceneAction(
            id: 'sa_eco_3',
            sceneId: 'scene_eco',
            deviceId: 'dev_kitchen_plug',
            actionType: 'turn_off',
          ),
        ],
      ),
      const SceneModel(
        id: 'scene_night',
        nameAr: 'الوضع الليلي',
        nameEn: 'Night Mode',
        iconKey: 'nights_stay',
        colorHex: 0xFF22D3EE,
        isPredefined: true,
        actions: [
          SceneAction(
            id: 'sa_ngt_1',
            sceneId: 'scene_night',
            deviceId: 'dev_terrace_light',
            actionType: 'turn_on',
          ),
          SceneAction(
            id: 'sa_ngt_2',
            sceneId: 'scene_night',
            deviceId: 'dev_garage_lock',
            actionType: 'lock',
          ),
          SceneAction(
            id: 'sa_ngt_3',
            sceneId: 'scene_night',
            deviceId: 'dev_living_light',
            actionType: 'set_brightness',
            parameters: {'brightness': 35},
          ),
        ],
      ),
    ];

    for (final scene in scenes) {
      await db.insert('scenes', scene.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
      for (final action in scene.actions) {
        await db.insert('scene_actions', action.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }

    // 5. Default 4 Automation Rules
    final rules = [
      const AutomationRule(
        id: 'auto_night_terrace',
        nameAr: 'تشغيل إنارة الطارمة ليلاً',
        nameEn: 'Turn Terrace Lights ON at Night',
        isEnabled: true,
        cooldownSeconds: 120,
        conditions: [
          AutomationCondition(
            id: 'ac_1',
            automationId: 'auto_night_terrace',
            type: 'time_is',
            value: 'night',
          ),
        ],
        actions: [
          AutomationAction(
            id: 'aa_1',
            automationId: 'auto_night_terrace',
            type: 'turn_on',
            targetId: 'dev_terrace_light',
          ),
        ],
      ),
      const AutomationRule(
        id: 'auto_rain_terrace',
        nameAr: 'إطفاء إنارة الطارمة عند المطر',
        nameEn: 'Turn Terrace Lights OFF on Rain',
        isEnabled: true,
        cooldownSeconds: 120,
        conditions: [
          AutomationCondition(
            id: 'ac_2',
            automationId: 'auto_rain_terrace',
            type: 'rain_detected',
            value: 'true',
          ),
        ],
        actions: [
          AutomationAction(
            id: 'aa_2',
            automationId: 'auto_rain_terrace',
            type: 'turn_off',
            targetId: 'dev_terrace_light',
          ),
        ],
      ),
      const AutomationRule(
        id: 'auto_hot_ac',
        nameAr: 'تشغيل المكيف عند تجاوز 30 درجة',
        nameEn: 'Turn AC ON when Temp > 30°C',
        isEnabled: true,
        cooldownSeconds: 180,
        conditions: [
          AutomationCondition(
            id: 'ac_3',
            automationId: 'auto_hot_ac',
            type: 'temperature_gt',
            operatorStr: 'gt',
            value: '30',
          ),
        ],
        actions: [
          AutomationAction(
            id: 'aa_3',
            automationId: 'auto_hot_ac',
            type: 'set_ac_temp',
            targetId: 'dev_living_ac',
            parameters: {'targetTemp': 23.0, 'mode': 'cool'},
          ),
        ],
      ),
      const AutomationRule(
        id: 'auto_nomotion_eco',
        nameAr: 'وضع توفير الطاقة عند غياب الحركة',
        nameEn: 'Energy Saving on No Motion',
        isEnabled: false,
        cooldownSeconds: 300,
        conditions: [
          AutomationCondition(
            id: 'ac_4',
            automationId: 'auto_nomotion_eco',
            type: 'no_motion_minutes',
            operatorStr: 'gte',
            value: '10',
          ),
        ],
        actions: [
          AutomationAction(
            id: 'aa_4',
            automationId: 'auto_nomotion_eco',
            type: 'activate_scene',
            targetId: 'scene_eco',
          ),
        ],
      ),
    ];

    for (final rule in rules) {
      await db.insert('automations', rule.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
      for (final c in rule.conditions) {
        await db.insert('automation_conditions', c.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final a in rule.actions) {
        await db.insert('automation_actions', a.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }

    // 6. Default Schedules
    final schedules = [
      const ScheduleModel(
        id: 'sch_morning',
        nameAr: 'روتين الصباح اليومي',
        nameEn: 'Daily Morning Routine',
        targetType: 'scene',
        targetId: 'scene_morning',
        actionType: 'activate_scene',
        scheduleType: 'daily',
        hour: 7,
        minute: 0,
        isEnabled: true,
      ),
      const ScheduleModel(
        id: 'sch_night_lock',
        nameAr: 'قفل الكراج ليلاً',
        nameEn: 'Night Garage Lock',
        targetType: 'device',
        targetId: 'dev_garage_lock',
        actionType: 'turn_on',
        scheduleType: 'weekly',
        hour: 23,
        minute: 30,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        isEnabled: true,
      ),
    ];

    for (final sch in schedules) {
      await db.insert('schedules', sch.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }

    // 7. Initial Activity & Notification
    await db.insert(
      'activity_logs',
      ActivityLogModel(
        eventType: 'system',
        source: 'simulation',
        descriptionAr: 'تم تشغيل محرك المحاكاة الذكي لـ NEXUS بنجاح',
        descriptionEn: 'NEXUS Smart Home simulation engine initialized',
        createdAt: now,
      ).toMap(),
    );

    await db.insert(
      'notifications',
      NotificationModel(
        titleAr: 'مرحباً بك في NEXUS',
        titleEn: 'Welcome to NEXUS',
        bodyAr: 'جميع الأنظمة والمحاكاة جاهزة. يمكنك التحدث مع AURA في أي وقت.',
        bodyEn: 'All systems & simulation are ready. Talk to AURA anytime.',
        severity: 'info',
        createdAt: now,
      ).toMap(),
    );
  }
}
