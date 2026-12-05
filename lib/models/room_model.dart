class RoomModel {
  final String id;
  final String nameAr;
  final String nameEn;
  final String iconKey;
  final double temperature;
  final double humidity;
  final bool isOutdoor;
  final int sortOrder;

  const RoomModel({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.iconKey,
    this.temperature = 24.0,
    this.humidity = 45.0,
    this.isOutdoor = false,
    this.sortOrder = 0,
  });

  String localizedName(bool isArabic) => isArabic ? nameAr : nameEn;

  RoomModel copyWith({
    String? nameAr,
    String? nameEn,
    String? iconKey,
    double? temperature,
    double? humidity,
    bool? isOutdoor,
    int? sortOrder,
  }) {
    return RoomModel(
      id: id,
      nameAr: nameAr ?? this.nameAr,
      nameEn: nameEn ?? this.nameEn,
      iconKey: iconKey ?? this.iconKey,
      temperature: temperature ?? this.temperature,
      humidity: humidity ?? this.humidity,
      isOutdoor: isOutdoor ?? this.isOutdoor,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name_ar': nameAr,
        'name_en': nameEn,
        'icon_key': iconKey,
        'temperature': temperature,
        'humidity': humidity,
        'is_outdoor': isOutdoor ? 1 : 0,
        'sort_order': sortOrder,
      };

  factory RoomModel.fromMap(Map<String, dynamic> map) => RoomModel(
        id: map['id'] as String,
        nameAr: map['name_ar'] as String,
        nameEn: map['name_en'] as String,
        iconKey: map['icon_key'] as String? ?? 'living',
        temperature: (map['temperature'] as num?)?.toDouble() ?? 24.0,
        humidity: (map['humidity'] as num?)?.toDouble() ?? 45.0,
        isOutdoor: (map['is_outdoor'] as int? ?? 0) == 1,
        sortOrder: map['sort_order'] as int? ?? 0,
      );
}
