import '../core/constants/app_constants.dart';

class AppSettingsModel {
  final String languageCode; // 'ar' or 'en'
  final bool onboardingDone;
  final int simulationSpeed; // 1, 2, 5, 10
  final String weatherProvider; // 'open_meteo', 'manual', 'simulation'
  final String? manualCity;
  final String temperatureUnit; // 'C' or 'F'
  final String currency; // 'USD', 'IQD', etc.
  final String backendUrl;
  final double electricityTariff;
  final bool notificationsEnabled;
  final bool voiceAutoSpeak;

  const AppSettingsModel({
    this.languageCode = 'ar',
    this.onboardingDone = false,
    this.simulationSpeed = 1,
    this.weatherProvider = 'open_meteo',
    this.manualCity,
    this.temperatureUnit = 'C',
    this.currency = 'USD',
    this.backendUrl = AppConstants.defaultBackendUrl,
    this.electricityTariff = AppConstants.defaultElectricityTariff,
    this.notificationsEnabled = true,
    this.voiceAutoSpeak = true,
  });

  bool get isArabic => languageCode == 'ar';

  AppSettingsModel copyWith({
    String? languageCode,
    bool? onboardingDone,
    int? simulationSpeed,
    String? weatherProvider,
    String? manualCity,
    String? temperatureUnit,
    String? currency,
    String? backendUrl,
    double? electricityTariff,
    bool? notificationsEnabled,
    bool? voiceAutoSpeak,
  }) {
    return AppSettingsModel(
      languageCode: languageCode ?? this.languageCode,
      onboardingDone: onboardingDone ?? this.onboardingDone,
      simulationSpeed: simulationSpeed ?? this.simulationSpeed,
      weatherProvider: weatherProvider ?? this.weatherProvider,
      manualCity: manualCity ?? this.manualCity,
      temperatureUnit: temperatureUnit ?? this.temperatureUnit,
      currency: currency ?? this.currency,
      backendUrl: backendUrl ?? this.backendUrl,
      electricityTariff: electricityTariff ?? this.electricityTariff,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      voiceAutoSpeak: voiceAutoSpeak ?? this.voiceAutoSpeak,
    );
  }
}
