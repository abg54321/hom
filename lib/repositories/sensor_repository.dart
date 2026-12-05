import '../core/database/database_helper.dart';
import '../models/sensor_model.dart';

class SensorRepository {
  final DatabaseHelper _dbHelper;

  SensorRepository([DatabaseHelper? dbHelper])
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<SensorModel>> getAll() async {
    final db = await _dbHelper.database;
    final rows = await db.query('sensors');
    return rows.map(SensorModel.fromMap).toList();
  }

  Future<void> upsert(SensorModel sensor) async {
    final db = await _dbHelper.database;
    final updated = await db.update(
      'sensors',
      sensor.toMap(),
      where: 'id = ?',
      whereArgs: [sensor.id],
    );
    if (updated == 0) {
      await db.insert('sensors', sensor.toMap());
    }
  }

  Future<void> recordReading(SensorReading reading) async {
    final db = await _dbHelper.database;
    await db.insert('sensor_readings', reading.toMap());
    // Keep last 120 readings per sensor to prevent unbounded growth
    await db.rawDelete(
      '''
      DELETE FROM sensor_readings
      WHERE sensor_id = ? AND id NOT IN (
        SELECT id FROM sensor_readings
        WHERE sensor_id = ?
        ORDER BY id DESC
        LIMIT 120
      )
      ''',
      [reading.sensorId, reading.sensorId],
    );
  }

  Future<List<SensorReading>> getReadings(String sensorId,
      {int limit = 24}) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'sensor_readings',
      where: 'sensor_id = ?',
      whereArgs: [sensorId],
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(SensorReading.fromMap).toList().reversed.toList();
  }
}
