import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import '../constants/app_constants.dart';
import 'database_schema.dart';
import 'seed_data.dart';

class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  Database? _db;

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  /// Allows injecting an in-memory or custom factory database for automated tests.
  Future<void> initForTesting(Database db) async {
    _db = db;
    await _onConfigure(db);
    await _onCreate(db, AppConstants.dbSchemaVersion);
  }

  Future<Database> _initDatabase() async {
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
      return openDatabase(
        AppConstants.dbName,
        version: AppConstants.dbSchemaVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );
    }
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, AppConstants.dbName);
    return openDatabase(
      fullPath,
      version: AppConstants.dbSchemaVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.transaction((txn) async {
      for (final sql in DatabaseSchema.createTables) {
        await txn.execute(sql);
      }
      for (final idx in DatabaseSchema.createIndexes) {
        await txn.execute(idx);
      }
      await DatabaseSeedData.seedAll(txn);
    });
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Future schema migrations handled cleanly here
    if (oldVersion < newVersion) {
      for (final sql in DatabaseSchema.createTables) {
        await db.execute(sql);
      }
      for (final idx in DatabaseSchema.createIndexes) {
        await db.execute(idx);
      }
    }
  }

  Future<void> resetDemoData() async {
    final db = await database;
    await db.transaction((txn) async {
      final tables = [
        'notifications',
        'ai_conversations',
        'energy_records',
        'activity_logs',
        'schedules',
        'scene_actions',
        'scenes',
        'automation_actions',
        'automation_conditions',
        'automations',
        'sensor_readings',
        'sensors',
        'devices',
        'rooms',
      ];
      for (final table in tables) {
        await txn.delete(table);
      }
      await DatabaseSeedData.seedAll(txn);
    });
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }
}
