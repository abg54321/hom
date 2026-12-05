import '../core/database/database_helper.dart';
import '../models/room_model.dart';

class RoomRepository {
  final DatabaseHelper _dbHelper;

  RoomRepository([DatabaseHelper? dbHelper])
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<RoomModel>> getAll() async {
    final db = await _dbHelper.database;
    final rows = await db.query('rooms', orderBy: 'sort_order ASC');
    return rows.map(RoomModel.fromMap).toList();
  }

  Future<void> upsert(RoomModel room) async {
    final db = await _dbHelper.database;
    final updated = await db.update(
      'rooms',
      room.toMap(),
      where: 'id = ?',
      whereArgs: [room.id],
    );
    if (updated == 0) {
      await db.insert('rooms', room.toMap());
    }
  }

  Future<void> delete(String id) async {
    final db = await _dbHelper.database;
    await db.delete('rooms', where: 'id = ?', whereArgs: [id]);
  }
}
