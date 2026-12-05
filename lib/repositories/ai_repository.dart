import '../core/database/database_helper.dart';
import '../models/ai_message_model.dart';

class AiRepository {
  final DatabaseHelper _dbHelper;

  AiRepository([DatabaseHelper? dbHelper])
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<AiMessageModel>> getHistory({int limit = 40}) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'ai_conversations',
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(AiMessageModel.fromMap).toList().reversed.toList();
  }

  Future<void> addMessage(AiMessageModel msg) async {
    final db = await _dbHelper.database;
    await db.insert('ai_conversations', msg.toMap());
  }

  Future<void> clearHistory() async {
    final db = await _dbHelper.database;
    await db.delete('ai_conversations');
  }
}
