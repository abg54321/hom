import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nexus_smart_home/core/services/backend_api_service.dart';
import 'package:nexus_smart_home/core/utils/formatters.dart';
import 'package:nexus_smart_home/simulation/weather_engine.dart';

void main() {
  test(
      'WeatherEngine.updateForHour stays bounded and smooth across all 24 hours',
      () {
    final engine = WeatherEngine();
    engine.setCondition(WeatherCondition.sunny);
    for (int hour = 0; hour < 24; hour++) {
      engine.updateForHour(hour);
      final temp = engine.state.outdoorTemp;
      expect(temp, inInclusiveRange(22.5, 33.5),
          reason: 'Unexpected temperature $temp at hour $hour');
    }
  });

  test('NexusFormatters.formatCurrency formats USD and IQD cleanly', () {
    expect(
      NexusFormatters.formatCurrency(12.345, currency: 'USD', isArabic: false),
      '\$12.35',
    );
    expect(
      NexusFormatters.formatCurrency(1500.4, currency: 'IQD', isArabic: true),
      '1500 د.ع',
    );
    expect(
      NexusFormatters.formatCurrency(1500.4, currency: 'IQD', isArabic: false),
      '1500 IQD',
    );
  });

  test(
      'BackendApiService wraps non-JSON 502 HTML responses in BackendApiException',
      () async {
    final mockClient = MockClient(
      (_) async =>
          http.Response('<html><body>502 Bad Gateway</body></html>', 502),
    );
    final api = BackendApiService(
      baseUrl: 'http://127.0.0.1:3001',
      client: mockClient,
    );
    addTearDown(api.close);

    await expectLater(
      () => api.getHealth(),
      throwsA(
        isA<BackendApiException>()
            .having((e) => e.statusCode, 'statusCode', 502),
      ),
    );
  });
}
