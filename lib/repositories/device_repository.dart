import '../core/database/database_helper.dart';
import '../models/device_model.dart';

class DeviceRepository {
  final DatabaseHelper _dbHelper;

  DeviceRepository([DatabaseHelper? dbHelper])
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<DeviceModel>> getAll() async {
    final db = await _dbHelper.database;
    final rows = await db.query('devices', orderBy: 'room_id ASC, name_en ASC');
    return rows.map(DeviceModel.fromMap).toList();
  }

  Future<List<DeviceModel>> getByRoom(String roomId) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'devices',
      where: 'room_id = ?',
      whereArgs: [roomId],
    );
    return rows.map(DeviceModel.fromMap).toList();
  }

  Future<void> upsert(DeviceModel device) async {
    final db = await _dbHelper.database;
    final updated = await db.update(
      'devices',
      device.toMap(),
      where: 'id = ?',
      whereArgs: [device.id],
    );
    if (updated == 0) {
      await db.insert('devices', device.toMap());
    }
  }

  Future<void> delete(String id) async {
    final db = await _dbHelper.database;
    await db.delete('devices', where: 'id = ?', whereArgs: [id]);
  }
}
