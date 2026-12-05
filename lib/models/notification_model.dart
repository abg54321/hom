class NotificationModel {
  final int? id;
  final String titleAr;
  final String titleEn;
  final String bodyAr;
  final String bodyEn;
  final String severity; // info, warning, security
  final bool isRead;
  final DateTime createdAt;

  const NotificationModel({
    this.id,
    required this.titleAr,
    required this.titleEn,
    required this.bodyAr,
    required this.bodyEn,
    this.severity = 'info',
    this.isRead = false,
    required this.createdAt,
  });

  String localizedTitle(bool isArabic) => isArabic ? titleAr : titleEn;
  String localizedBody(bool isArabic) => isArabic ? bodyAr : bodyEn;

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'title_ar': titleAr,
        'title_en': titleEn,
        'body_ar': bodyAr,
        'body_en': bodyEn,
        'severity': severity,
        'is_read': isRead ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
      };

  factory NotificationModel.fromMap(Map<String, dynamic> map) =>
      NotificationModel(
        id: map['id'] as int?,
        titleAr: map['title_ar'] as String,
        titleEn: map['title_en'] as String,
        bodyAr: map['body_ar'] as String,
        bodyEn: map['body_en'] as String,
        severity: map['severity'] as String? ?? 'info',
        isRead: (map['is_read'] as int? ?? 0) == 1,
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}
