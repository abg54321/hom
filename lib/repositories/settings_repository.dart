import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../core/constants/app_constants.dart';
import '../core/database/database_helper.dart';
import '../models/app_settings_model.dart';

class SettingsRepository {
  final DatabaseHelper _dbHelper;

  SettingsRepository([DatabaseHelper? dbHelper])
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<AppSettingsModel> load() async {
    final db = await _dbHelper.database;
    final rows = await db.query('app_settings');
    final map = <String, String>{
      for (final r in rows) r['key'] as String: r['value'] as String,
    };

    final storedUrl = map['backend_url'] ?? '';
    final effectiveBackendUrl = kReleaseMode
        ? (AppConstants.validateBackendUrl(storedUrl, isRelease: true) == null
            ? storedUrl
            : AppConstants.defaultBackendUrl)
        : (storedUrl.isNotEmpty ? storedUrl : AppConstants.defaultBackendUrl);

    return AppSettingsModel(
      languageCode: map['language_code'] ?? 'ar',
      onboardingDone: (map['onboarding_done'] ?? 'false') == 'true',
      simulationSpeed: int.tryParse(map['simulation_speed'] ?? '1') ?? 1,
      weatherProvider: map['weather_provider'] ?? 'open_meteo',
      manualCity: map['manual_city'],
      temperatureUnit: map['temperature_unit'] ?? 'C',
      currency: map['currency'] ?? 'USD',
      backendUrl: effectiveBackendUrl,
      electricityTariff:
          double.tryParse(map['electricity_tariff'] ?? '') ??
              AppConstants.defaultElectricityTariff,
      notificationsEnabled:
          (map['notifications_enabled'] ?? 'true') == 'true',
      voiceAutoSpeak: (map['voice_auto_speak'] ?? 'true') == 'true',
    );
  }

  Future<void> save(AppSettingsModel settings) async {
    final db = await _dbHelper.database;
    final entries = {
      'language_code': settings.languageCode,
      'onboarding_done': settings.onboardingDone.toString(),
      'simulation_speed': settings.simulationSpeed.toString(),
      'weather_provider': settings.weatherProvider,
      'manual_city': settings.manualCity ?? '',
      'temperature_unit': settings.temperatureUnit,
      'currency': settings.currency,
      'backend_url': settings.backendUrl,
      'electricity_tariff': settings.electricityTariff.toString(),
      'notifications_enabled': settings.notificationsEnabled.toString(),
      'voice_auto_speak': settings.voiceAutoSpeak.toString(),
    };
    await db.transaction((txn) async {
      for (final e in entries.entries) {
        await txn.insert(
          'app_settings',
          {'key': e.key, 'value': e.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }
}
