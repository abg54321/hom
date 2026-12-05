import 'dart:convert';
import '../constants/app_constants.dart';
import '../database/database_helper.dart';
import '../../simulation/simulation_engine.dart';
import 'ai_client_service.dart';

class DiagnosticReport {
  final String appVersion;
  final int schemaVersion;
  final bool dbConnected;
  final SimulationStatus simulationStatus;
  final bool hasActiveSimulationTimer;
  final AiBackendStatus aiStatus;
  final List<String> recentErrors;
  final DateTime generatedAt;

  const DiagnosticReport({
    required this.appVersion,
    required this.schemaVersion,
    required this.dbConnected,
    required this.simulationStatus,
    required this.hasActiveSimulationTimer,
    required this.aiStatus,
    required this.recentErrors,
    required this.generatedAt,
  });

  String toExportJson() => const JsonEncoder.withIndent('  ').convert({
        'app': AppConstants.appName,
        'appVersion': appVersion,
        'schemaVersion': schemaVersion,
        'dbConnected': dbConnected,
        'simulationStatus': simulationStatus.name,
        'hasActiveSimulationTimer': hasActiveSimulationTimer,
        'aiBackendReachable': aiStatus.reachable,
        'aiProvider': aiStatus.provider,
        'recentErrors': recentErrors,
        'generatedAt': generatedAt.toIso8601String(),
      });
}

class DiagnosticsService {
  final List<String> _errors = [];

  void logError(String error) {
    _errors.insert(0, '${DateTime.now().toIso8601String()}: $error');
    if (_errors.length > 20) _errors.removeLast();
  }

  List<String> get recentErrors => List.unmodifiable(_errors);

  Future<DiagnosticReport> collect({
    required SimulationEngine simulationEngine,
    required AiClientService aiClient,
    required String backendUrl,
  }) async {
    bool dbOk = false;
    try {
      final db = await DatabaseHelper.instance.database;
      dbOk = db.isOpen;
    } catch (e) {
      logError('DB check error: $e');
    }

    final aiStatus = await aiClient.checkHealth(backendUrl);

    return DiagnosticReport(
      appVersion: AppConstants.appVersion,
      schemaVersion: AppConstants.dbSchemaVersion,
      dbConnected: dbOk,
      simulationStatus: simulationEngine.snapshot.status,
      hasActiveSimulationTimer: simulationEngine.hasActiveTimer,
      aiStatus: aiStatus,
      recentErrors: recentErrors,
      generatedAt: DateTime.now(),
    );
  }
}
