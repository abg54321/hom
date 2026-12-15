import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../models/activity_log_model.dart';
import '../../models/automation_model.dart';
import '../../models/device_model.dart';
import '../../repositories/activity_repository.dart';
import '../../repositories/automation_repository.dart';
import '../../repositories/device_repository.dart';
import '../../repositories/energy_repository.dart';
import '../../repositories/room_repository.dart';
import '../../repositories/scene_repository.dart';
import '../../repositories/sensor_repository.dart';
import '../../simulation/simulation_engine.dart';

class AiBackendStatus {
  final bool reachable;
  final String provider; // openrouter | local_mock | offline_fallback
  final String? model;

  const AiBackendStatus({
    required this.reachable,
    required this.provider,
    this.model,
  });
}

class AiResponse {
  final String reply;
  final String provider;
  final List<String> executedTools;
  final bool requiresConfirmation;
  final Map<String, dynamic>? pendingAction;

  const AiResponse({
    required this.reply,
    required this.provider,
    this.executedTools = const [],
    this.requiresConfirmation = false,
    this.pendingAction,
  });
}

class AiClientService {
  final RoomRepository roomRepo;
  final DeviceRepository deviceRepo;
  final SensorRepository sensorRepo;
  final SceneRepository sceneRepo;
  final AutomationRepository automationRepo;
  final EnergyRepository energyRepo;
  final ActivityRepository activityRepo;
  final SimulationEngine simulationEngine;

  AiClientService({
    required this.roomRepo,
    required this.deviceRepo,
    required this.sensorRepo,
    required this.sceneRepo,
    required this.automationRepo,
    required this.energyRepo,
    required this.activityRepo,
    required this.simulationEngine,
  });

