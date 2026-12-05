class AiMessageModel {
  final int? id;
  final String role; // user, assistant, system
  final String content;
  final String? toolName;
  final String? provider; // openrouter, local_mock
  final DateTime createdAt;

  const AiMessageModel({
    this.id,
    required this.role,
    required this.content,
    this.toolName,
    this.provider,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'role': role,
        'content': content,
        'tool_name': toolName,
        'provider': provider,
        'created_at': createdAt.toIso8601String(),
      };

  factory AiMessageModel.fromMap(Map<String, dynamic> map) => AiMessageModel(
        id: map['id'] as int?,
        role: map['role'] as String,
        content: map['content'] as String,
        toolName: map['tool_name'] as String?,
        provider: map['provider'] as String?,
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}
