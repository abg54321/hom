import 'dart:convert';

class AutomationCondition {
  final String id;
  final String automationId;
  final String
      type; // time_is, temperature_gt, temperature_lt, humidity_gt, rain_detected, no_motion_minutes, aqi_gt, device_is
  final String? targetId;
  final String operatorStr; // eq, gt, lt, gte, lte
  final String value;

  const AutomationCondition({
    required this.id,
    required this.automationId,
    required this.type,
    this.targetId,
    this.operatorStr = 'eq',
    required this.value,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'automation_id': automationId,
        'type': type,
        'target_id': targetId,
        'operator': operatorStr,
        'value': value,
      };

  factory AutomationCondition.fromMap(Map<String, dynamic> map) =>
      AutomationCondition(
        id: map['id'] as String,
        automationId: map['automation_id'] as String,
        type: map['type'] as String,
        targetId: map['target_id'] as String?,
        operatorStr: map['operator'] as String? ?? 'eq',
        value: map['value'] as String,
      );
}

class AutomationAction {
  final String id;
  final String automationId;
  final String
      type; // turn_on, turn_off, set_brightness, set_ac_temp, activate_scene, notify
  final String? targetId;
  final Map<String, dynamic> parameters;

  const AutomationAction({
    required this.id,
    required this.automationId,
    required this.type,
    this.targetId,
    this.parameters = const {},
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'automation_id': automationId,
        'type': type,
        'target_id': targetId,
        'parameters_json': jsonEncode(parameters),
      };

  factory AutomationAction.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic> params = {};
    try {
      params = jsonDecode(map['parameters_json'] as String? ?? '{}')
          as Map<String, dynamic>;
    } catch (_) {}
    return AutomationAction(
      id: map['id'] as String,
      automationId: map['automation_id'] as String,
      type: map['type'] as String,
      targetId: map['target_id'] as String?,
      parameters: params,
    );
  }
}

class AutomationRule {
  final String id;
  final String nameAr;
  final String nameEn;
  final bool isEnabled;
  final int cooldownSeconds;
  final DateTime? lastTriggeredAt;
  final int executionCount;
  final List<AutomationCondition> conditions;
  final List<AutomationAction> actions;

  const AutomationRule({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    this.isEnabled = true,
    this.cooldownSeconds = 60,
    this.lastTriggeredAt,
    this.executionCount = 0,
    this.conditions = const [],
    this.actions = const [],
  });

  String localizedName(bool isArabic) => isArabic ? nameAr : nameEn;

  AutomationRule copyWith({
    String? nameAr,
    String? nameEn,
    bool? isEnabled,
    int? cooldownSeconds,
    DateTime? lastTriggeredAt,
    int? executionCount,
    List<AutomationCondition>? conditions,
    List<AutomationAction>? actions,
  }) {
    return AutomationRule(
      id: id,
      nameAr: nameAr ?? this.nameAr,
      nameEn: nameEn ?? this.nameEn,
      isEnabled: isEnabled ?? this.isEnabled,
      cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
      lastTriggeredAt: lastTriggeredAt ?? this.lastTriggeredAt,
      executionCount: executionCount ?? this.executionCount,
      conditions: conditions ?? this.conditions,
      actions: actions ?? this.actions,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name_ar': nameAr,
        'name_en': nameEn,
        'is_enabled': isEnabled ? 1 : 0,
        'cooldown_seconds': cooldownSeconds,
        'last_triggered_at': lastTriggeredAt?.toIso8601String(),
        'execution_count': executionCount,
      };

  factory AutomationRule.fromMap(
    Map<String, dynamic> map, {
    List<AutomationCondition> conditions = const [],
    List<AutomationAction> actions = const [],
  }) =>
      AutomationRule(
        id: map['id'] as String,
        nameAr: map['name_ar'] as String,
        nameEn: map['name_en'] as String,
        isEnabled: (map['is_enabled'] as int? ?? 1) == 1,
        cooldownSeconds: map['cooldown_seconds'] as int? ?? 60,
        lastTriggeredAt: map['last_triggered_at'] != null
            ? DateTime.tryParse(map['last_triggered_at'] as String)
            : null,
        executionCount: map['execution_count'] as int? ?? 0,
        conditions: conditions,
        actions: actions,
      );
}