  Future<AiBackendStatus> checkHealth(String backendUrl) async {
    try {
      final resp = await http
          .get(Uri.parse('$backendUrl/api/health'))
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return AiBackendStatus(
          reachable: true,
          provider: data['aiProvider'] as String? ?? 'local_mock',
          model: data['model'] as String?,
        );
      }
    } catch (_) {}
    return const AiBackendStatus(
      reachable: false,
      provider: 'offline_fallback',
    );
  }

  Future<AiResponse> sendMessage({
    required String backendUrl,
    required String message,
    required bool isArabic,
    List<Map<String, String>> history = const [],
  }) async {
    final homeContext = await _buildHomeContext();

    try {
      final resp = await http
          .post(
            Uri.parse('$backendUrl/api/ai/chat'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'message': message,
              'language': isArabic ? 'ar' : 'en',
              'history': history,
              'context': homeContext,
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final toolCalls = (data['toolCalls'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        final executed = <String>[];
        bool needsConfirm = false;
        Map<String, dynamic>? pending;

        for (final call in toolCalls) {
          final toolName = call['name'] as String;
          final args = (call['arguments'] as Map<String, dynamic>?) ?? {};
          final result = await _executeAuthorizedTool(toolName, args);
          executed.add(toolName);
          if (result['requiresConfirmation'] == true) {
            needsConfirm = true;
            pending = call;
          }
        }

        return AiResponse(
          reply: data['reply'] as String? ?? '',
          provider: data['provider'] as String? ?? 'openrouter',
          executedTools: executed,
          requiresConfirmation: needsConfirm,
          pendingAction: pending,
        );
      }
    } catch (_) {
      // Fallback to local intelligent Arabic/English NLU parser when backend is unreachable
    }

    return _localOfflineAssistant(message, isArabic);
  }

  Future<Map<String, dynamic>> _buildHomeContext() async {
    final rooms = await roomRepo.getAll();
    final devices = await deviceRepo.getAll();
    final sensors = await sensorRepo.getAll();
    final scenes = await sceneRepo.getAll();
    final totalWatts = devices.fold<double>(0, (s, d) => s + d.powerWatts);

    return {
      'rooms': rooms
          .map((r) => {
                'id': r.id,
                'nameAr': r.nameAr,
                'nameEn': r.nameEn,
                'temperature': r.temperature,
                'humidity': r.humidity,
              })
          .toList(),
      'devices': devices
          .map((d) => {
                'id': d.id,
                'roomId': d.roomId,
                'nameAr': d.nameAr,
                'nameEn': d.nameEn,
                'type': d.type.name,
                'isOn': d.isOn,
                'powerWatts': d.powerWatts,
                'state': d.state,
              })
          .toList(),
      'sensors': sensors
          .map((s) => {
                'id': s.id,
                'type': s.type.name,
                'value': s.value,
                'unit': s.unit,
              })
          .toList(),
      'scenes': scenes
          .map((s) => {'id': s.id, 'nameAr': s.nameAr, 'nameEn': s.nameEn})
          .toList(),
      'totalWatts': totalWatts,
      'weather': simulationEngine.snapshot.weather.condition.name,
    };
  }

  /// Validates and executes authorized tools only (no arbitrary SQL or shell).
  Future<Map<String, dynamic>> _executeAuthorizedTool(
    String name,
    Map<String, dynamic> args,
  ) async {
    switch (name) {
      case 'get_home_status':
        return await _buildHomeContext();
      case 'get_room_devices':
        final roomId = args['room_id'] as String? ?? '';
        final devs = await deviceRepo.getByRoom(roomId);
        return {'devices': devs.map((d) => d.toMap()).toList()};
      case 'get_sensor_readings':
        final sensors = await sensorRepo.getAll();
        return {'sensors': sensors.map((s) => s.toMap()).toList()};
      case 'control_device':
        final deviceId = args['device_id'] as String?;
        final action = args['action'] as String?;
        final params = (args['parameters'] as Map<String, dynamic>?) ?? {};
        if (deviceId == null || action == null) {
          return {'error': 'Invalid device_id or action'};
        }
        final devices = await deviceRepo.getAll();
        final idx = devices.indexWhere((d) => d.id == deviceId);
        if (idx == -1) return {'error': 'Device not found'};
        final dev = devices[idx];

        // Sensitive operation guard: unlocking smart lock requires confirmation unless confirmed
        if (dev.type == DeviceType.lock &&
            action == 'unlock' &&
            args['confirmed'] != true) {
          return {'requiresConfirmation': true, 'device': dev.nameAr};
        }

        await _applyDeviceAction(dev, action, params);
        return {'ok': true, 'deviceId': deviceId, 'action': action};
      case 'activate_scene':
        final sceneId = args['scene_id'] as String?;
        if (sceneId == null) return {'error': 'Missing scene_id'};
        await simulationEngine.activateScene(sceneId, source: 'aura_ai');
        return {'ok': true, 'sceneId': sceneId};
      case 'get_energy_report':
        final kwh = await energyRepo.getTotalKwhSince(
          DateTime.now().subtract(const Duration(days: 1)),
        );
        return {'dailyKwh': kwh};
      case 'create_automation':
        final id = 'auto_ai_${DateTime.now().millisecondsSinceEpoch}';
        final nameAr = args['name_ar'] as String? ?? 'أتمتة AURA';
        final nameEn = args['name_en'] as String? ?? 'AURA Automation';
        final condType = args['condition_type'] as String? ?? 'rain_detected';
        final condVal = args['condition_value']?.toString() ?? 'true';
        final actType = args['action_type'] as String? ?? 'turn_off';
        final targetId = args['target_id'] as String? ?? 'dev_terrace_light';
        await automationRepo.upsert(
          AutomationRule(
            id: id,
            nameAr: nameAr,
            nameEn: nameEn,
            isEnabled: true,
            conditions: [
              AutomationCondition(
                id: 'c_$id',
                automationId: id,
                type: condType,
                value: condVal,
              ),
            ],
            actions: [
              AutomationAction(
                id: 'a_$id',
                automationId: id,
                type: actType,
                targetId: targetId,
              ),
            ],
          ),
        );
        await activityRepo.add(
          ActivityLogModel(
            eventType: 'ai',
            source: 'aura_ai',
            descriptionAr: 'أنشأت AURA قاعدة أتمتة: $nameAr',
            descriptionEn: 'AURA created automation: $nameEn',
            createdAt: DateTime.now(),
          ),
        );
        return {'ok': true, 'automationId': id};
      case 'get_activity_logs':
        final limit = (args['limit'] as num?)?.toInt() ?? 10;
        final logs = await activityRepo.getRecent(limit: limit);
        return {'logs': logs.map((l) => l.toMap()).toList()};
      default:
        return {'error': 'Unauthorized or unknown tool: $name'};
    }
  }

  Future<void> confirmAndExecutePending(Map<String, dynamic> pending) async {
    final name = pending['name'] as String;
    final args = Map<String, dynamic>.from(
        (pending['arguments'] as Map<String, dynamic>?) ?? {});
    args['confirmed'] = true;
    await _executeAuthorizedTool(name, args);
  }

  Future<void> _applyDeviceAction(
    DeviceModel dev,
    String action,
    Map<String, dynamic> params,
  ) async {
    final state = Map<String, dynamic>.from(dev.state);
    bool isOn = dev.isOn;

    switch (action) {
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
        state['brightness'] = (params['brightness'] as num?)?.toInt() ?? 80;
        break;
      case 'set_ac_temp':
        isOn = true;
        state['targetTemp'] =
            (params['targetTemp'] as num?)?.toDouble() ?? 24.0;
        if (params['mode'] != null) state['mode'] = params['mode'];
        break;
    }

    final updated =
        dev.copyWith(isOn: isOn, state: state, updatedAt: DateTime.now());
    final finalDev = updated.copyWith(
      powerWatts: SimulationEngine.computeDeviceWatts(updated),
    );
    await deviceRepo.upsert(finalDev);
    await activityRepo.add(
      ActivityLogModel(
        eventType: 'ai',
        source: 'aura_ai',
        descriptionAr: 'نفذت AURA ($action) على ${dev.nameAr}',
        descriptionEn: 'AURA executed $action on ${dev.nameEn}',
        deviceId: dev.id,
        roomId: dev.roomId,
        createdAt: DateTime.now(),
      ),
    );
    simulationEngine.onDataChanged?.call();
  }

  /// Offline Arabic & English command handler when Node.js server is not running.
  Future<AiResponse> _localOfflineAssistant(String msg, bool isArabic) async {
    final text = msg.trim().toLowerCase();

    if (text.contains('طارمة') || text.contains('terrace')) {
      final turnOff =
          text.contains('طفي') || text.contains('طف') || text.contains('off');
      if (text.contains('مطر') || text.contains('rain')) {
        await _executeAuthorizedTool('create_automation', {
          'name_ar': 'إطفاء إنارة الطارمة عند المطر (AURA)',
          'name_en': 'Turn Terrace Light OFF on Rain',
          'condition_type': 'rain_detected',
          'condition_value': 'true',
          'action_type': 'turn_off',
          'target_id': 'dev_terrace_light',
        });
        return AiResponse(
          reply: isArabic
              ? 'تم إنشاء قاعدة أتمتة: إذا هطل المطر سيتم إطفاء كلوبات الطارمة تلقائياً.'
              : 'Automation created: Terrace lights will turn OFF when rain is detected.',
          provider: 'offline_fallback',
          executedTools: const ['create_automation'],
        );
      }
      await _executeAuthorizedTool('control_device', {
        'device_id': 'dev_terrace_light',
        'action': turnOff ? 'turn_off' : 'turn_on',
      });
      return AiResponse(
        reply: isArabic
            ? (turnOff
                ? 'تم إطفاء كلوبات الطارمة.'
                : 'تم تشغيل كلوبات الطارمة.')
            : (turnOff
                ? 'Terrace lights turned OFF.'
                : 'Terrace lights turned ON.'),
        provider: 'offline_fallback',
        executedTools: const ['control_device'],
      );
    }

    if (text.contains('مطبخ') || text.contains('kitchen')) {
      final devices = await deviceRepo.getByRoom('room_kitchen');
      for (final d in devices) {
        await _applyDeviceAction(d, 'turn_off', {});
      }
      return AiResponse(
        reply: isArabic
            ? 'تم إطفاء جميع أجهزة المطبخ.'
            : 'All kitchen devices have been turned OFF.',
        provider: 'offline_fallback',
        executedTools: const ['control_device'],
      );
    }

    if (text.contains('مكيف') || text.contains('ac')) {
      final match = RegExp(r'\d{2}').firstMatch(text);
      final temp = match != null ? double.parse(match.group(0)!) : 24.0;
      await _executeAuthorizedTool('control_device', {
        'device_id': 'dev_living_ac',
        'action': 'set_ac_temp',
        'parameters': {'targetTemp': temp},
      });
      return AiResponse(
        reply: isArabic
            ? 'تم تشغيل المكيف وضبط درجة الحرارة على ${temp.toStringAsFixed(0)}°C.'
            : 'Air conditioner turned ON at ${temp.toStringAsFixed(0)}°C.',
        provider: 'offline_fallback',
        executedTools: const ['control_device'],
      );
    }

    if (text.contains('سينما') || text.contains('cinema')) {
      await _executeAuthorizedTool(
          'activate_scene', {'scene_id': 'scene_cinema'});
      return AiResponse(
        reply: isArabic ? 'تم تفعيل وضع السينما.' : 'Cinema mode activated.',
        provider: 'offline_fallback',
        executedTools: const ['activate_scene'],
      );
    }

    if (text.contains('حرارة') || text.contains('temperature')) {
      final rooms = await roomRepo.getAll();
      final bedroom = rooms.firstWhere((r) => r.id == 'room_bedroom',
          orElse: () => rooms.first);
      return AiResponse(
        reply: isArabic
            ? 'درجة حرارة ${bedroom.nameAr} الحالية هي ${bedroom.temperature.toStringAsFixed(1)}°C.'
            : 'Current ${bedroom.nameEn} temperature is ${bedroom.temperature.toStringAsFixed(1)}°C.',
        provider: 'offline_fallback',
        executedTools: const ['get_home_status'],
      );
    }

    if (text.contains('كهرباء') ||
        text.contains('استهلاك') ||
        text.contains('energy')) {
      final devices = await deviceRepo.getAll();
      final watts = devices.fold<double>(0, (s, d) => s + d.powerWatts);
      final kwh = await energyRepo.getTotalKwhSince(
        DateTime.now().subtract(const Duration(days: 1)),
      );
      return AiResponse(
        reply: isArabic
            ? 'الاستهلاك الحالي ${watts.toStringAsFixed(0)} واط، وإجمالي اليوم ${kwh.toStringAsFixed(2)} كيلوواط/ساعة.'
            : 'Current power is ${watts.toStringAsFixed(0)} W, daily total is ${kwh.toStringAsFixed(2)} kWh.',
        provider: 'offline_fallback',
        executedTools: const ['get_energy_report'],
      );
    }

    if (text.contains('مشتغل') ||
        text.contains('active') ||
        text.contains('devices')) {
      final devices = await deviceRepo.getAll();
      final active = devices.where((d) => d.isOn).toList();
      final names = active.map((d) => d.localizedName(isArabic)).join('، ');
      return AiResponse(
        reply: isArabic
            ? 'الأجهزة المشتغلة حالياً (${active.length}): $names'
            : 'Active devices (${active.length}): $names',
        provider: 'offline_fallback',
        executedTools: const ['get_home_status'],
      );
    }

    return AiResponse(
      reply: isArabic
          ? 'أنا AURA، مساعدتك الذكية. جربي مثلاً: "شغل كلوبات الطارمة" أو "فعل وضع السينما" أو "شكد استهلاك الكهرباء اليوم؟".'
          : 'I am AURA, your smart home assistant. Try "Turn terrace lights ON", "Activate cinema mode", or "What is today\'s energy usage?".',
      provider: 'offline_fallback',
    );
  }
}
