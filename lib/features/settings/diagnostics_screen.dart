import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme/nexus_colors.dart';
import '../../core/services/diagnostics_service.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_provider.dart';
import '../../providers/home_provider.dart';
import '../../shared/widgets/empty_error_loading.dart';
import '../../shared/widgets/glass_button.dart';
import '../../shared/widgets/glass_card.dart';

class DiagnosticsScreen extends ConsumerStatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  ConsumerState<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends ConsumerState<DiagnosticsScreen> {
  DiagnosticReport? _report;
  Map<String, dynamic>? _devStatus;
  Map<String, dynamic>? _aiConfig;
  Map<String, dynamic>? _monitoring;
  List<dynamic> _mqttMessages = [];
  bool _loading = true;
  final _modelCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _modelCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final report = await ref.read(diagnosticsServiceProvider).collect(
          simulationEngine: ref.read(simulationEngineProvider),
          aiClient: ref.read(aiClientProvider),
          backendUrl: ref.read(settingsProvider).backendUrl,
        );
    Map<String, dynamic>? devStatus;
    Map<String, dynamic>? aiConfig;
    Map<String, dynamic>? monitoring;
    List<dynamic> mqttMsgs = [];
    if (ref.read(authProvider).isAuthenticated) {
      try {
        final api = ref.read(backendApiProvider);
        devStatus = await api.getDevStatus();
        aiConfig = await api.getAiDevConfig();
        monitoring = await api.getDevMonitoring();
        _modelCtrl.text = aiConfig['model'] as String? ?? '';
        final m = await api.getMqttMessages();
        mqttMsgs = (m['messages'] as List<dynamic>? ?? []);
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _report = report;
        _devStatus = devStatus;
        _aiConfig = aiConfig;
        _monitoring = monitoring;
        _mqttMessages = mqttMsgs;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      decoration: const BoxDecoration(gradient: NexusColors.backgroundGradient),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(l10n.tr('تشخيص المطورين', 'Developer Diagnostics')),
          actions: [
            IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          ],
        ),
        body: _loading || _report == null
            ? const NexusLoadingState()
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  GlassCard(
                    child: Column(
                      children: [
                        _Row('App Version', _report!.appVersion),
                        _Row('DB Connected',
                            _report!.dbConnected ? 'YES' : 'NO'),
                        _Row('Schema Version', 'v${_report!.schemaVersion}'),
                        _Row('Simulation', _report!.simulationStatus.name),
                        _Row('Active Timers',
                            _report!.hasActiveSimulationTimer ? '1' : '0'),
                        _Row('AI Backend', _report!.aiStatus.provider),
                        if (_devStatus != null) ...[
                          _Row(
                            'MQTT Status',
                            (_devStatus!['mqtt'] as Map?)?['status']
                                    ?.toString() ??
                                'unknown',
                          ),
                          _Row(
                            'Backend Sim',
                            (_devStatus!['simulation'] as Map?)?['isRunning'] ==
                                    true
                                ? 'RUNNING'
                                : 'STOPPED',
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_devStatus != null) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: GlassButton(
                            label: 'Start Backend Sim',
                            onPressed: () async {
                              await ref
                                  .read(backendApiProvider)
                                  .startBackendSim();
                              _load();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: GlassButton(
                            isPrimary: false,
                            label: 'Stop Backend Sim',
                            onPressed: () async {
                              await ref
                                  .read(backendApiProvider)
                                  .stopBackendSim();
                              _load();
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_monitoring != null) ...[
                    const SizedBox(height: 14),
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SAADI Server Monitoring & Backups',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          _Row(
                            'Memory RSS',
                            '${((_monitoring!['monitoring'] as Map?)?['memory'] as Map?)?['rssMb'] ?? 0} MB',
                          ),
                          _Row(
                            'Avg Response',
                            '${((_monitoring!['monitoring'] as Map?)?['api'] as Map?)?['avgResponseMs'] ?? 0} ms',
                          ),
                          _Row(
                            'Active Sessions',
                            '${(_monitoring!['monitoring'] as Map?)?['activeSessions'] ?? 0}',
                          ),
                          _Row(
                            'Backups',
                            '${(_monitoring!['backups'] as List?)?.length ?? 0}',
                          ),
                          const SizedBox(height: 8),
                          GlassButton(
                            label: 'Create Database Backup',
                            onPressed: () async {
                              await ref
                                  .read(backendApiProvider)
                                  .createDevBackup();
                              _load();
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_aiConfig != null) ...[
                    const SizedBox(height: 14),
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SAADI AI Model Configuration',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _modelCtrl,
                            decoration: const InputDecoration(
                              labelText: 'OpenRouter Model',
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: GlassButton(
                                  label: 'Save Model',
                                  onPressed: () async {
                                    await ref
                                        .read(backendApiProvider)
                                        .updateAiDevConfig(
                                            model: _modelCtrl.text.trim());
                                    _load();
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: GlassButton(
                                  isPrimary: false,
                                  label: 'Test OpenRouter',
                                  onPressed: () async {
                                    final res = await ref
                                        .read(backendApiProvider)
                                        .testOpenRouterConnection();
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                          content: Text(
                                              'OpenRouter: ${res['connected']} (${res['reason'] ?? res['statusCode'] ?? ''})')),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_mqttMessages.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'MQTT Message Monitor (SAADI)',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          ..._mqttMessages.take(6).map((m) {
                            final msg = m as Map<String, dynamic>;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                '[${msg['direction']}] ${msg['topic']}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: NexusColors.cyanBright,
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  GlassButton(
                    label:
                        l10n.tr('إعادة تشغيل المحاكاة', 'Restart Simulation'),
                    icon: Icons.restart_alt_rounded,
                    onPressed: () {
                      final sim = ref.read(simulationEngineProvider);
                      sim.stop();
                      sim.start();
                      _load();
                    },
                  ),
                  const SizedBox(height: 10),
                  GlassButton(
                    isPrimary: false,
                    label: l10n.tr(
                        'إعادة تعيين البيانات التجريبية', 'Reset Demo Data'),
                    icon: Icons.delete_forever_rounded,
                    onPressed: () async {
                      await ref.read(homeProvider.notifier).resetDemoData();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.tr(
                              'تمت إعادة تعيين البيانات', 'Demo data reset')),
                        ),
                      );
                      _load();
                    },
                  ),
                  const SizedBox(height: 10),
                  GlassButton(
                    isPrimary: false,
                    label: l10n.tr('نسخ تقرير التشخيص', 'Export Report JSON'),
                    icon: Icons.copy_rounded,
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: _report!.toExportJson()),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.tr(
                              'تم نسخ التقرير', 'Report copied to clipboard')),
                        ),
                      );
                    },
                  ),
                ],
              ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String k;
  final String v;
  const _Row(this.k, this.v);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(color: NexusColors.textSecondary)),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
