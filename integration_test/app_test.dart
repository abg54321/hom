import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nexus_smart_home/app/app.dart';
import 'package:nexus_smart_home/core/database/database_helper.dart';
import 'package:nexus_smart_home/providers/app_providers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Full E2E Smart Home Flow on Android Emulator',
      (WidgetTester tester) async {
    await DatabaseHelper.instance.database;

    await tester.pumpWidget(
      const ProviderScope(
        child: NexusApp(),
      ),
    );

    // Wait for Splash -> Onboarding or MainShell
    await tester.pumpAndSettle(const Duration(seconds: 3));

    // If Onboarding is shown, verify Arabic RTL and tap "ابدأ الآن"
    if (find.text('ابدأ الآن').evaluate().isNotEmpty) {
      expect(find.text('مرحباً بك في NEXUS'), findsOneWidget);
      await tester.tap(find.text('ابدأ الآن'));
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }

    // 1. Dashboard & Arabic RTL check
    expect(find.text('منزل NEXUS الذكي'), findsOneWidget);
    final dir =
        Directionality.of(tester.element(find.text('منزل NEXUS الذكي')));
    expect(dir, TextDirection.rtl);

    // 2. Navigate to Rooms tab ("الغرف")
    await tester.tap(find.text('الغرف'));
    await tester.pumpAndSettle();
    expect(find.text('غرفة المعيشة'), findsOneWidget);
    expect(find.text('غرفة النوم'), findsOneWidget);
    expect(find.text('المطبخ'), findsOneWidget);
    expect(find.text('الكراج'), findsOneWidget);
    expect(find.text('الطارمة'), findsOneWidget);

    // 3. Open Room Detail -> Device Detail -> Toggle & Brightness/Temp
    await tester.tap(find.text('غرفة المعيشة'));
    await tester.pumpAndSettle();
    expect(find.text('إضاءة غرفة المعيشة'), findsOneWidget);

    await tester.tap(find.text('إضاءة غرفة المعيشة'));
    await tester.pumpAndSettle();
    // Verify Light brightness slider exists and drag it
    expect(find.byType(Slider), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(-40, 0));
    await tester.pumpAndSettle();

    // Go back to Room Detail -> back to MainShell
    Navigator.of(tester.element(find.byType(Slider))).pop();
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('إضاءة غرفة المعيشة'))).pop();
    await tester.pumpAndSettle();

    // 4. Navigate to Devices tab ("الأجهزة") and toggle a device
    await tester.tap(find.text('الأجهزة'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsWidgets);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    // 5. Navigate to AURA AI tab and send Arabic command
    await tester.tap(find.text('AURA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شغل كلوبات الطارمة'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.textContaining('الطارمة'), findsWidgets);

    // 6. Navigate to Home tab -> Sensors & Simulation
    await tester.tap(find.text('الرئيسية'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الحساسات'));
    await tester.pumpAndSettle();
    expect(find.text('محرك المحاكاة'), findsOneWidget);
    await tester.tap(find.text('حدث عشوائي'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('محرك المحاكاة'))).pop();
    await tester.pumpAndSettle();

    // 7. Navigate to Automation & Schedules
    await tester.tap(find.text('الأتمتة'));
    await tester.pumpAndSettle();
    expect(find.text('تشغيل إنارة الطارمة ليلاً'), findsOneWidget);
    Navigator.of(tester.element(find.text('تشغيل إنارة الطارمة ليلاً'))).pop();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('الجداول'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الجداول'));
    await tester.pumpAndSettle();
    expect(find.text('روتين الصباح اليومي'), findsOneWidget);
    Navigator.of(tester.element(find.text('روتين الصباح اليومي'))).pop();
    await tester.pumpAndSettle();

    // 8. Navigate to Settings tab
    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    expect(find.text('تشخيص المطورين'), findsOneWidget);

    // Stop simulation timer cleanly
    final container = ProviderScope.containerOf(
      tester.element(find.text('تشخيص المطورين')),
    );
    container.read(simulationEngineProvider).stop();
  });
}
