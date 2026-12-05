-- NEXUS Smart Home AI — Phase 02 Simulation, Automation & MQTT Tables

INSERT INTO device_types (id, code, name_ar, name_en, category)
VALUES ('type_door_sensor', 'door_sensor', 'حساس الباب', 'Door Sensor', 'security')
ON CONFLICT (code) DO NOTHING;

CREATE TABLE IF NOT EXISTS automation_rules (
  id TEXT PRIMARY KEY,
  home_id TEXT NOT NULL REFERENCES homes(id) ON DELETE CASCADE,
  name_ar TEXT NOT NULL,
  name_en TEXT NOT NULL,
  rule_type TEXT NOT NULL CHECK (rule_type IN ('scheduled_on', 'scheduled_off', 'scene_sleep', 'scene_away', 'energy_saving')),
  trigger_hour INTEGER,
  trigger_minute INTEGER,
  target_device_id TEXT REFERENCES devices(id) ON DELETE CASCADE,
  is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  last_executed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_automation_rules_home ON automation_rules(home_id);

CREATE TABLE IF NOT EXISTS simulation_logs (
  id SERIAL PRIMARY KEY,
  home_id TEXT REFERENCES homes(id) ON DELETE CASCADE,
  device_id TEXT REFERENCES devices(id) ON DELETE SET NULL,
  level TEXT NOT NULL DEFAULT 'info',
  message TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_sim_logs_time ON simulation_logs(created_at DESC);

CREATE TABLE IF NOT EXISTS mqtt_messages (
  id SERIAL PRIMARY KEY,
  topic TEXT NOT NULL,
  direction TEXT NOT NULL CHECK (direction IN ('publish', 'subscribe')),
  qos INTEGER NOT NULL DEFAULT 0,
  payload TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_mqtt_msg_time ON mqtt_messages(created_at DESC);
