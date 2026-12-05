import 'package:sqflite/sqflite.dart';
import '../core/database/database_helper.dart';
import '../models/scene_model.dart';

class SceneRepository {
  final DatabaseHelper _dbHelper;

  SceneRepository([DatabaseHelper? dbHelper])
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<SceneModel>> getAll() async {
    final db = await _dbHelper.database;
    final sceneRows = await db.query('scenes');
    final actionRows = await db.query('scene_actions');

    final actionMap = <String, List<SceneAction>>{};
    for (final row in actionRows) {
      final a = SceneAction.fromMap(row);
      actionMap.putIfAbsent(a.sceneId, () => []).add(a);
    }

    return sceneRows.map((row) {
      final id = row['id'] as String;
      return SceneModel.fromMap(row, actions: actionMap[id] ?? []);
    }).toList();
  }

  Future<void> upsert(SceneModel scene) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      final updated = await txn.update(
        'scenes',
        scene.toMap(),
        where: 'id = ?',
        whereArgs: [scene.id],
      );
      if (updated == 0) {
        await txn.insert('scenes', scene.toMap());
      }
      await txn.delete('scene_actions',
          where: 'scene_id = ?', whereArgs: [scene.id]);
      for (final a in scene.actions) {
        await txn.insert('scene_actions', a.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> delete(String id) async {
    final db = await _dbHelper.database;
    await db.delete('scenes', where: 'id = ?', whereArgs: [id]);
  }
}
