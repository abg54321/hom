import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants/app_constants.dart';

class BackendApiException implements Exception {
  final int statusCode;
  final String message;

  const BackendApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

class BackendApiService {
  String baseUrl;
  String? accessToken;
  String? refreshToken;
  Future<bool> Function()? onRefreshToken;
  final http.Client _client;

  BackendApiService({
    required this.baseUrl,
    this.accessToken,
    this.refreshToken,
    this.onRefreshToken,
    http.Client? client,
  }) : _client = client ?? http.Client();

  void close() => _client.close();

  Map<String, String> _headers({bool withAuth = false}) => {
        'Content-Type': 'application/json',
        if (withAuth && accessToken != null && accessToken!.isNotEmpty)
          'Authorization': 'Bearer $accessToken',
      };

  Future<http.Response> _sendOnce(
    String method,
    Uri uri,
    Map<String, String> headers,
    Map<String, dynamic>? body,
  ) {
    switch (method) {
      case 'POST':
        return _client
            .post(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 8));
      case 'PUT':
        return _client
            .put(uri, headers: headers, body: jsonEncode(body ?? {}))
            .timeout(const Duration(seconds: 8));
      case 'DELETE':
        return _client
            .delete(uri, headers: headers)
            .timeout(const Duration(seconds: 8));
      default:
        return _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 8));
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool withAuth = false,
    bool retryOn401 = true,
  }) async {
    final urlError = AppConstants.validateBackendUrl(baseUrl);
    if (urlError != null) {
      throw BackendApiException(0, urlError);
    }
    final uri = Uri.parse('${baseUrl.trim()}$path');
    final headers = _headers(withAuth: withAuth);
    final maxAttempts = method == 'GET' ? 3 : 1;
    late http.Response resp;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        resp = await _sendOnce(method, uri, headers, body);
        break;
      } on TimeoutException {
        if (attempt >= maxAttempts) rethrow;
      } on http.ClientException {
        if (attempt >= maxAttempts) rethrow;
      } on Exception catch (e) {
        if (!e.runtimeType.toString().contains('SocketException') ||
            attempt >= maxAttempts) {
          rethrow;
        }
      }
      await Future.delayed(Duration(milliseconds: 200 * attempt));
    }

    if (resp.statusCode == 401 &&
        withAuth &&
        retryOn401 &&
        onRefreshToken != null) {
      final refreshed = await onRefreshToken!();
      if (refreshed) {
        return _request(
          method,
          path,
          body: body,
          withAuth: true,
          retryOn401: false,
        );
      }
    }

    Map<String, dynamic> decoded = <String, dynamic>{};
    if (resp.body.isNotEmpty) {
      try {
        final raw = jsonDecode(resp.body);
        if (raw is Map<String, dynamic>) {
          decoded = raw;
        }
      } catch (_) {
        if (resp.statusCode >= 400) {
          throw BackendApiException(resp.statusCode, 'HTTP ${resp.statusCode}');
        }
      }
    }

    if (resp.statusCode >= 400) {
      throw BackendApiException(
        resp.statusCode,
        decoded['error'] as String? ?? 'HTTP ${resp.statusCode}',
      );
    }
    return decoded;
  }

  Future<Map<String, dynamic>> getHealth() => _request('GET', '/api/health');

  Future<Map<String, dynamic>> getSystemStatus() =>
      _request('GET', '/api/system/status');

  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
    String? city,
  }) =>
      _request('POST', '/api/auth/register', body: {
        'name': name,
        'email': email,
        'password': password,
        if (city != null && city.isNotEmpty) 'city': city,
      });

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) =>
      _request('POST', '/api/auth/login', body: {
        'email': email,
        'password': password,
      });

  Future<Map<String, dynamic>> refresh(String token) =>
      _request('POST', '/api/auth/refresh', body: {'refreshToken': token});

  Future<void> logout(String? token) async {
    await _request('POST', '/api/auth/logout', body: {'refreshToken': token});
  }

  Future<Map<String, dynamic>> getProfile() =>
      _request('GET', '/api/auth/profile', withAuth: true);

  Future<Map<String, dynamic>> getCurrentWeather({
    double? lat,
    double? lon,
    String? city,
  }) {
    final params = <String, String>{};
    if (lat != null && lon != null) {
      params['lat'] = lat.toString();
      params['lon'] = lon.toString();
    }
    if (city != null && city.trim().isNotEmpty) {
      params['city'] = city.trim();
    }
    final query = Uri(queryParameters: params).query;
    return _request('GET', '/api/weather/current?$query');
  }

  Future<Map<String, dynamic>> getWeatherForecast({
    double? lat,
    double? lon,
    String? city,
  }) {
    final params = <String, String>{};
    if (lat != null && lon != null) {
      params['lat'] = lat.toString();
      params['lon'] = lon.toString();
    }
    if (city != null && city.trim().isNotEmpty) {
      params['city'] = city.trim();
    }
    final query = Uri(queryParameters: params).query;
    return _request('GET', '/api/weather/forecast?$query');
  }

  Future<Map<String, dynamic>> getDashboardSummary() =>
      _request('GET', '/api/dashboard/summary', withAuth: true);

  Future<Map<String, dynamic>> getDevices() =>
      _request('GET', '/api/devices', withAuth: true);

  Future<Map<String, dynamic>> createDevice(Map<String, dynamic> payload) =>
      _request('POST', '/api/devices', body: payload, withAuth: true);

  Future<Map<String, dynamic>> updateDevice(
          String id, Map<String, dynamic> payload) =>
      _request('PUT', '/api/devices/$id', body: payload, withAuth: true);

  Future<Map<String, dynamic>> deleteDevice(String id) =>
      _request('DELETE', '/api/devices/$id', withAuth: true);

  Future<Map<String, dynamic>> recordReading(Map<String, dynamic> payload) =>
      _request('POST', '/api/devices/readings', body: payload, withAuth: true);

  Future<Map<String, dynamic>> getReadings(String deviceId) =>
      _request('GET', '/api/devices/$deviceId/readings', withAuth: true);

  Future<Map<String, dynamic>> getSettings() =>
      _request('GET', '/api/settings', withAuth: true);

  Future<Map<String, dynamic>> updateSettings(Map<String, dynamic> payload) =>
      _request('PUT', '/api/settings', body: payload, withAuth: true);

  Future<Map<String, dynamic>> sendDeviceCommand(
    String deviceId,
    String command, {
    Map<String, dynamic> params = const {},
  }) =>
      _request(
        'POST',
        '/api/devices/$deviceId/command',
        body: {'command': command, 'params': params},
        withAuth: true,
      );

  Future<Map<String, dynamic>> updateDeviceSource(
          String deviceId, String sourceMode) =>
      _request(
        'POST',
        '/api/devices/$deviceId/source',
        body: {'source_mode': sourceMode},
        withAuth: true,
      );

  Future<Map<String, dynamic>> runBackendScene(String scene) => _request(
        'POST',
        '/api/automations/scene',
        body: {'scene': scene},
        withAuth: true,
      );

  Future<Map<String, dynamic>> getDevStatus() =>
      _request('GET', '/api/dev/status', withAuth: true);

  Future<Map<String, dynamic>> startBackendSim() =>
      _request('POST', '/api/dev/simulation/start', withAuth: true);

  Future<Map<String, dynamic>> stopBackendSim() =>
      _request('POST', '/api/dev/simulation/stop', withAuth: true);

  Future<Map<String, dynamic>> tickBackendSim() =>
      _request('POST', '/api/dev/simulation/tick', withAuth: true);

  Future<Map<String, dynamic>> getMqttMessages() =>
      _request('GET', '/api/dev/mqtt/messages', withAuth: true);

  Future<Map<String, dynamic>> getSimulationLogs() =>
      _request('GET', '/api/dev/simulation/logs', withAuth: true);

  Future<Map<String, dynamic>> sendAuraMessage(String message) => _request(
        'POST',
        '/api/aura/message',
        body: {'message': message},
        withAuth: true,
      );

  Future<Map<String, dynamic>> confirmAuraAction(
          Map<String, dynamic> pendingAction) =>
      _request(
        'POST',
        '/api/aura/confirm',
        body: {'pendingAction': pendingAction},
        withAuth: true,
      );

  Future<Map<String, dynamic>> getAuraSuggestions() =>
      _request('GET', '/api/aura/suggestions', withAuth: true);

  Future<Map<String, dynamic>> clearAuraHistory() =>
      _request('DELETE', '/api/aura/history', withAuth: true);

  Future<Map<String, dynamic>> respondAuraSuggestion(
          String id, String decision) =>
      _request(
        'POST',
        '/api/aura/suggestions/$id/respond',
        body: {'decision': decision},
        withAuth: true,
      );

  Future<Map<String, dynamic>> getAiDevConfig() =>
      _request('GET', '/api/dev/ai/config', withAuth: true);

  Future<Map<String, dynamic>> updateAiDevConfig({String? model}) => _request(
        'PUT',
        '/api/dev/ai/config',
        body: {if (model != null) 'model': model},
        withAuth: true,
      );

  Future<Map<String, dynamic>> testOpenRouterConnection() =>
      _request('POST', '/api/dev/ai/test-connection', withAuth: true);

  Future<Map<String, dynamic>> getAiDevLogs() =>
      _request('GET', '/api/dev/ai/logs', withAuth: true);

  Future<Map<String, dynamic>> getDevMonitoring() =>
      _request('GET', '/api/dev/monitoring', withAuth: true);

  Future<Map<String, dynamic>> createDevBackup() =>
      _request('POST', '/api/dev/backup', withAuth: true);

  // Direct Arduino hardware bridge endpoints (work without cloud login)
  Future<Map<String, dynamic>> getArduinoSensors({bool fresh = false}) =>
      _request('GET', '/api/arduino/sensors${fresh ? '?fresh=1' : ''}');

  Future<Map<String, dynamic>> sendDirectArduinoCommand(
    String deviceId,
    String command, {
    Map<String, dynamic> params = const {},
  }) =>
      _request(
        'POST',
        '/api/arduino/command',
        body: {'deviceId': deviceId, 'command': command, 'params': params},
        withAuth: false,
      );

  Future<Map<String, dynamic>> setArduinoAll(bool on) =>
      _request('POST', '/api/arduino/all', body: {'on': on});

  Future<Map<String, dynamic>> setArduinoRelayMode(bool activeLow) => _request(
        'POST',
        '/api/arduino/mode',
        body: {'mode': activeLow ? 'ACTIVE_LOW' : 'ACTIVE_HIGH'},
      );
}
