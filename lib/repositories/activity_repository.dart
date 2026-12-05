import '../core/database/database_helper.dart';
import '../models/activity_log_model.dart';

class ActivityRepository {
  final DatabaseHelper _dbHelper;

  ActivityRepository([DatabaseHelper? dbHelper])
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<ActivityLogModel>> getRecent({int limit = 50}) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'activity_logs',
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(ActivityLogModel.fromMap).toList();
  }

  Future<void> add(ActivityLogModel log) async {
    final db = await _dbHelper.database;
    await db.insert('activity_logs', log.toMap());
  }
}
