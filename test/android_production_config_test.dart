import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_smart_home/core/constants/app_constants.dart';

void main() {
  group('Phase 06.3 Android Production Config', () {
    test('Release mode rejects empty, HTTP, and dev hostnames', () {
      expect(AppConstants.validateBackendUrl('', isRelease: true), isNotNull);
      expect(
        AppConstants.validateBackendUrl('http://api.nexus.example',
            isRelease: true),
        isNotNull,
      );
      expect(
        AppConstants.validateBackendUrl('https://10.0.2.2:3001',
            isRelease: true),
        isNotNull,
      );
      expect(
        AppConstants.validateBackendUrl('https://localhost:3001',
            isRelease: true),
        isNotNull,
      );
      expect(
        AppConstants.validateBackendUrl('https://127.0.0.1:3001',
            isRelease: true),
        isNotNull,
      );
    });

    test('Release mode accepts valid HTTPS production URL', () {
      expect(
        AppConstants.validateBackendUrl('https://api.nexus-home.example',
            isRelease: true),
        isNull,
      );
    });

    test('Development mode allows emulator HTTP 10.0.2.2:3001', () {
      expect(
        AppConstants.validateBackendUrl('http://10.0.2.2:3001',
            isRelease: false),
        isNull,
      );
    });
  });
}
