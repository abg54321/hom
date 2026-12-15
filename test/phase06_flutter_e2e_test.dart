import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_smart_home/core/services/backend_api_service.dart';

void main() {
  late HttpServer mockServer;
  late BackendApiService api;

  setUpAll(() async {
    mockServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    mockServer.listen((HttpRequest req) async {
      final path = req.uri.path;
      req.response.headers.contentType = ContentType.json;

      if (path == '/api/auth/login' && req.method == 'POST') {
        req.response.statusCode = 200;
        req.response.write(jsonEncode({
          'accessToken': 'test_jwt_token',
          'refreshToken': 'test_refresh_token',
          'user': {'id': 'u1', 'name': 'Test User', 'email': 'u@nexus.local'},
        }));
      } else if (path == '/api/devices' && req.method == 'GET') {
        req.response.statusCode = 200;
        req.response.write(jsonEncode({
          'devices': [
            {
              'id': 'dev_1',
              'name_ar': 'ضوء الصالة',
              'name_en': 'Living Light',
              'source_mode': 'real',
              'is_verified': true,
              'is_online': true,
              'is_on': false,
            },
            {
              'id': 'dev_offline',
              'name_ar': 'مقبس مقطوع',
              'name_en': 'Offline Plug',
              'source_mode': 'offline',
              'is_verified': false,
              'is_online': false,
              'is_on': false,
            },
          ],
        }));
      } else if (path == '/api/devices/dev_1/readings' && req.method == 'GET') {
        req.response.statusCode = 200;
        req.response.write(jsonEncode({
          'readings': [
            {
              'reading_type': 'temperature',
              'reading_value': 24.5,
              'unit': 'C',
              'data_source': 'real',
            },
          ],
        }));
      } else if (path == '/api/devices/dev_1/command' && req.method == 'POST') {
        req.response.statusCode = 200;
        req.response.write(jsonEncode({
          'device': {'id': 'dev_1', 'is_on': true, 'is_online': true},
        }));
      } else if (path == '/api/devices/dev_offline/command' &&
          req.method == 'POST') {
        req.response.statusCode = 409;
        req.response
            .write(jsonEncode({'error': 'Device is currently offline'}));
      } else if (path == '/api/aura/message' && req.method == 'POST') {
        req.response.statusCode = 200;
        req.response.write(jsonEncode({
          'reply': 'تم تشغيل ضوء الصالة بنجاح.',
          'provider': 'iraqi_nlu',
          'executionStatus': 'executed',
        }));
      } else {
        req.response.statusCode = 404;
        req.response.write(jsonEncode({'error': 'Not found'}));
      }
      await req.response.close();
    });

    api = BackendApiService(
      baseUrl: 'http://127.0.0.1:${mockServer.port}',
    );
  });

  tearDownAll(() async {
    await mockServer.close(force: true);
  });

  group('Phase 06.4 Flutter E2E Flows', () {
    test('1. Login stores token & authenticates client', () async {
      final res = await api.login(email: 'u@nexus.local', password: 'pw');
      expect(res['accessToken'], 'test_jwt_token');
      api.accessToken = res['accessToken'] as String;
    });

    test('2. Displays devices and states from Backend', () async {
      final res = await api.getDevices();
      final devices = res['devices'] as List<dynamic>;
      expect(devices.length, 2);
      expect(devices.first['is_verified'], true);
      expect(devices.last['is_online'], false);
    });

    test('3. Displays sensor readings from Backend', () async {
      final res = await api.getReadings('dev_1');
      final readings = res['readings'] as List<dynamic>;
      expect(readings.first['reading_type'], 'temperature');
      expect(readings.first['reading_value'], 24.5);
    });

    test('4. Controls online verified device', () async {
      final res = await api.sendDeviceCommand('dev_1', 'turn_on');
      expect(res['device']['is_on'], true);
    });

    test('5. AURA chat returns Arabic execution reply', () async {
      final res = await api.sendAuraMessage('شغل ضوء الصالة');
      expect(res['reply'], contains('تم تشغيل'));
      expect(res['executionStatus'], 'executed');
    });

    test('6. Offline device command throws BackendApiException(409)', () async {
      expect(
        () => api.sendDeviceCommand('dev_offline', 'turn_on'),
        throwsA(
          isA<BackendApiException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having((e) => e.message, 'message', contains('offline')),
        ),
      );
    });
  });
}
