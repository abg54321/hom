-- NEXUS Smart Home AI — Phase 01 PostgreSQL Schema

CREATE TABLE IF NOT EXISTS schema_migrations (
  version TEXT PRIMARY KEY,
  applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'owner',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS refresh_tokens (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token_hash TEXT NOT NULL UNIQUE,
  expires_at TIMESTAMPTZ NOT NULL,
  revoked BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user ON refresh_tokens(user_id);

CREATE TABLE IF NOT EXISTS homes (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  city TEXT,
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  timezone TEXT NOT NULL DEFAULT 'Asia/Baghdad',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_homes_user ON homes(user_id);

CREATE TABLE IF NOT EXISTS rooms (
  id TEXT PRIMARY KEY,
  home_id TEXT NOT NULL REFERENCES homes(id) ON DELETE CASCADE,
  name_ar TEXT NOT NULL,
  name_en TEXT NOT NULL,
  icon_key TEXT NOT NULL DEFAULT 'living',
  is_outdoor BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_rooms_home ON rooms(home_id);

CREATE TABLE IF NOT EXISTS device_types (
  id TEXT PRIMARY KEY,
  code TEXT NOT NULL UNIQUE,
  name_ar TEXT NOT NULL,
  name_en TEXT NOT NULL,
  category TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS devices (
  id TEXT PRIMARY KEY,
  home_id TEXT NOT NULL REFERENCES homes(id) ON DELETE CASCADE,
  room_id TEXT REFERENCES rooms(id) ON DELETE SET NULL,
  device_type_id TEXT NOT NULL REFERENCES device_types(id),
  name_ar TEXT NOT NULL,
  name_en TEXT NOT NULL,
  source_mode TEXT NOT NULL DEFAULT 'simulated' CHECK (source_mode IN ('real', 'simulated', 'offline')),
  is_online BOOLEAN NOT NULL DEFAULT FALSE,
  is_on BOOLEAN NOT NULL DEFAULT FALSE,
  state_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  last_seen_at TIMESTAMPTZ,
  last_reading_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_devices_home ON devices(home_id);
CREATE INDEX IF NOT EXISTS idx_devices_room ON devices(room_id);

CREATE TABLE IF NOT EXISTS device_readings (
  id SERIAL PRIMARY KEY,
  device_id TEXT NOT NULL REFERENCES devices(id) ON DELETE CASCADE,
  reading_type TEXT NOT NULL CHECK (reading_type IN ('temperature', 'humidity', 'voltage', 'current', 'power', 'energy')),
  reading_value DOUBLE PRECISION NOT NULL,
  unit TEXT NOT NULL,
  data_source TEXT NOT NULL DEFAULT 'simulated' CHECK (data_source IN ('real', 'simulated')),
  recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_device_readings_device_time ON device_readings(device_id, recorded_at DESC);

CREATE TABLE IF NOT EXISTS energy_consumption (
  id SERIAL PRIMARY KEY,
  home_id TEXT NOT NULL REFERENCES homes(id) ON DELETE CASCADE,
  device_id TEXT REFERENCES devices(id) ON DELETE SET NULL,
  watts DOUBLE PRECISION NOT NULL CHECK (watts >= 0),
  kwh DOUBLE PRECISION NOT NULL CHECK (kwh >= 0),
  cost DOUBLE PRECISION NOT NULL DEFAULT 0,
  data_source TEXT NOT NULL DEFAULT 'simulated' CHECK (data_source IN ('real', 'simulated')),
  recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_energy_home_time ON energy_consumption(home_id, recorded_at DESC);

CREATE TABLE IF NOT EXISTS energy_tariffs (
  id TEXT PRIMARY KEY,
  home_id TEXT NOT NULL UNIQUE REFERENCES homes(id) ON DELETE CASCADE,
  currency TEXT NOT NULL DEFAULT 'USD',
  rate_per_kwh DOUBLE PRECISION NOT NULL DEFAULT 0.12 CHECK (rate_per_kwh >= 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS user_settings (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  temperature_unit TEXT NOT NULL DEFAULT 'C' CHECK (temperature_unit IN ('C', 'F')),
  currency TEXT NOT NULL DEFAULT 'USD',
  weather_mode TEXT NOT NULL DEFAULT 'gps' CHECK (weather_mode IN ('gps', 'manual', 'simulation')),
  manual_city TEXT,
  manual_lat DOUBLE PRECISION,
  manual_lon DOUBLE PRECISION,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS activity_logs (
  id SERIAL PRIMARY KEY,
  user_id TEXT REFERENCES users(id) ON DELETE SET NULL,
  home_id TEXT REFERENCES homes(id) ON DELETE CASCADE,
  device_id TEXT REFERENCES devices(id) ON DELETE SET NULL,
  event_type TEXT NOT NULL,
  source TEXT NOT NULL,
  description TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_activity_logs_home ON activity_logs(home_id, created_at DESC);
