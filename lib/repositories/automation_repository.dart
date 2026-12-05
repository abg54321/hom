import 'package:sqflite/sqflite.dart';
import '../core/database/database_helper.dart';
import '../models/automation_model.dart';

class AutomationRepository {
  final DatabaseHelper _dbHelper;

  AutomationRepository([DatabaseHelper? dbHelper])
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<AutomationRule>> getAll() async {
    final db = await _dbHelper.database;
    final ruleRows = await db.query('automations');
    final condRows = await db.query('automation_conditions');
    final actRows = await db.query('automation_actions');

    final condMap = <String, List<AutomationCondition>>{};
    for (final r in condRows) {
      final c = AutomationCondition.fromMap(r);
      condMap.putIfAbsent(c.automationId, () => []).add(c);
    }

    final actMap = <String, List<AutomationAction>>{};
    for (final r in actRows) {
      final a = AutomationAction.fromMap(r);
      actMap.putIfAbsent(a.automationId, () => []).add(a);
    }

    return ruleRows.map((r) {
      final id = r['id'] as String;
      return AutomationRule.fromMap(
        r,
        conditions: condMap[id] ?? [],
        actions: actMap[id] ?? [],
      );
    }).toList();
  }

  Future<void> upsert(AutomationRule rule) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      final updated = await txn.update(
        'automations',
        rule.toMap(),
        where: 'id = ?',
        whereArgs: [rule.id],
      );
      if (updated == 0) {
        await txn.insert('automations', rule.toMap());
      }
      await txn.delete('automation_conditions',
          where: 'automation_id = ?', whereArgs: [rule.id]);
      await txn.delete('automation_actions',
          where: 'automation_id = ?', whereArgs: [rule.id]);
      for (final c in rule.conditions) {
        await txn.insert('automation_conditions', c.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final a in rule.actions) {
        await txn.insert('automation_actions', a.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<void> delete(String id) async {
    final db = await _dbHelper.database;
    await db.delete('automations', where: 'id = ?', whereArgs: [id]);
  }
}
