class EnergyRecordModel {
  final int? id;
  final String? deviceId;
  final String? roomId;
  final double watts;
  final double kwh;
  final DateTime recordedAt;

  const EnergyRecordModel({
    this.id,
    this.deviceId,
    this.roomId,
    required this.watts,
    required this.kwh,
    required this.recordedAt,
  });

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'device_id': deviceId,
        'room_id': roomId,
        'watts': watts,
        'kwh': kwh,
        'recorded_at': recordedAt.toIso8601String(),
      };

  factory EnergyRecordModel.fromMap(Map<String, dynamic> map) =>
      EnergyRecordModel(
        id: map['id'] as int?,
        deviceId: map['device_id'] as String?,
        roomId: map['room_id'] as String?,
        watts: (map['watts'] as num).toDouble(),
        kwh: (map['kwh'] as num).toDouble(),
        recordedAt: DateTime.parse(map['recorded_at'] as String),
      );
}
