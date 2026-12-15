import 'dart:convert';
import 'dart:math' as math;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import '../core/services/backend_api_service.dart';

enum WeatherCondition {
  sunny,
  cloudy,
  rainy,
  stormy;

  String label(bool isArabic) {
    switch (this) {
      case WeatherCondition.sunny:
        return isArabic ? 'مشمس' : 'Sunny';
      case WeatherCondition.cloudy:
        return isArabic ? 'غائم' : 'Cloudy';
      case WeatherCondition.rainy:
        return isArabic ? 'ممطر' : 'Rainy';
      case WeatherCondition.stormy:
        return isArabic ? 'عاصف' : 'Stormy';
    }
  }
}

class WeatherForecastDay {
  final String date;
  final String condition;
  final double tempMaxC;
  final double tempMinC;

  const WeatherForecastDay({
    required this.date,
    required this.condition,
    required this.tempMaxC,
    required this.tempMinC,
  });
}

class WeatherState {
  final WeatherCondition condition;
  final double outdoorTemp;
  final double outdoorHumidity;
  final double windSpeedKmh;
  final bool isRainDetected;
  final String source; // open_meteo | simulation | unavailable
  final String? cityName;
  final String
      gpsStatus; // granted | denied | denied_forever | service_disabled | unknown
  final bool isStale;
  final String? errorMessage;
  final DateTime? lastUpdatedAt;
  final List<WeatherForecastDay> forecast;

  const WeatherState({
    required this.condition,
    required this.outdoorTemp,
    required this.outdoorHumidity,
    this.windSpeedKmh = 0.0,
    required this.isRainDetected,
    this.source = 'unavailable',
    this.cityName,
    this.gpsStatus = 'unknown',
    this.isStale = false,
    this.errorMessage,
    this.lastUpdatedAt,
    this.forecast = const [],
  });

  WeatherState copyWith({
    WeatherCondition? condition,
    double? outdoorTemp,
    double? outdoorHumidity,
    double? windSpeedKmh,
    bool? isRainDetected,
    String? source,
    String? cityName,
    String? gpsStatus,
    bool? isStale,
    String? errorMessage,
    DateTime? lastUpdatedAt,
    List<WeatherForecastDay>? forecast,
  }) {
    return WeatherState(
      condition: condition ?? this.condition,
      outdoorTemp: outdoorTemp ?? this.outdoorTemp,
      outdoorHumidity: outdoorHumidity ?? this.outdoorHumidity,
      windSpeedKmh: windSpeedKmh ?? this.windSpeedKmh,
      isRainDetected: isRainDetected ?? this.isRainDetected,
      source: source ?? this.source,
      cityName: cityName ?? this.cityName,
      gpsStatus: gpsStatus ?? this.gpsStatus,
      isStale: isStale ?? this.isStale,
      errorMessage: errorMessage,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      forecast: forecast ?? this.forecast,
    );
  }
}

class WeatherEngine {
  WeatherState _state = const WeatherState(
    condition: WeatherCondition.sunny,
    outdoorTemp: 24.0,
    outdoorHumidity: 40.0,
    windSpeedKmh: 0.0,
    isRainDetected: false,
    source: 'unavailable',
  );

  WeatherState get state => _state;

  void setCondition(WeatherCondition condition) {
    final isRain = condition == WeatherCondition.rainy ||
        condition == WeatherCondition.stormy;
    double temp = _state.outdoorTemp;
    double hum = _state.outdoorHumidity;
    switch (condition) {
      case WeatherCondition.sunny:
        temp = 32.0;
        hum = 34.0;
        break;
      case WeatherCondition.cloudy:
        temp = 27.0;
        hum = 48.0;
        break;
      case WeatherCondition.rainy:
        temp = 21.0;
        hum = 78.0;
        break;
      case WeatherCondition.stormy:
        temp = 19.0;
        hum = 86.0;
        break;
    }
    _state = WeatherState(
      condition: condition,
      outdoorTemp: temp,
      outdoorHumidity: hum,
      windSpeedKmh: isRain ? 22.0 : 8.0,
      isRainDetected: isRain,
      source: 'simulation',
      cityName: _state.cityName,
      gpsStatus: _state.gpsStatus,
      lastUpdatedAt: DateTime.now(),
      forecast: _state.forecast,
    );
  }

