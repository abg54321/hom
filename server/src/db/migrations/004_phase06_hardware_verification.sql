-- NEXUS Smart Home AI — Phase 06.2 Hardware Verification & Pairing Security

ALTER TABLE devices
  ADD COLUMN IF NOT EXISTS hardware_id TEXT,
  ADD COLUMN IF NOT EXISTS device_secret_hash TEXT,
  ADD COLUMN IF NOT EXISTS is_verified BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_devices_hardware_id ON devices(hardware_id);

CREATE TABLE IF NOT EXISTS device_pairing_tokens (
  id TEXT PRIMARY KEY,
  home_id TEXT NOT NULL REFERENCES homes(id) ON DELETE CASCADE,
  device_id TEXT NOT NULL REFERENCES devices(id) ON DELETE CASCADE,
  created_by TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token_hash TEXT NOT NULL UNIQUE,
  expires_at TIMESTAMPTZ NOT NULL,
  consumed_at TIMESTAMPTZ,
  revoked BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_pairing_tokens_device ON device_pairing_tokens(device_id, created_at DESC);
