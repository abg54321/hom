import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/database/database_helper.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_provider.dart';
import '../onboarding/onboarding_screen.dart';
import '../../app/main_shell.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..forward();
    _scaleAnim =
        CurvedAnimation(parent: _controller, curve: Curves.easeOutBack);
    _fadeAnim = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    await DatabaseHelper.instance.database;
    await ref.read(settingsProvider.notifier).load();
    await ref.read(authProvider.notifier).loadSavedSession();
    ref.read(backendApiProvider).onRefreshToken =
        () => ref.read(authProvider.notifier).tryRefresh();

    final settings = ref.read(settingsProvider);
    final sim = ref.read(simulationEngineProvider);
    sim.setSpeed(settings.simulationSpeed);
    if (settings.weatherProvider == 'open_meteo' ||
        settings.weatherProvider == 'manual') {
      // Fetch real location/city weather via backend without blocking splash
      ref
          .read(weatherEngineProvider)
          .fetchWeatherByDeviceLocation(
            backendApi: ref.read(backendApiProvider),
            manualCity: settings.weatherProvider == 'manual'
                ? settings.manualCity
                : null,
          )
          .then((_) {
        sim.tick();
      });
    }
    sim.start();

    await Future.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;

    final next =
        settings.onboardingDone ? const MainShell() : const OnboardingScreen();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => next),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: Container(
        decoration:
            const BoxDecoration(gradient: NexusColors.backgroundGradient),
        child: Center(
          child: FadeTransition(
            opacity: _fadeAnim,
            child: ScaleTransition(
              scale: _scaleAnim,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 108,
                    height: 108,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: NexusColors.auraGradient,
                      boxShadow: [
                        BoxShadow(
                          color: NexusColors.cyan.withValues(alpha: 0.45),
                          blurRadius: 34,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.home_max_rounded,
                      size: 56,
                      color: NexusColors.bgDeep,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'NEXUS',
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 6,
                      color: NexusColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.tr('المنزل الذكي بالذكاء الاصطناعي',
                        'Smart Home AI Platform'),
                    style: const TextStyle(
                      fontSize: 14,
                      color: NexusColors.cyanBright,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 36),
                  const SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: NexusColors.cyan,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
