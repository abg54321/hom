import 'dart:convert';

class ScheduleModel {
  final String id;
  final String nameAr;
  final String nameEn;
  final String targetType; // device, scene
  final String targetId;
  final String actionType; // turn_on, turn_off, activate_scene
  final String scheduleType; // daily, weekly, timer
  final int hour;
  final int minute;
  final List<int> weekdays; // 1=Mon..7=Sun
  final int? timerMinutes;
  final bool isEnabled;
  final DateTime? lastRunAt;

  const ScheduleModel({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.targetType,
    required this.targetId,
    required this.actionType,
    required this.scheduleType,
    this.hour = 20,
    this.minute = 0,
    this.weekdays = const [1, 2, 3, 4, 5, 6, 7],
    this.timerMinutes,
    this.isEnabled = true,
    this.lastRunAt,
  });

  String localizedName(bool isArabic) => isArabic ? nameAr : nameEn;

  ScheduleModel copyWith({
    String? nameAr,
    String? nameEn,
    bool? isEnabled,
    int? hour,
    int? minute,
    List<int>? weekdays,
    int? timerMinutes,
    DateTime? lastRunAt,
  }) {
    return ScheduleModel(
      id: id,
      nameAr: nameAr ?? this.nameAr,
      nameEn: nameEn ?? this.nameEn,
      targetType: targetType,
      targetId: targetId,
      actionType: actionType,
      scheduleType: scheduleType,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      weekdays: weekdays ?? this.weekdays,
      timerMinutes: timerMinutes ?? this.timerMinutes,
      isEnabled: isEnabled ?? this.isEnabled,
      lastRunAt: lastRunAt ?? this.lastRunAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name_ar': nameAr,
        'name_en': nameEn,
        'target_type': targetType,
        'target_id': targetId,
        'action_type': actionType,
        'schedule_type': scheduleType,
        'hour': hour,
        'minute': minute,
        'weekdays_json': jsonEncode(weekdays),
        'timer_minutes': timerMinutes,
        'is_enabled': isEnabled ? 1 : 0,
        'last_run_at': lastRunAt?.toIso8601String(),
      };

  factory ScheduleModel.fromMap(Map<String, dynamic> map) {
    List<int> days = [1, 2, 3, 4, 5, 6, 7];
    try {
      final list =
          jsonDecode(map['weekdays_json'] as String? ?? '[1,2,3,4,5,6,7]')
              as List<dynamic>;
      days = list.map((e) => (e as num).toInt()).toList();
    } catch (_) {}
    return ScheduleModel(
      id: map['id'] as String,
      nameAr: map['name_ar'] as String,
      nameEn: map['name_en'] as String,
      targetType: map['target_type'] as String,
      targetId: map['target_id'] as String,
      actionType: map['action_type'] as String,
      scheduleType: map['schedule_type'] as String,
      hour: map['hour'] as int? ?? 20,
      minute: map['minute'] as int? ?? 0,
      weekdays: days,
      timerMinutes: map['timer_minutes'] as int?,
      isEnabled: (map['is_enabled'] as int? ?? 1) == 1,
      lastRunAt: map['last_run_at'] != null
          ? DateTime.tryParse(map['last_run_at'] as String)
          : null,
    );
  }
}
