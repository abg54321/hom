import crypto from 'node:crypto';
import { query } from '../db/database.js';

const HARDWARE_ID_RE = /^[a-zA-Z0-9_:-]{4,64}$/;
const DEFAULT_PAIRING_TTL_SECONDS = 300;
const MIN_PAIRING_TTL_SECONDS = 30;
const MAX_PAIRING_TTL_SECONDS = 900;

function hashToken(rawToken) {
  return crypto.createHash('sha256').update(String(rawToken)).digest('hex');
}

export function hashDeviceSecret(secret) {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(String(secret), salt, 64).toString('hex');
  return `${salt}:${derived}`;
}

export function verifyDeviceSecretHash(secret, storedHash) {
  if (typeof secret !== 'string' || !secret || typeof storedHash !== 'string') {
    return false;
  }
  const parts = storedHash.split(':');
  if (parts.length !== 2) return false;
  const [salt, expectedHex] = parts;
  if (!salt || !expectedHex) return false;
  try {
    const derived = crypto.scryptSync(secret, salt, 64);
    const expected = Buffer.from(expectedHex, 'hex');
    if (derived.length !== expected.length) return false;
    return crypto.timingSafeEqual(derived, expected);
  } catch {
    return false;
  }
}

function generateDeviceSecret() {
  return crypto.randomBytes(32).toString('hex');
}

function generatePairingToken() {
  return `nxp_${crypto.randomBytes(24).toString('hex')}`;
}

async function getAuthorizedDevice(userId, deviceId, { role } = {}) {
  const isDeveloper = role === 'developer';
  const sql = isDeveloper
    ? `SELECT d.id, d.home_id, d.room_id, d.name_ar, d.name_en, d.source_mode,
              d.hardware_id, d.is_verified, d.verified_at, d.is_online, h.user_id AS owner_id
       FROM devices d
       JOIN homes h ON h.id = d.home_id
       WHERE d.id = $1`
    : `SELECT d.id, d.home_id, d.room_id, d.name_ar, d.name_en, d.source_mode,
              d.hardware_id, d.is_verified, d.verified_at, d.is_online, h.user_id AS owner_id
       FROM devices d
       JOIN homes h ON h.id = d.home_id
       WHERE d.id = $1 AND h.user_id = $2`;
  const params = isDeveloper ? [deviceId] : [deviceId, userId];
  const res = await query(sql, params);
  if (res.rows.length === 0) {
    const err = new Error('Device not found or access denied');
    err.statusCode = 404;
    throw err;
  }
  return res.rows[0];
}

export async function initiatePairing(userId, deviceId, { ttlSeconds, role } = {}) {
  if (!deviceId) {
    const err = new Error('device_id is required');
    err.statusCode = 400;
    throw err;
  }

  const dev = await getAuthorizedDevice(userId, deviceId, { role });

  const requestedTtl = Number(ttlSeconds ?? DEFAULT_PAIRING_TTL_SECONDS);
  const safeTtl = Number.isFinite(requestedTtl)
    ? Math.min(MAX_PAIRING_TTL_SECONDS, Math.max(MIN_PAIRING_TTL_SECONDS, Math.floor(requestedTtl)))
    : DEFAULT_PAIRING_TTL_SECONDS;

  // Revoke any unconsumed active pairing tokens for this device
  await query(
    `UPDATE device_pairing_tokens
     SET revoked = TRUE
     WHERE device_id = $1 AND consumed_at IS NULL AND revoked = FALSE`,
    [dev.id]
  );

  const rawToken = generatePairingToken();
  const tokenHash = hashToken(rawToken);
  const tokenId = `pair_${crypto.randomUUID()}`;
  const expiresAt = new Date(Date.now() + safeTtl * 1000).toISOString();

  await query(
    `INSERT INTO device_pairing_tokens (id, home_id, device_id, created_by, token_hash, expires_at)
     VALUES ($1, $2, $3, $4, $5, $6)`,
    [tokenId, dev.home_id, dev.id, userId, tokenHash, expiresAt]
  );

  await query(
    `INSERT INTO activity_logs (user_id, home_id, device_id, event_type, source, description)
     VALUES ($1, $2, $3, 'pairing_initiated', 'user', $4)`,
    [userId, dev.home_id, dev.id, `Initiated hardware pairing for ${dev.name_en}`]
  );

  return {
    pairingId: tokenId,
    pairingToken: rawToken,
    deviceId: dev.id,
    homeId: dev.home_id,
    expiresAt,
  };
}

