class ActivityLogModel {
  final int? id;
  final String
      eventType; // device, ai, automation, schedule, sensor, security, system
  final String source; // user, aura_ai, automation, schedule, simulation
  final String descriptionAr;
  final String descriptionEn;
  final String? deviceId;
  final String? roomId;
  final DateTime createdAt;

  const ActivityLogModel({
    this.id,
    required this.eventType,
    required this.source,
    required this.descriptionAr,
    required this.descriptionEn,
    this.deviceId,
    this.roomId,
    required this.createdAt,
  });

  String localizedDescription(bool isArabic) =>
      isArabic ? descriptionAr : descriptionEn;

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'event_type': eventType,
        'source': source,
        'description_ar': descriptionAr,
        'description_en': descriptionEn,
        'device_id': deviceId,
        'room_id': roomId,
        'created_at': createdAt.toIso8601String(),
      };

  factory ActivityLogModel.fromMap(Map<String, dynamic> map) =>
      ActivityLogModel(
        id: map['id'] as int?,
        eventType: map['event_type'] as String,
        source: map['source'] as String,
        descriptionAr: map['description_ar'] as String,
        descriptionEn: map['description_en'] as String,
        deviceId: map['device_id'] as String?,
        roomId: map['room_id'] as String?,
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}
