import 'package:flutter/foundation.dart';

class AppConstants {
  AppConstants._();

  static const String appName = 'NEXUS';
  static const String projectTitle = 'Nexus Smart Home AI';
  static const String aiName = 'AURA';
  static const String appVersion = '1.0.0+1';
  static const int dbSchemaVersion = 1;
  static const String dbName = 'nexus_smart_home.db';

  static const String _envBackendUrl =
      String.fromEnvironment('BACKEND_URL', defaultValue: '');
  static const String _devDefaultBackendUrl = 'http://10.0.2.2:3001';

  // In release builds, BACKEND_URL must be explicitly provided via --dart-define
  // and must use HTTPS; 10.0.2.2 is strictly for development emulator usage.
  static const String defaultBackendUrl = _envBackendUrl != ''
      ? _envBackendUrl
      : (kReleaseMode ? '' : _devDefaultBackendUrl);

  static String? validateBackendUrl(
    String url, {
    bool isRelease = kReleaseMode,
  }) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      return isRelease
          ? 'BACKEND_URL must be configured via --dart-define=BACKEND_URL=https://... for release builds'
          : 'Backend URL cannot be empty';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return 'Invalid Backend URL format';
    }
    if (isRelease) {
      if (uri.scheme.toLowerCase() != 'https') {
        return 'Production Backend URL must use HTTPS';
      }
      final host = uri.host.toLowerCase();
      if (host == '10.0.2.2' || host == 'localhost' || host == '127.0.0.1') {
        return 'Development host ($host) is not allowed in release builds';
      }
    } else {
      final scheme = uri.scheme.toLowerCase();
      if (scheme != 'http' && scheme != 'https') {
        return 'Backend URL must use HTTP or HTTPS';
      }
    }
    return null;
  }

  static const double defaultElectricityTariff = 0.12; // $/kWh or IQD/unit

  // Simulation speeds
  static const List<int> simulationSpeeds = [1, 2, 5, 10];
}
