import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants/app_constants.dart';
import '../core/services/ai_client_service.dart';
import '../core/services/backend_api_service.dart';
import '../core/services/diagnostics_service.dart';
import '../core/services/voice_service.dart';
import '../models/app_settings_model.dart';
import '../repositories/activity_repository.dart';
import '../repositories/ai_repository.dart';
import '../repositories/automation_repository.dart';
import '../repositories/device_repository.dart';
import '../repositories/energy_repository.dart';
import '../repositories/notification_repository.dart';
import '../repositories/room_repository.dart';
import '../repositories/scene_repository.dart';
import '../repositories/schedule_repository.dart';
import '../repositories/sensor_repository.dart';
import '../repositories/settings_repository.dart';
import '../simulation/simulation_engine.dart';
import '../simulation/weather_engine.dart';

final roomRepoProvider = Provider((_) => RoomRepository());
final deviceRepoProvider = Provider((_) => DeviceRepository());
final sensorRepoProvider = Provider((_) => SensorRepository());
final automationRepoProvider = Provider((_) => AutomationRepository());
final sceneRepoProvider = Provider((_) => SceneRepository());
final scheduleRepoProvider = Provider((_) => ScheduleRepository());
final activityRepoProvider = Provider((_) => ActivityRepository());
final energyRepoProvider = Provider((_) => EnergyRepository());
final notificationRepoProvider = Provider((_) => NotificationRepository());
final aiRepoProvider = Provider((_) => AiRepository());
final settingsRepoProvider = Provider((_) => SettingsRepository());

final weatherEngineProvider = Provider((_) => WeatherEngine());
final voiceServiceProvider = Provider((_) => VoiceService());
final diagnosticsServiceProvider = Provider((_) => DiagnosticsService());

final backendApiProvider = Provider<BackendApiService>((ref) {
  final api = BackendApiService(baseUrl: AppConstants.defaultBackendUrl);
  ref.onDispose(api.close);
  return api;
});

final simulationEngineProvider = Provider<SimulationEngine>((ref) {
  final engine = SimulationEngine(
    roomRepo: ref.read(roomRepoProvider),
    deviceRepo: ref.read(deviceRepoProvider),
    sensorRepo: ref.read(sensorRepoProvider),
    automationRepo: ref.read(automationRepoProvider),
    sceneRepo: ref.read(sceneRepoProvider),
    scheduleRepo: ref.read(scheduleRepoProvider),
    activityRepo: ref.read(activityRepoProvider),
    energyRepo: ref.read(energyRepoProvider),
    notificationRepo: ref.read(notificationRepoProvider),
    weatherEngine: ref.read(weatherEngineProvider),
  );
  ref.onDispose(engine.stop);
  return engine;
});

final aiClientProvider = Provider<AiClientService>((ref) {
  return AiClientService(
    roomRepo: ref.read(roomRepoProvider),
    deviceRepo: ref.read(deviceRepoProvider),
    sensorRepo: ref.read(sensorRepoProvider),
    sceneRepo: ref.read(sceneRepoProvider),
    automationRepo: ref.read(automationRepoProvider),
    energyRepo: ref.read(energyRepoProvider),
    activityRepo: ref.read(activityRepoProvider),
    simulationEngine: ref.read(simulationEngineProvider),
  );
});

class SettingsNotifier extends StateNotifier<AppSettingsModel> {
  final SettingsRepository _repo;
  final BackendApiService _api;

  SettingsNotifier(this._repo, this._api) : super(const AppSettingsModel());

  Future<void> load() async {
    state = await _repo.load();
    _api.baseUrl = state.backendUrl;
  }

  Future<void> update(AppSettingsModel next) async {
    state = next;
    _api.baseUrl = next.backendUrl;
    await _repo.save(next);
  }
}

final settingsProvider =
    StateNotifierProvider<SettingsNotifier, AppSettingsModel>((ref) {
  return SettingsNotifier(
    ref.read(settingsRepoProvider),
    ref.read(backendApiProvider),
  );
});