export async function completePairing({ pairingToken, hardwareId, deviceId } = {}) {
  const tokenStr = typeof pairingToken === 'string' ? pairingToken.trim() : '';
  const hwId = typeof hardwareId === 'string' ? hardwareId.trim() : '';

  if (!tokenStr) {
    const err = new Error('pairing_token is required');
    err.statusCode = 400;
    throw err;
  }
  if (!HARDWARE_ID_RE.test(hwId)) {
    const err = new Error('Valid hardware_id (4-64 alphanumeric, _, :, -) is required');
    err.statusCode = 400;
    throw err;
  }

  const tokenHash = hashToken(tokenStr);
  const tokenRes = await query(
    `SELECT id, home_id, device_id, created_by, expires_at, consumed_at, revoked
     FROM device_pairing_tokens
     WHERE token_hash = $1`,
    [tokenHash]
  );

  if (tokenRes.rows.length === 0) {
    const err = new Error('Invalid pairing token');
    err.statusCode = 401;
    throw err;
  }

  const tokenRow = tokenRes.rows[0];
  if (tokenRow.revoked) {
    const err = new Error('Pairing token has been revoked');
    err.statusCode = 401;
    throw err;
  }
  if (tokenRow.consumed_at) {
    const err = new Error('Pairing token has already been used');
    err.statusCode = 409;
    throw err;
  }
  if (new Date(tokenRow.expires_at).getTime() <= Date.now()) {
    const err = new Error('Pairing token has expired');
    err.statusCode = 401;
    throw err;
  }
  if (deviceId && String(deviceId).trim() !== tokenRow.device_id) {
    const err = new Error('Pairing token does not match target device');
    err.statusCode = 403;
    throw err;
  }

  // Prevent binding the same hardware_id to a different device
  const hwConflict = await query(
    `SELECT id FROM devices WHERE hardware_id = $1 AND id <> $2`,
    [hwId, tokenRow.device_id]
  );
  if (hwConflict.rows.length > 0) {
    const err = new Error('hardware_id is already paired to another device');
    err.statusCode = 409;
    throw err;
  }

  const now = new Date().toISOString();
  // Atomically consume token to prevent race-condition replay
  const consumeRes = await query(
    `UPDATE device_pairing_tokens
     SET consumed_at = $1
     WHERE id = $2 AND consumed_at IS NULL AND revoked = FALSE
     RETURNING id`,
    [now, tokenRow.id]
  );
  if (consumeRes.rows.length === 0) {
    const err = new Error('Pairing token has already been consumed');
    err.statusCode = 409;
    throw err;
  }

  const deviceSecret = generateDeviceSecret();
  const secretHash = hashDeviceSecret(deviceSecret);

  await query(
    `UPDATE devices
     SET hardware_id = $1,
         device_secret_hash = $2,
         is_verified = TRUE,
         verified_at = $3,
         is_online = TRUE,
         last_seen_at = $3,
         updated_at = $3
     WHERE id = $4`,
    [hwId, secretHash, now, tokenRow.device_id]
  );

  await query(
    `INSERT INTO activity_logs (user_id, home_id, device_id, event_type, source, description)
     VALUES ($1, $2, $3, 'device_paired', 'system', $4)`,
    [tokenRow.created_by, tokenRow.home_id, tokenRow.device_id, `Verified hardware ${hwId}`]
  );

  const devRes = await query(
    `SELECT id, home_id, room_id, source_mode, hardware_id, is_verified, verified_at
     FROM devices WHERE id = $1`,
    [tokenRow.device_id]
  );

  return {
    deviceId: devRes.rows[0].id,
    homeId: devRes.rows[0].home_id,
    roomId: devRes.rows[0].room_id,
    hardwareId: devRes.rows[0].hardware_id,
    isVerified: Boolean(devRes.rows[0].is_verified),
    verifiedAt: devRes.rows[0].verified_at,
    deviceSecret, // Returned once at pairing; only hash is persisted
  };
}

