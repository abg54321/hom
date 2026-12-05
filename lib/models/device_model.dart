import 'dart:convert';

enum DeviceType {
  light,
  ac,
  fan,
  lock,
  camera,
  plug,
  motionSensor,
  doorSensor;

  static DeviceType fromString(String value) {
    return DeviceType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => DeviceType.light,
    );
  }

  String label(bool isArabic) {
    switch (this) {
      case DeviceType.light:
        return isArabic ? 'إضاءة ذكية' : 'Smart Light';
      case DeviceType.ac:
        return isArabic ? 'مكيف هواء' : 'Air Conditioner';
      case DeviceType.fan:
        return isArabic ? 'مروحة ذكية' : 'Smart Fan';
      case DeviceType.lock:
        return isArabic ? 'قفل ذكي' : 'Smart Lock';
      case DeviceType.camera:
        return isArabic ? 'كاميرا مراقبة' : 'Security Camera';
      case DeviceType.plug:
        return isArabic ? 'مقبس ذكي' : 'Smart Plug';
      case DeviceType.motionSensor:
        return isArabic ? 'مستشعر حركة' : 'Motion Sensor';
      case DeviceType.doorSensor:
        return isArabic ? 'حساس الباب' : 'Door Sensor';
    }
  }
}

class DeviceModel {
  final String id;
  final String roomId;
  final String nameAr;
  final String nameEn;
  final DeviceType type;
  final bool isOn;
  final double powerWatts;
  final Map<String, dynamic> state;
  final DateTime updatedAt;

  const DeviceModel({
    required this.id,
    required this.roomId,
    required this.nameAr,
    required this.nameEn,
    required this.type,
    required this.isOn,
    required this.powerWatts,
    required this.state,
    required this.updatedAt,
  });

  String localizedName(bool isArabic) => isArabic ? nameAr : nameEn;

  // Convenience getters per device type
  int get brightness => (state['brightness'] as num?)?.toInt() ?? 80;
  int get colorHex => (state['colorHex'] as num?)?.toInt() ?? 0xFF22D3EE;

  double get targetTemp => (state['targetTemp'] as num?)?.toDouble() ?? 23.0;
  String get acMode => state['mode'] as String? ?? 'cool'; // cool, heat, eco
  String get fanSpeed =>
      state['fanSpeed'] as String? ?? 'auto'; // low, medium, high, auto

  bool get isLocked => state['locked'] as bool? ?? true;
  bool get isOnline => state['online'] as bool? ?? true;
  bool get motionDetected => state['motionDetected'] as bool? ?? false;
  String get doorState => state['doorState'] as String? ?? 'CLOSED';
  double get voltage => isOnline && isOn ? 220.0 : (isOnline ? 220.0 : 0.0);
  double get currentAmps =>
      isOnline && isOn ? double.parse((powerWatts / 220.0).toStringAsFixed(2)) : 0.0;
  String get sourceMode =>
      state['sourceMode'] as String? ??
      (isOnline ? 'simulated' : 'offline');

  DeviceModel copyWith({
    String? roomId,
    String? nameAr,
    String? nameEn,
    DeviceType? type,
    bool? isOn,
    double? powerWatts,
    Map<String, dynamic>? state,
    DateTime? updatedAt,
  }) {
    return DeviceModel(
      id: id,
      roomId: roomId ?? this.roomId,
      nameAr: nameAr ?? this.nameAr,
      nameEn: nameEn ?? this.nameEn,
      type: type ?? this.type,
      isOn: isOn ?? this.isOn,
      powerWatts: powerWatts ?? this.powerWatts,
      state: state ?? Map<String, dynamic>.from(this.state),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'room_id': roomId,
        'name_ar': nameAr,
        'name_en': nameEn,
        'type': type.name,
        'is_on': isOn ? 1 : 0,
        'power_watts': powerWatts,
        'state_json': jsonEncode(state),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory DeviceModel.fromMap(Map<String, dynamic> map) {
    final rawJson = map['state_json'] as String? ?? '{}';
    Map<String, dynamic> parsed = {};
    try {
      parsed = jsonDecode(rawJson) as Map<String, dynamic>;
    } catch (_) {}
    return DeviceModel(
      id: map['id'] as String,
      roomId: map['room_id'] as String,
      nameAr: map['name_ar'] as String,
      nameEn: map['name_en'] as String,
      type: DeviceType.fromString(map['type'] as String),
      isOn: (map['is_on'] as int? ?? 0) == 1,
      powerWatts: (map['power_watts'] as num?)?.toDouble() ?? 0.0,
      state: parsed,
      updatedAt: DateTime.tryParse(map['updated_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
