enum SensorType {
  temperature,
  humidity,
  aqi,
  energy,
  motion,
  lightIntensity;

  static SensorType fromString(String value) {
    return SensorType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => SensorType.temperature,
    );
  }

  String label(bool isArabic) {
    switch (this) {
      case SensorType.temperature:
        return isArabic ? 'درجة الحرارة' : 'Temperature';
      case SensorType.humidity:
        return isArabic ? 'الرطوبة' : 'Humidity';
      case SensorType.aqi:
        return isArabic ? 'جودة الهواء' : 'Air Quality (AQI)';
      case SensorType.energy:
        return isArabic ? 'استهلاك الطاقة' : 'Energy Usage';
      case SensorType.motion:
        return isArabic ? 'الحركة' : 'Motion';
      case SensorType.lightIntensity:
        return isArabic ? 'شدة الإضاءة' : 'Light Intensity';
    }
  }
}

class SensorModel {
  final String id;
  final String? roomId;
  final String nameAr;
  final String nameEn;
  final SensorType type;
  final double value;
  final String unit;
  final String status; // normal, warning, alert
  final DateTime updatedAt;

  const SensorModel({
    required this.id,
    this.roomId,
    required this.nameAr,
    required this.nameEn,
    required this.type,
    required this.value,
    required this.unit,
    this.status = 'normal',
    required this.updatedAt,
  });

  String localizedName(bool isArabic) => isArabic ? nameAr : nameEn;

  SensorModel copyWith({
    double? value,
    String? status,
    DateTime? updatedAt,
  }) {
    return SensorModel(
      id: id,
      roomId: roomId,
      nameAr: nameAr,
      nameEn: nameEn,
      type: type,
      value: value ?? this.value,
      unit: unit,
      status: status ?? this.status,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'room_id': roomId,
        'name_ar': nameAr,
        'name_en': nameEn,
        'type': type.name,
        'value': value,
        'unit': unit,
        'status': status,
        'updated_at': updatedAt.toIso8601String(),
      };

  factory SensorModel.fromMap(Map<String, dynamic> map) => SensorModel(
        id: map['id'] as String,
        roomId: map['room_id'] as String?,
        nameAr: map['name_ar'] as String,
        nameEn: map['name_en'] as String,
        type: SensorType.fromString(map['type'] as String),
        value: (map['value'] as num?)?.toDouble() ?? 0.0,
        unit: map['unit'] as String? ?? '',
        status: map['status'] as String? ?? 'normal',
        updatedAt: DateTime.tryParse(map['updated_at'] as String? ?? '') ??
            DateTime.now(),
      );
}

class SensorReading {
  final int? id;
  final String sensorId;
  final double value;
  final DateTime recordedAt;

  const SensorReading({
    this.id,
    required this.sensorId,
    required this.value,
    required this.recordedAt,
  });

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'sensor_id': sensorId,
        'value': value,
        'recorded_at': recordedAt.toIso8601String(),
      };

  factory SensorReading.fromMap(Map<String, dynamic> map) => SensorReading(
        id: map['id'] as int?,
        sensorId: map['sensor_id'] as String,
        value: (map['value'] as num).toDouble(),
        recordedAt: DateTime.parse(map['recorded_at'] as String),
      );
}
