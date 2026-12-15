import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../providers/auth_provider.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/glass_button.dart';
import '../../shared/widgets/glass_card.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  bool _isRegister = false;
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _cityCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final notifier = ref.read(authProvider.notifier);
    bool ok;
    if (_isRegister) {
      ok = await notifier.register(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
        city: _cityCtrl.text.trim().isEmpty ? null : _cityCtrl.text.trim(),
      );
    } else {
      ok = await notifier.login(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
      );
    }
    if (ok && mounted) {
      await ref.read(homeProvider.notifier).refresh();
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authProvider);

    return Container(
      decoration: const BoxDecoration(gradient: NexusColors.backgroundGradient),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            _isRegister
                ? l10n.tr('إنشاء حساب NEXUS', 'Create NEXUS Account')
                : l10n.tr('تسجيل الدخول', 'Sign In to NEXUS'),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            GlassCard(
              borderColor: NexusColors.glassBorder,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isRegister) ...[
                    TextField(
                      controller: _nameCtrl,
                      decoration: InputDecoration(
                        labelText: l10n.tr('الاسم الكامل', 'Full Name'),
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: l10n.tr('البريد الإلكتروني', 'Email'),
                      prefixIcon: const Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passCtrl,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: l10n.tr('كلمة المرور', 'Password'),
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                    ),
                  ),
                  if (_isRegister) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _cityCtrl,
                      decoration: InputDecoration(
                        labelText:
                            l10n.tr('المدينة (اختياري)', 'City (Optional)'),
                        prefixIcon: const Icon(Icons.location_city_rounded),
                      ),
                    ),
                  ],
                  if (auth.error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      auth.error!,
                      style: const TextStyle(
                          color: NexusColors.rose, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 18),
                  GlassButton(
                    isLoading: auth.isLoading,
                    label: _isRegister
                        ? l10n.tr('إنشاء الحساب', 'Register')
                        : l10n.tr('دخول', 'Login'),
                    onPressed: _submit,
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => setState(() => _isRegister = !_isRegister),
                    child: Text(
                      _isRegister
                          ? l10n.tr('لديك حساب بالفعل؟ تسجيل الدخول',
                              'Already have an account? Login')
                          : l10n.tr('مستخدم جديد؟ إنشاء حساب',
                              'New user? Create account'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