  void updateForHour(int hour) {
    if (_state.source == 'open_meteo') return;
    final base = _state.isRainDetected ? 20.0 : 28.0;
    final delta = -5.0 * math.cos((hour - 15) / 24.0 * 2 * math.pi);
    final temp = (base - delta).clamp(14.0, 44.0);
    _state = _state.copyWith(
      outdoorTemp: double.parse(temp.toStringAsFixed(1)),
    );
  }

  /// Checks current GPS permission status without prompting.
  Future<String> checkGpsStatus() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return 'service_disabled';
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) return 'denied';
      if (perm == LocationPermission.deniedForever) return 'denied_forever';
      return 'granted';
    } catch (_) {
      return 'unknown';
    }
  }

  /// Resolves GPS coordinates (or manual city) and fetches weather via Backend API (with direct Open-Meteo fallback).
  Future<WeatherState> fetchWeatherByDeviceLocation({
    BackendApiService? backendApi,
    String? manualCity,
  }) async {
    double? lat;
    double? lon;
    String? city = (manualCity != null && manualCity.trim().isNotEmpty)
        ? manualCity.trim()
        : null;
    String gpsStatus = _state.gpsStatus;

    if (city == null) {
      try {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) {
          gpsStatus = 'service_disabled';
        } else {
          var permission = await Geolocator.checkPermission();
          if (permission == LocationPermission.denied) {
            permission = await Geolocator.requestPermission();
          }
          if (permission == LocationPermission.denied) {
            gpsStatus = 'denied';
          } else if (permission == LocationPermission.deniedForever) {
            gpsStatus = 'denied_forever';
          } else {
            gpsStatus = 'granted';
            final pos = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.low,
                timeLimit: Duration(seconds: 7),
              ),
            );
            lat = pos.latitude;
            lon = pos.longitude;
          }
        }
      } catch (_) {
        gpsStatus = 'unknown';
      }
    }

    if (lat == null && lon == null && city == null) {
      _state = _state.copyWith(
        gpsStatus: gpsStatus,
        isStale: _state.lastUpdatedAt != null,
        errorMessage: gpsStatus == 'denied' || gpsStatus == 'denied_forever'
            ? 'تم رفض صلاحية الموقع. فعّل GPS أو اختر المدينة يدوياً.'
            : 'تعذر تحديد الموقع. فعّل GPS أو اختر المدينة يدوياً.',
      );
      return _state;
    }

    // 1. Try Backend /api/weather/current & /api/weather/forecast
    if (backendApi != null) {
      try {
        final cur = await backendApi.getCurrentWeather(
          lat: lat,
          lon: lon,
          city: city,
        );
        final fc = await backendApi.getWeatherForecast(
          lat: lat,
          lon: lon,
          city: city,
        );
        final condStr = cur['condition'] as String? ?? 'sunny';
        final cond = WeatherCondition.values.firstWhere(
          (e) => e.name == condStr,
          orElse: () => WeatherCondition.sunny,
        );
        final days = (fc['days'] as List<dynamic>? ?? []).map((d) {
          final m = d as Map<String, dynamic>;
          return WeatherForecastDay(
            date: m['date'] as String? ?? '',
            condition: m['condition'] as String? ?? 'sunny',
            tempMaxC: (m['tempMaxC'] as num?)?.toDouble() ?? 0,
            tempMinC: (m['tempMinC'] as num?)?.toDouble() ?? 0,
          );
        }).toList();

        _state = WeatherState(
          condition: cond,
          outdoorTemp: (cur['temperatureC'] as num).toDouble(),
          outdoorHumidity: (cur['humidity'] as num).toDouble(),
          windSpeedKmh: (cur['windSpeedKmh'] as num?)?.toDouble() ?? 0.0,
          isRainDetected:
              cond == WeatherCondition.rainy || cond == WeatherCondition.stormy,
          source: 'open_meteo',
          cityName: (cur['city'] as String?) ?? city,
          gpsStatus: gpsStatus,
          isStale: cur['isStale'] == true,
          lastUpdatedAt: DateTime.tryParse(cur['updatedAt'] as String? ?? '') ??
              DateTime.now(),
          forecast: days,
        );
        return _state;
      } catch (_) {
        // Fall through to direct Open-Meteo if backend is offline
      }
    }

    if (lat == null && lon == null && city != null) {
      // Direct Open-Meteo geocoding fallback when backend is unreachable
      try {
        final geoUri = Uri.parse(
          'https://geocoding-api.open-meteo.com/v1/search?name=${Uri.encodeQueryComponent(city)}&count=1&language=en&format=json',
        );
        final geoResp =
            await http.get(geoUri).timeout(const Duration(seconds: 6));
        if (geoResp.statusCode == 200) {
          final geoJson = jsonDecode(geoResp.body) as Map<String, dynamic>;
          final results = geoJson['results'] as List<dynamic>?;
          if (results != null && results.isNotEmpty) {
            final first = results.first as Map<String, dynamic>;
            lat = (first['latitude'] as num?)?.toDouble();
            lon = (first['longitude'] as num?)?.toDouble();
            city = (first['name'] as String?) ?? city;
          }
        }
      } catch (_) {}
    }

    if (lat != null && lon != null) {
      return fetchOpenMeteo(
        lat: lat,
        lon: lon,
        cityName: city,
        gpsStatus: gpsStatus,
      );
    }

    _state = _state.copyWith(
      gpsStatus: gpsStatus,
      isStale: _state.lastUpdatedAt != null,
      errorMessage: 'تعذر الاتصال بخادم الطقس.',
    );
    return _state;
  }

  /// Direct Open-Meteo fallback when backend is unreachable.
  Future<WeatherState> fetchOpenMeteo({
    required double lat,
    required double lon,
    String? cityName,
    String gpsStatus = 'granted',
  }) async {
    try {
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&current=temperature_2m,relative_humidity_2m,wind_speed_10m,weather_code',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final current = data['current'] as Map<String, dynamic>;
        final temp = (current['temperature_2m'] as num).toDouble();
        final hum = (current['relative_humidity_2m'] as num).toDouble();
        final wind = (current['wind_speed_10m'] as num?)?.toDouble() ?? 0.0;
        final code = (current['weather_code'] as num).toInt();

        WeatherCondition cond = WeatherCondition.sunny;
        if (code >= 95) {
          cond = WeatherCondition.stormy;
        } else if (code >= 51) {
          cond = WeatherCondition.rainy;
        } else if (code >= 2) {
          cond = WeatherCondition.cloudy;
        }

        _state = WeatherState(
          condition: cond,
          outdoorTemp: temp,
          outdoorHumidity: hum,
          windSpeedKmh: wind,
          isRainDetected:
              cond == WeatherCondition.rainy || cond == WeatherCondition.stormy,
          source: 'open_meteo',
          cityName: cityName ?? _state.cityName,
          gpsStatus: gpsStatus,
          isStale: false,
          lastUpdatedAt: DateTime.now(),
          forecast: _state.forecast,
        );
        return _state;
      }
    } catch (_) {}

    _state = _state.copyWith(
      gpsStatus: gpsStatus,
      isStale: _state.lastUpdatedAt != null,
      errorMessage: _state.lastUpdatedAt != null
          ? 'انقطع الاتصال؛ يتم عرض آخر قراءة محفوظة.'
          : 'لا تتوفر بيانات طقس حالياً.',
    );
    return _state;
  }
}
