import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../features/splash/splash_screen.dart';
import '../providers/app_providers.dart';
import 'localization/app_localizations.dart';
import 'theme/nexus_theme.dart';

class NexusApp extends ConsumerWidget {
  final Widget? homeOverride;

  const NexusApp({super.key, this.homeOverride});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final isAr = settings.isArabic;

    return MaterialApp(
      title: 'NEXUS Smart Home AI',
      debugShowCheckedModeBanner: false,
      locale: Locale(settings.languageCode),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: NexusTheme.darkTheme(isArabic: isAr),
      home: homeOverride ?? const SplashScreen(),
    );
  }
}
