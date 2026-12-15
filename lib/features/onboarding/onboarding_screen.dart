import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/main_shell.dart';
import '../../app/theme/nexus_colors.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/glass_button.dart';
import '../../shared/widgets/glass_card.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  String _selectedLang = 'ar';

  @override
  Widget build(BuildContext context) {
    final isAr = _selectedLang == 'ar';
    return Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        body: Container(
          decoration:
              const BoxDecoration(gradient: NexusColors.backgroundGradient),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight:
                        (constraints.maxHeight - 48).clamp(0, double.infinity),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 12),
                      Center(
                        child: Container(
                          width: 92,
                          height: 92,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: NexusColors.auraGradient,
                            boxShadow: [
                              BoxShadow(
                                color: NexusColors.cyan.withValues(alpha: 0.4),
                                blurRadius: 28,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            size: 46,
                            color: NexusColors.bgDeep,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        isAr ? 'مرحباً بك في NEXUS' : 'Welcome to NEXUS',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        isAr
                            ? 'بيئة منزل ذكي متكاملة تعمل بالمحاكاة الكاملة دون الحاجة لأي أجهزة فعلية، مع المساعدة الذكية AURA.'
                            : 'A complete full-simulation smart home platform with no hardware required, powered by AURA AI.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          color: NexusColors.textSecondary,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 28),
                      GlassCard(
                        child: Column(
                          children: [
                            _FeatureRow(
                              icon: Icons.sensors_rounded,
                              title: isAr
                                  ? 'محاكاة شاملة للحساسات والأجهزة'
                                  : 'Full Device & Sensor Simulation',
                              subtitle: isAr
                                  ? 'حرارة، رطوبة، جودة هواء، طاقة، أقفال وكاميرات'
                                  : 'Temp, humidity, AQI, energy, locks & cameras',
                            ),
                            const Divider(height: 22),
                            _FeatureRow(
                              icon: Icons.psychology_rounded,
                              title: isAr
                                  ? 'المساعدة الذكية AURA'
                                  : 'AURA AI Assistant',
                              subtitle: isAr
                                  ? 'تحكم بالصوت والنص بالعربية والإنجليزية'
                                  : 'Voice & text control in Arabic & English',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        isAr
                            ? 'اختر اللغة المفضلة'
                            : 'Choose Preferred Language',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _LangOption(
                              label: 'العربية (RTL)',
                              selected: _selectedLang == 'ar',
                              onTap: () => setState(() => _selectedLang = 'ar'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _LangOption(
                              label: 'English (LTR)',
                              selected: _selectedLang == 'en',
                              onTap: () => setState(() => _selectedLang = 'en'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      GlassButton(
                        label: isAr ? 'ابدأ الآن' : 'Get Started',
                        icon: Icons.arrow_forward_rounded,
                        onPressed: () async {
                          final current = ref.read(settingsProvider);
                          await ref.read(settingsProvider.notifier).update(
                                current.copyWith(
                                  languageCode: _selectedLang,
                                  onboardingDone: true,
                                ),
                              );
                          if (!context.mounted) return;
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                                builder: (_) => const MainShell()),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: NexusColors.cyan.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: NexusColors.cyan, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: const TextStyle(
                      fontSize: 12, color: NexusColors.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }
}

class _LangOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _LangOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 14),
      borderColor: selected ? NexusColors.cyan : NexusColors.glassBorderSubtle,
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: selected ? NexusColors.cyanBright : NexusColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
