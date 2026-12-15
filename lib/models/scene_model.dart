import 'dart:convert';

class SceneAction {
  final String id;
  final String sceneId;
  final String deviceId;
  final String
      actionType; // turn_on, turn_off, set_brightness, set_ac_temp, lock, unlock
  final Map<String, dynamic> parameters;

  const SceneAction({
    required this.id,
    required this.sceneId,
    required this.deviceId,
    required this.actionType,
    this.parameters = const {},
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'scene_id': sceneId,
        'device_id': deviceId,
        'action_type': actionType,
        'parameters_json': jsonEncode(parameters),
      };

  factory SceneAction.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic> params = {};
    try {
      params = jsonDecode(map['parameters_json'] as String? ?? '{}')
          as Map<String, dynamic>;
    } catch (_) {}
    return SceneAction(
      id: map['id'] as String,
      sceneId: map['scene_id'] as String,
      deviceId: map['device_id'] as String,
      actionType: map['action_type'] as String,
      parameters: params,
    );
  }
}

class SceneModel {
  final String id;
  final String nameAr;
  final String nameEn;
  final String iconKey;
  final int colorHex;
  final bool isPredefined;
  final List<SceneAction> actions;

  const SceneModel({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.iconKey,
    this.colorHex = 0xFF22D3EE,
    this.isPredefined = false,
    this.actions = const [],
  });

  String localizedName(bool isArabic) => isArabic ? nameAr : nameEn;

  SceneModel copyWith({
    String? nameAr,
    String? nameEn,
    String? iconKey,
    int? colorHex,
    List<SceneAction>? actions,
  }) {
    return SceneModel(
      id: id,
      nameAr: nameAr ?? this.nameAr,
      nameEn: nameEn ?? this.nameEn,
      iconKey: iconKey ?? this.iconKey,
      colorHex: colorHex ?? this.colorHex,
      isPredefined: isPredefined,
      actions: actions ?? this.actions,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name_ar': nameAr,
        'name_en': nameEn,
        'icon_key': iconKey,
        'color_hex': colorHex,
        'is_predefined': isPredefined ? 1 : 0,
      };

  factory SceneModel.fromMap(
    Map<String, dynamic> map, {
    List<SceneAction> actions = const [],
  }) =>
      SceneModel(
        id: map['id'] as String,
        nameAr: map['name_ar'] as String,
        nameEn: map['name_en'] as String,
        iconKey: map['icon_key'] as String? ?? 'auto_awesome',
        colorHex: map['color_hex'] as int? ?? 0xFF22D3EE,
        isPredefined: (map['is_predefined'] as int? ?? 0) == 1,
        actions: actions,
      );
}
