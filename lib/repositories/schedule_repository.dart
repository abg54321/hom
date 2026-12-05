import '../core/database/database_helper.dart';
import '../models/schedule_model.dart';

class ScheduleRepository {
  final DatabaseHelper _dbHelper;

  ScheduleRepository([DatabaseHelper? dbHelper])
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<ScheduleModel>> getAll() async {
    final db = await _dbHelper.database;
    final rows = await db.query('schedules', orderBy: 'hour ASC, minute ASC');
    return rows.map(ScheduleModel.fromMap).toList();
  }

  Future<void> upsert(ScheduleModel schedule) async {
    final db = await _dbHelper.database;
    final updated = await db.update(
      'schedules',
      schedule.toMap(),
      where: 'id = ?',
      whereArgs: [schedule.id],
    );
    if (updated == 0) {
      await db.insert('schedules', schedule.toMap());
    }
  }

  Future<void> delete(String id) async {
    final db = await _dbHelper.database;
    await db.delete('schedules', where: 'id = ?', whereArgs: [id]);
  }
}
