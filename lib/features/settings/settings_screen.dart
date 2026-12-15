import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_provider.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/status_indicator.dart';
import '../auth/auth_screen.dart';
import 'diagnostics_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _gpsStatus = 'unknown';
  Map<String, dynamic>? _health;

  @override
  void initState() {
    super.initState();
    _loadStatuses();
  }

  Future<void> _loadStatuses() async {
    final gps = await ref.read(weatherEngineProvider).checkGpsStatus();
    Map<String, dynamic>? health;
    try {
      health = await ref.read(backendApiProvider).getHealth();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _gpsStatus = gps;
        _health = health;
      });
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final sim = ref.read(simulationEngineProvider);
    final auth = ref.watch(authProvider);

    final serverOnline = _health != null;
    final dbMap = _health?['database'] as Map<String, dynamic>?;
    final dbConnected = dbMap?['connected'] == true;
    final dbMode = dbMap?['mode'] as String? ?? 'offline';
    final aiProvider = _health?['aiProvider'] as String? ?? 'offline';

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(l10n.tr('الإعدادات', 'Settings')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadStatuses,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          // User Account Section
          GlassCard(
            borderColor: auth.isAuthenticated
                ? NexusColors.emerald.withValues(alpha: 0.4)
                : NexusColors.glassBorderSubtle,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                auth.isAuthenticated
                    ? Icons.verified_user_rounded
                    : Icons.person_outline_rounded,
                color: auth.isAuthenticated
                    ? NexusColors.emerald
                    : NexusColors.cyan,
              ),
              title: Text(
                auth.isAuthenticated
                    ? (auth.name ?? 'NEXUS User')
                    : l10n.tr('الحساب والمزامنة السحابية', 'Account & Sync'),
              ),
              subtitle: Text(
                auth.isAuthenticated
                    ? (auth.email ?? '')
                    : l10n.tr('اضغط لتسجيل الدخول أو إنشاء حساب',
                        'Tap to login or register'),
              ),
              trailing: auth.isAuthenticated
                  ? TextButton(
                      onPressed: () => ref.read(authProvider.notifier).logout(),
                      child: Text(l10n.tr('خروج', 'Logout'),
                          style: const TextStyle(color: NexusColors.rose)),
                    )
                  : const Icon(Icons.arrow_forward_ios_rounded, size: 16),
              onTap: auth.isAuthenticated
                  ? null
                  : () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AuthScreen()),
                      ),
            ),
          ),
          const SizedBox(height: 14),

          // Connection Status Card (Server, DB, AURA, GPS)
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.tr('حالة الاتصال والأنظمة', 'System Connection Status'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    StatusIndicator(
                      label: l10n.tr(
                        'السيرفر: ${serverOnline ? "متصل" : "غير متصل"}',
                        'Server: ${serverOnline ? "Online" : "Offline"}',
                      ),
                      isActive: serverOnline,
                    ),
                    StatusIndicator(
                      label: l10n.tr(
                        'قاعدة البيانات: ${dbConnected ? dbMode : "غير متصل"}',
                        'DB: ${dbConnected ? dbMode : "Offline"}',
                      ),
                      isActive: dbConnected,
                    ),
                    StatusIndicator(
                      label: 'AURA: $aiProvider',
                      isActive: serverOnline,
                    ),
                    StatusIndicator(
                      label: 'GPS: $_gpsStatus',
                      isActive: _gpsStatus == 'granted',
                      inactiveColor: NexusColors.amber,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Language, Weather, Units & Simulation
          GlassCard(
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.language_rounded,
                      color: NexusColors.cyan),
                  title: Text(l10n.tr('اللغة', 'Language')),
                  trailing: DropdownButton<String>(
                    value: settings.languageCode,
                    dropdownColor: NexusColors.bgNavy,
                    items: const [
                      DropdownMenuItem(value: 'ar', child: Text('العربية')),
                      DropdownMenuItem(value: 'en', child: Text('English')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        notifier.update(settings.copyWith(languageCode: v));
                      }
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cloud_sync_rounded,
                      color: NexusColors.cyan),
                  title: Text(l10n.tr('مصدر الطقس', 'Weather Location')),
                  trailing: DropdownButton<String>(
                    value: settings.weatherProvider,
                    dropdownColor: NexusColors.bgNavy,
                    items: [
                      DropdownMenuItem(
                        value: 'open_meteo',
                        child: Text(l10n.tr('الموقع الحي (GPS)', 'Live GPS')),
                      ),
                      DropdownMenuItem(
                        value: 'manual',
                        child: Text(l10n.tr('مدينة يدوياً', 'Manual City')),
                      ),
                      DropdownMenuItem(
                        value: 'simulation',
                        child: Text(l10n.tr('محاكاة', 'Simulation')),
                      ),
                    ],
                    onChanged: (v) async {
                      if (v != null) {
                        await notifier
                            .update(settings.copyWith(weatherProvider: v));
                        if (v == 'open_meteo' || v == 'manual') {
                          await ref
                              .read(homeProvider.notifier)
                              .refreshLiveWeather();
                          _loadStatuses();
                        }
                      }
                    },
                  ),
                ),
                if (settings.weatherProvider == 'manual') ...[
                  const SizedBox(height: 8),
                  TextFormField(
                    initialValue: settings.manualCity ?? '',
                    decoration: InputDecoration(
                      labelText: l10n.tr('اسم المدينة (مثال: Baghdad أو Erbil)',
                          'City Name (e.g. Baghdad)'),
                      suffixIcon: const Icon(Icons.search_rounded),
                    ),
                    onFieldSubmitted: (v) async {
                      await notifier
                          .update(settings.copyWith(manualCity: v.trim()));
                      await ref
                          .read(homeProvider.notifier)
                          .refreshLiveWeather();
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.thermostat_rounded,
                      color: NexusColors.cyan),
                  title: Text(l10n.tr('وحدة الحرارة', 'Temperature Unit')),
                  trailing: DropdownButton<String>(
                    value: settings.temperatureUnit,
                    dropdownColor: NexusColors.bgNavy,
                    items: const [
                      DropdownMenuItem(value: 'C', child: Text('Celsius (°C)')),
                      DropdownMenuItem(
                          value: 'F', child: Text('Fahrenheit (°F)')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        notifier.update(settings.copyWith(temperatureUnit: v));
                      }
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.attach_money_rounded,
                      color: NexusColors.cyan),
                  title: Text(l10n.tr('العملة', 'Currency')),
                  trailing: DropdownButton<String>(
                    value: settings.currency,
                    dropdownColor: NexusColors.bgNavy,
                    items: const [
                      DropdownMenuItem(value: 'USD', child: Text('USD (\$)')),
                      DropdownMenuItem(value: 'IQD', child: Text('IQD (د.ع)')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        notifier.update(settings.copyWith(currency: v));
                      }
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading:
                      const Icon(Icons.speed_rounded, color: NexusColors.cyan),
                  title: Text(l10n.tr('سرعة المحاكاة', 'Simulation Speed')),
                  trailing: DropdownButton<int>(
                    value: settings.simulationSpeed,
                    dropdownColor: NexusColors.bgNavy,
                    items: AppConstants.simulationSpeeds
                        .map((s) => DropdownMenuItem(
                              value: s,
                              child: Text('x$s'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        sim.setSpeed(v);
                        notifier.update(settings.copyWith(simulationSpeed: v));
                      }
                    },
                  ),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.volume_up_rounded,
                      color: NexusColors.cyan),
                  title:
                      Text(l10n.tr('نطق ردود AURA صوتياً', 'Voice Auto-Speak')),
                  value: settings.voiceAutoSpeak,
                  onChanged: (v) =>
                      notifier.update(settings.copyWith(voiceAutoSpeak: v)),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.notifications_rounded,
                      color: NexusColors.cyan),
                  title: Text(l10n.tr('الإشعارات', 'Notifications')),
                  value: settings.notificationsEnabled,
                  onChanged: (v) => notifier
                      .update(settings.copyWith(notificationsEnabled: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.tr(
                      'إعدادات الخادم وتعرفة الطاقة', 'Server & Energy Tariff'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: settings.backendUrl,
                  decoration: InputDecoration(
                    labelText: l10n.tr('رابط الخادم', 'Backend URL'),
                  ),
                  onFieldSubmitted: (v) async {
                    final trimmed = v.trim();
                    final err = AppConstants.validateBackendUrl(trimmed);
                    if (err != null) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(err)),
                      );
                      return;
                    }
                    await notifier
                        .update(settings.copyWith(backendUrl: trimmed));
                    _loadStatuses();
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: settings.electricityTariff.toString(),
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: l10n.tr(
                        'تعرفة الكهرباء (${settings.currency}/kWh)',
                        'Electricity Tariff (${settings.currency}/kWh)'),
                  ),
                  onFieldSubmitted: (v) {
                    final parsed = double.tryParse(v);
                    if (parsed != null && parsed > 0) {
                      notifier
                          .update(settings.copyWith(electricityTariff: parsed));
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Developer Settings kept separate
          GlassCard(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const DiagnosticsScreen()),
            ),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.bug_report_rounded,
                  color: NexusColors.amber),
              title: Text(l10n.tr('تشخيص المطورين', 'Developer Diagnostics')),
              subtitle: Text(l10n.tr('حالة قاعدة البيانات والمحاكاة و AURA',
                  'DB, Simulation & AURA Health')),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
            ),
          ),
          const SizedBox(height: 14),
          const GlassCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading:
                  Icon(Icons.info_outline_rounded, color: NexusColors.cyan),
              title: Text('NEXUS Smart Home AI'),
              subtitle: Text(
                  'v${AppConstants.appVersion} • SQLite v${AppConstants.dbSchemaVersion}'),
            ),
          ),
        ],
      ),
    );
  }
}
