import '../core/database/database_helper.dart';
import '../models/energy_record_model.dart';

class EnergyRepository {
  final DatabaseHelper _dbHelper;

  EnergyRepository([DatabaseHelper? dbHelper])
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<void> record(EnergyRecordModel record) async {
    final db = await _dbHelper.database;
    await db.insert('energy_records', record.toMap());
    // Keep last 500 records
    await db.rawDelete('''
      DELETE FROM energy_records
      WHERE id NOT IN (
        SELECT id FROM energy_records ORDER BY id DESC LIMIT 500
      )
    ''');
  }

  Future<List<EnergyRecordModel>> getRecent({int limit = 48}) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'energy_records',
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(EnergyRecordModel.fromMap).toList().reversed.toList();
  }

  Future<double> getTotalKwhSince(DateTime since) async {
    final db = await _dbHelper.database;
    final res = await db.rawQuery(
      'SELECT COALESCE(SUM(kwh), 0.0) AS total FROM energy_records WHERE recorded_at >= ?',
      [since.toIso8601String()],
    );
    return (res.first['total'] as num?)?.toDouble() ?? 0.0;
  }
}
