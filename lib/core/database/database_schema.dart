class DatabaseSchema {
  DatabaseSchema._();

  static const List<String> createTables = [
    '''
    CREATE TABLE IF NOT EXISTS rooms (
      id TEXT PRIMARY KEY,
      name_ar TEXT NOT NULL,
      name_en TEXT NOT NULL,
      icon_key TEXT NOT NULL DEFAULT 'living',
      temperature REAL NOT NULL DEFAULT 24.0,
      humidity REAL NOT NULL DEFAULT 45.0,
      is_outdoor INTEGER NOT NULL DEFAULT 0,
      sort_order INTEGER NOT NULL DEFAULT 0
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS devices (
      id TEXT PRIMARY KEY,
      room_id TEXT NOT NULL,
      name_ar TEXT NOT NULL,
      name_en TEXT NOT NULL,
      type TEXT NOT NULL,
      is_on INTEGER NOT NULL DEFAULT 0,
      power_watts REAL NOT NULL DEFAULT 0.0,
      state_json TEXT NOT NULL DEFAULT '{}',
      updated_at TEXT NOT NULL,
      FOREIGN KEY (room_id) REFERENCES rooms(id) ON DELETE CASCADE
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS sensors (
      id TEXT PRIMARY KEY,
      room_id TEXT,
      name_ar TEXT NOT NULL,
      name_en TEXT NOT NULL,
      type TEXT NOT NULL,
      value REAL NOT NULL DEFAULT 0.0,
      unit TEXT NOT NULL DEFAULT '',
      status TEXT NOT NULL DEFAULT 'normal',
      updated_at TEXT NOT NULL,
      FOREIGN KEY (room_id) REFERENCES rooms(id) ON DELETE SET NULL
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS sensor_readings (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      sensor_id TEXT NOT NULL,
      value REAL NOT NULL,
      recorded_at TEXT NOT NULL,
      FOREIGN KEY (sensor_id) REFERENCES sensors(id) ON DELETE CASCADE
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS automations (
      id TEXT PRIMARY KEY,
      name_ar TEXT NOT NULL,
      name_en TEXT NOT NULL,
      is_enabled INTEGER NOT NULL DEFAULT 1,
      cooldown_seconds INTEGER NOT NULL DEFAULT 60,
      last_triggered_at TEXT,
      execution_count INTEGER NOT NULL DEFAULT 0
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS automation_conditions (
      id TEXT PRIMARY KEY,
      automation_id TEXT NOT NULL,
      type TEXT NOT NULL,
      target_id TEXT,
      operator TEXT NOT NULL DEFAULT 'eq',
      value TEXT NOT NULL,
      FOREIGN KEY (automation_id) REFERENCES automations(id) ON DELETE CASCADE
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS automation_actions (
      id TEXT PRIMARY KEY,
      automation_id TEXT NOT NULL,
      type TEXT NOT NULL,
      target_id TEXT,
      parameters_json TEXT NOT NULL DEFAULT '{}',
      FOREIGN KEY (automation_id) REFERENCES automations(id) ON DELETE CASCADE
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS scenes (
      id TEXT PRIMARY KEY,
      name_ar TEXT NOT NULL,
      name_en TEXT NOT NULL,
      icon_key TEXT NOT NULL DEFAULT 'auto_awesome',
      color_hex INTEGER NOT NULL DEFAULT 4280472558,
      is_predefined INTEGER NOT NULL DEFAULT 0
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS scene_actions (
      id TEXT PRIMARY KEY,
      scene_id TEXT NOT NULL,
      device_id TEXT NOT NULL,
      action_type TEXT NOT NULL,
      parameters_json TEXT NOT NULL DEFAULT '{}',
      FOREIGN KEY (scene_id) REFERENCES scenes(id) ON DELETE CASCADE,
      FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE CASCADE
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS schedules (
      id TEXT PRIMARY KEY,
      name_ar TEXT NOT NULL,
      name_en TEXT NOT NULL,
      target_type TEXT NOT NULL,
      target_id TEXT NOT NULL,
      action_type TEXT NOT NULL,
      schedule_type TEXT NOT NULL,
      hour INTEGER NOT NULL DEFAULT 20,
      minute INTEGER NOT NULL DEFAULT 0,
      weekdays_json TEXT NOT NULL DEFAULT '[1,2,3,4,5,6,7]',
      timer_minutes INTEGER,
      is_enabled INTEGER NOT NULL DEFAULT 1,
      last_run_at TEXT
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS activity_logs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      event_type TEXT NOT NULL,
      source TEXT NOT NULL,
      description_ar TEXT NOT NULL,
      description_en TEXT NOT NULL,
      device_id TEXT,
      room_id TEXT,
      created_at TEXT NOT NULL
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS energy_records (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      device_id TEXT,
      room_id TEXT,
      watts REAL NOT NULL,
      kwh REAL NOT NULL,
      recorded_at TEXT NOT NULL
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS ai_conversations (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      role TEXT NOT NULL,
      content TEXT NOT NULL,
      tool_name TEXT,
      provider TEXT,
      created_at TEXT NOT NULL
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS app_settings (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    );
    ''',
    '''
    CREATE TABLE IF NOT EXISTS notifications (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title_ar TEXT NOT NULL,
      title_en TEXT NOT NULL,
      body_ar TEXT NOT NULL,
      body_en TEXT NOT NULL,
      severity TEXT NOT NULL DEFAULT 'info',
      is_read INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    );
    ''',
  ];

  static const List<String> createIndexes = [
    'CREATE INDEX IF NOT EXISTS idx_devices_room ON devices(room_id);',
    'CREATE INDEX IF NOT EXISTS idx_sensor_readings_sensor ON sensor_readings(sensor_id, recorded_at);',
    'CREATE INDEX IF NOT EXISTS idx_energy_recorded ON energy_records(recorded_at);',
    'CREATE INDEX IF NOT EXISTS idx_activity_created ON activity_logs(created_at);',
  ];
}
