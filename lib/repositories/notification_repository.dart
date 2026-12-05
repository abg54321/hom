import '../core/database/database_helper.dart';
import '../models/notification_model.dart';

class NotificationRepository {
  final DatabaseHelper _dbHelper;

  NotificationRepository([DatabaseHelper? dbHelper])
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<NotificationModel>> getAll({int limit = 50}) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'notifications',
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(NotificationModel.fromMap).toList();
  }

  Future<void> add(NotificationModel notification) async {
    final db = await _dbHelper.database;
    await db.insert('notifications', notification.toMap());
  }

  Future<void> markAllRead() async {
    final db = await _dbHelper.database;
    await db.update('notifications', {'is_read': 1});
  }
}
