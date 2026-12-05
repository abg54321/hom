import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nexus_smart_home/core/services/backend_api_service.dart';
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

void main() {
  group('Phase 4 Network Optimization', () {
    test('GET retries transient ClientException and succeeds on 3rd attempt',
        () async {
      int attempts = 0;
      final client = MockClient((req) async {
        attempts++;
        if (attempts < 3) {
          throw http.ClientException('Transient network drop', req.url);
        }
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      });

      final api = BackendApiService(
        baseUrl: 'http://127.0.0.1:3001',
        client: client,
      );
      final res = await api.getHealth();
      expect(attempts, 3);
      expect(res['status'], 'ok');
      api.close();
    });

    test('POST does NOT auto-retry on transient ClientException', () async {
      int attempts = 0;
      final client = MockClient((req) async {
        attempts++;
        throw http.ClientException('Network interrupted', req.url);
      });

      final api = BackendApiService(
        baseUrl: 'http://127.0.0.1:3001',
        accessToken: 'jwt',
        client: client,
      );
      await expectLater(
        () => api.sendDeviceCommand('dev_1', 'turn_on'),
        throwsA(isA<http.ClientException>()),
      );
      expect(attempts, 1);
      api.close();
    });

    test('401 triggers onRefreshToken and retries once', () async {
      int calls = 0;
      bool refreshed = false;
      final client = MockClient((req) async {
        calls++;
        if (calls == 1) {
          return http.Response(jsonEncode({'error': 'expired'}), 401);
        }
        return http.Response(jsonEncode({'devices': []}), 200);
      });

      final api = BackendApiService(
        baseUrl: 'http://127.0.0.1:3001',
        accessToken: 'old_jwt',
        client: client,
        onRefreshToken: () async {
          refreshed = true;
          return true;
        },
      );
      final res = await api.getDevices();
      expect(refreshed, true);
      expect(calls, 2);
      expect(res['devices'], isEmpty);
      api.close();
    });
  });

  group('Phase 3 Battery Optimization (SimulationEngine pause/resume)', () {
    test('Multiple pause/resume cycles preserve state and toggle status', () {
      final engine = SimulationEngine(
        roomRepo: RoomRepository(),
        deviceRepo: DeviceRepository(),
        sensorRepo: SensorRepository(),
        automationRepo: AutomationRepository(),
        sceneRepo: SceneRepository(),
        scheduleRepo: ScheduleRepository(),
        energyRepo: EnergyRepository(),
        activityRepo: ActivityRepository(),
        notificationRepo: NotificationRepository(),
        weatherEngine: WeatherEngine(),
      );

      expect(engine.status, SimulationStatus.stopped);
      engine.resume();
      expect(engine.status, SimulationStatus.running);

      for (var i = 0; i < 3; i++) {
        engine.pause();
        expect(engine.status, SimulationStatus.paused);
        engine.resume();
        expect(engine.status, SimulationStatus.running);
      }

      engine.stop();
      expect(engine.status, SimulationStatus.stopped);
    });
  });

  group('Phase 2 Memory Optimization (Dialog Controller try/finally)', () {
    testWidgets('BottomSheet controller is disposed cleanly after dismissal',
        (tester) async {
      TextEditingController? capturedCtrl;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  final ctrl = TextEditingController();
                  capturedCtrl = ctrl;
                  try {
                    await showModalBottomSheet<void>(
                      context: context,
                      builder: (ctx) => TextField(controller: ctrl),
                    );
                  } finally {
                    ctrl.dispose();
                  }
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);

      // Dismiss bottom sheet by tapping outside
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(
        () => capturedCtrl!.addListener(() {}),
        throwsFlutterError,
      );
    });
  });
}