export async function verifyDeviceCredentials({ deviceId, hardwareId, homeId, deviceSecret } = {}) {
  const devId = typeof deviceId === 'string' ? deviceId.trim() : '';
  if (!devId) {
    return { verified: false, reason: 'MISSING_DEVICE_ID' };
  }

  const res = await query(
    `SELECT id, home_id, room_id, hardware_id, device_secret_hash,
            is_verified, verified_at, source_mode, is_online
     FROM devices
     WHERE id = $1`,
    [devId]
  );
  if (res.rows.length === 0) {
    return { verified: false, reason: 'DEVICE_NOT_FOUND' };
  }

  const dev = res.rows[0];
  if (!dev.is_verified || !dev.device_secret_hash) {
    return { verified: false, reason: 'UNVERIFIED_DEVICE' };
  }
  if (homeId && dev.home_id !== String(homeId).trim()) {
    return { verified: false, reason: 'HOME_MISMATCH' };
  }
  if (!hardwareId || dev.hardware_id !== String(hardwareId).trim()) {
    return { verified: false, reason: 'HARDWARE_ID_MISMATCH' };
  }
  if (!verifyDeviceSecretHash(deviceSecret, dev.device_secret_hash)) {
    return { verified: false, reason: 'INVALID_SECRET' };
  }

  return {
    verified: true,
    device: {
      id: dev.id,
      homeId: dev.home_id,
      roomId: dev.room_id,
      hardwareId: dev.hardware_id,
      sourceMode: dev.source_mode,
      isVerified: Boolean(dev.is_verified),
      verifiedAt: dev.verified_at,
    },
  };
}

export async function rotateDeviceSecret(userId, deviceId, { role } = {}) {
  const dev = await getAuthorizedDevice(userId, deviceId, { role });
  if (!dev.is_verified || !dev.hardware_id) {
    const err = new Error('Device must be paired and verified before rotating secret');
    err.statusCode = 409;
    throw err;
  }

  const newSecret = generateDeviceSecret();
  const newHash = hashDeviceSecret(newSecret);
  const now = new Date().toISOString();

  await query(
    `UPDATE devices SET device_secret_hash = $1, updated_at = $2 WHERE id = $3`,
    [newHash, now, dev.id]
  );

  await query(
    `INSERT INTO activity_logs (user_id, home_id, device_id, event_type, source, description)
     VALUES ($1, $2, $3, 'device_secret_rotated', 'user', $4)`,
    [userId, dev.home_id, dev.id, `Rotated device secret for ${dev.name_en}`]
  );

  return {
    deviceId: dev.id,
    homeId: dev.home_id,
    hardwareId: dev.hardware_id,
    deviceSecret: newSecret,
    rotatedAt: now,
  };
}

export async function unbindDevice(userId, deviceId, { role } = {}) {
  const dev = await getAuthorizedDevice(userId, deviceId, { role });
  const now = new Date().toISOString();

  await query(
    `UPDATE devices
     SET hardware_id = NULL,
         device_secret_hash = NULL,
         is_verified = FALSE,
         verified_at = NULL,
         is_online = CASE WHEN source_mode = 'real' THEN FALSE ELSE is_online END,
         updated_at = $1
     WHERE id = $2`,
    [now, dev.id]
  );

  await query(
    `UPDATE device_pairing_tokens
     SET revoked = TRUE
     WHERE device_id = $1 AND consumed_at IS NULL AND revoked = FALSE`,
    [dev.id]
  );

  await query(
    `INSERT INTO activity_logs (user_id, home_id, device_id, event_type, source, description)
     VALUES ($1, $2, $3, 'device_unbound', 'user', $4)`,
    [userId, dev.home_id, dev.id, `Unbound hardware from ${dev.name_en}`]
  );

  return {
    deviceId: dev.id,
    homeId: dev.home_id,
    isVerified: false,
    unbound: true,
    unboundAt: now,
  };
}

export async function getDeviceVerificationStatus(userId, deviceId, { role } = {}) {
  const dev = await getAuthorizedDevice(userId, deviceId, { role });
  return {
    deviceId: dev.id,
    homeId: dev.home_id,
    hardwareId: dev.hardware_id,
    sourceMode: dev.source_mode,
    isVerified: Boolean(dev.is_verified),
    verifiedAt: dev.verified_at,
    isOnline: Boolean(dev.is_online),
  };
}
