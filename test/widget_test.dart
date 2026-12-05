import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_smart_home/app/app.dart';
import 'package:nexus_smart_home/features/onboarding/onboarding_screen.dart';

void main() {
  testWidgets('NexusApp renders OnboardingScreen in Arabic RTL by default',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: NexusApp(homeOverride: OnboardingScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مرحباً بك في NEXUS'), findsOneWidget);
    expect(find.text('ابدأ الآن'), findsOneWidget);

    // Switch to English and verify LTR update
    await tester.tap(find.text('English (LTR)'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to NEXUS'), findsOneWidget);
  });
}
