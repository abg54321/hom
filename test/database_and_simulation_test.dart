import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_smart_home/core/database/database_helper.dart';
import 'package:nexus_smart_home/core/services/ai_client_service.dart';
import 'package:nexus_smart_home/models/room_model.dart';
import 'package:nexus_smart_home/repositories/activity_repository.dart';
import 'package:nexus_smart_home/repositories/automation_repository.dart';
import 'package:nexus_smart_home/repositories/device_repository.dart';
import 'package:nexus_smart_home/repositories/energy_repository.dart';
import 'package:nexus_smart_home/repositories/notification_repository.dart';
import 'package:nexus_smart_home/repositories/room_repository.dart';
import 'package:nexus_smart_home/repositories/scene_repository.dart';
import 'package:nexus_smart_home/repositories/schedule_repository.dart';
import 'package:nexus_smart_home/repositories/sensor_repository.dart';
import 'package:nexus_smart_home/simulation/simulation_engine.dart';
import 'package:nexus_smart_home/simulation/weather_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late SimulationEngine engine;
  late RoomRepository roomRepo;
  late DeviceRepository deviceRepo;
  late SensorRepository sensorRepo;
  late AutomationRepository automationRepo;
  late SceneRepository sceneRepo;
  late ScheduleRepository scheduleRepo;
  late ActivityRepository activityRepo;
  late EnergyRepository energyRepo;
  late NotificationRepository notificationRepo;
  late WeatherEngine weatherEngine;

  setUp(() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await DatabaseHelper.instance.initForTesting(db);

    roomRepo = RoomRepository();
    deviceRepo = DeviceRepository();
    sensorRepo = SensorRepository();
    automationRepo = AutomationRepository();
    sceneRepo = SceneRepository();
    scheduleRepo = ScheduleRepository();
    activityRepo = ActivityRepository();
    energyRepo = EnergyRepository();
    notificationRepo = NotificationRepository();
    weatherEngine = WeatherEngine();

    engine = SimulationEngine(
      roomRepo: roomRepo,
      deviceRepo: deviceRepo,
      sensorRepo: sensorRepo,
      automationRepo: automationRepo,
      sceneRepo: sceneRepo,
      scheduleRepo: scheduleRepo,
      activityRepo: activityRepo,
      energyRepo: energyRepo,
      notificationRepo: notificationRepo,
      weatherEngine: weatherEngine,
    );
  });

  tearDown(() async {
    engine.stop();
    await DatabaseHelper.instance.close();
  });

  test('Database seeds 5 rooms, 12 devices, 6 scenes, and 4 automations',
      () async {
    final rooms = await roomRepo.getAll();
    final devices = await deviceRepo.getAll();
    final scenes = await sceneRepo.getAll();
    final automations = await automationRepo.getAll();

    expect(rooms.length, 5);
    expect(devices.length, 12);
    expect(scenes.length, 6);
    expect(automations.length, 4);
  });

  test('Room CRUD persists to SQLite', () async {
    await roomRepo.upsert(const RoomModel(
      id: 'room_office',
      nameAr: 'المكتب',
      nameEn: 'Office',
      iconKey: 'living',
    ));
    var rooms = await roomRepo.getAll();
    expect(rooms.any((r) => r.id == 'room_office'), true);

    await roomRepo.delete('room_office');
    rooms = await roomRepo.getAll();
    expect(rooms.any((r) => r.id == 'room_office'), false);
  });

  test('Simulation tick updates sensors and records energy', () async {
    final beforeEnergy = await energyRepo.getRecent();
    await engine.tick();
    final afterEnergy = await energyRepo.getRecent();
    expect(afterEnergy.length, greaterThan(beforeEnergy.length));

    final readings = await sensorRepo.getReadings('sen_temp_home');
    expect(readings.isNotEmpty, true);
  });

  test('Automation turns terrace lights OFF when rain is detected', () async {
    // Turn terrace light ON first
    final devices = await deviceRepo.getAll();
    final terraceLight = devices.firstWhere((d) => d.id == 'dev_terrace_light');
    await deviceRepo.upsert(terraceLight.copyWith(isOn: true, powerWatts: 24));

    // Trigger rain and run simulation tick
    weatherEngine.setCondition(WeatherCondition.rainy);
    await engine.tick();

    final updated = (await deviceRepo.getAll())
        .firstWhere((d) => d.id == 'dev_terrace_light');
    expect(updated.isOn, false);
  });

  test('Scene activation executes multiple device actions', () async {
    await engine.activateScene('scene_cinema');
    final devices = await deviceRepo.getAll();
    final livingLight = devices.firstWhere((d) => d.id == 'dev_living_light');
    final kitchenLight = devices.firstWhere((d) => d.id == 'dev_kitchen_light');

    expect(livingLight.isOn, true);
    expect(livingLight.brightness, 20);
    expect(kitchenLight.isOn, false);
  });

  test('AURA AI offline fallback handles Arabic terrace command', () async {
    final aiClient = AiClientService(
      roomRepo: roomRepo,
      deviceRepo: deviceRepo,
      sensorRepo: sensorRepo,
      sceneRepo: sceneRepo,
      automationRepo: automationRepo,
      energyRepo: energyRepo,
      activityRepo: activityRepo,
      simulationEngine: engine,
    );

    final res = await aiClient.sendMessage(
      backendUrl: 'http://127.0.0.1:59999', // unreachable -> offline fallback
      message: 'شغل كلوبات الطارمة',
      isArabic: true,
    );
    expect(res.provider, 'offline_fallback');
    final terraceLight = (await deviceRepo.getAll())
        .firstWhere((d) => d.id == 'dev_terrace_light');
    expect(terraceLight.isOn, true);
  });
}
