import crypto from 'node:crypto';
import { query } from '../db/database.js';
import { mqttService } from '../mqtt/mqttService.js';
import { arduinoCloudService } from './arduinoService.js';
import {
  applyDeviceCommand,
  computeElectricalMetrics,
} from '../simulation/deviceSimulator.js';

const VALID_READING_TYPES = new Set([
  'temperature',
  'humidity',
  'voltage',
  'current',
  'power',
  'energy',
]);

const VALID_SOURCE_MODES = new Set(['real', 'simulated', 'offline']);

async function getPrimaryHomeId(userId) {
  const res = await query(
    `SELECT id FROM homes WHERE user_id = $1 ORDER BY created_at ASC LIMIT 1`,
    [userId]
  );
  if (res.rows.length === 0) {
    const err = new Error('No home found for user');
    err.statusCode = 404;
    throw err;
  }
  return res.rows[0].id;
}

export async function listDeviceTypes() {
  const res = await query(
    `SELECT id, code, name_ar, name_en, category FROM device_types ORDER BY id ASC`
  );
  return res.rows;
}

export async function listUserRooms(userId) {
  const homeId = await getPrimaryHomeId(userId);
  const res = await query(
    `SELECT id, home_id, name_ar, name_en, icon_key, is_outdoor FROM rooms WHERE home_id = $1 ORDER BY created_at ASC`,
    [homeId]
  );
  return res.rows;
}

export async function listUserDevices(userId) {
  const res = await query(
    `SELECT d.id, d.home_id, d.room_id, d.device_type_id, dt.code AS type_code,
            dt.name_ar AS type_name_ar, dt.name_en AS type_name_en,
            d.name_ar, d.name_en, d.source_mode, d.is_online, d.is_on,
            d.hardware_id, d.is_verified, d.verified_at,
            d.state_json, d.last_seen_at, d.last_reading_at, d.created_at, d.updated_at,
            r.name_ar AS room_name_ar, r.name_en AS room_name_en
     FROM devices d
     JOIN homes h ON h.id = d.home_id
     JOIN device_types dt ON dt.id = d.device_type_id
     LEFT JOIN rooms r ON r.id = d.room_id
     WHERE h.user_id = $1
     ORDER BY d.created_at DESC`,
    [userId]
  );
  return res.rows;
}

export async function createDevice(userId, body) {
  const homeId = await getPrimaryHomeId(userId);
  const nameAr = String(body.name_ar || body.name || '').trim();
  const nameEn = String(body.name_en || body.name || nameAr).trim();
  const typeCode = String(body.type_code || 'other').trim();
  const sourceMode = VALID_SOURCE_MODES.has(body.source_mode)
    ? body.source_mode
    : 'simulated';

  if (!nameAr && !nameEn) {
    const err = new Error('Device name is required');
    err.statusCode = 400;
    throw err;
  }

  const typeRes = await query(
    `SELECT id FROM device_types WHERE code = $1`,
    [typeCode]
  );
  if (typeRes.rows.length === 0) {
    const err = new Error(`Invalid device type_code: ${typeCode}`);
    err.statusCode = 400;
    throw err;
  }
  const deviceTypeId = typeRes.rows[0].id;

  let roomId = body.room_id || null;
  if (roomId) {
    const roomCheck = await query(
      `SELECT id FROM rooms WHERE id = $1 AND home_id = $2`,
      [roomId, homeId]
    );
    if (roomCheck.rows.length === 0) {
      const err = new Error('Room not found in user home');
      err.statusCode = 404;
      throw err;
    }
  }

  const deviceId = `dev_${crypto.randomUUID()}`;
  const isOnline = sourceMode !== 'offline' && Boolean(body.is_online ?? sourceMode === 'real');
  const isOn = Boolean(body.is_on ?? false);
  const now = new Date().toISOString();

  await query(
    `INSERT INTO devices (id, home_id, room_id, device_type_id, name_ar, name_en, source_mode, is_online, is_on, state_json, last_seen_at, updated_at)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10::jsonb, $11, $12)`,
    [
      deviceId,
      homeId,
      roomId,
      deviceTypeId,
      nameAr || nameEn,
      nameEn || nameAr,
      sourceMode,
      isOnline,
      isOn,
      JSON.stringify(body.state_json || {}),
      isOnline ? now : null,
      now,
    ]
  );

  await query(
    `INSERT INTO activity_logs (user_id, home_id, device_id, event_type, source, description)
     VALUES ($1, $2, $3, 'device_created', 'user', $4)`,
    [userId, homeId, deviceId, `Added device ${nameEn || nameAr} (${sourceMode})`]
  );

  const all = await listUserDevices(userId);
  return all.find((d) => d.id === deviceId);
}

export async function updateDevice(userId, deviceId, body) {
  const existing = await query(
    `SELECT d.id, d.home_id, d.source_mode, d.is_online, d.is_on, d.name_ar, d.name_en, d.room_id, d.state_json
     FROM devices d
     JOIN homes h ON h.id = d.home_id
     WHERE d.id = $1 AND h.user_id = $2`,
    [deviceId, userId]
  );
  if (existing.rows.length === 0) {
    const err = new Error('Device not found');
    err.statusCode = 404;
    throw err;
  }
  const cur = existing.rows[0];
  const nextSource = VALID_SOURCE_MODES.has(body.source_mode)
    ? body.source_mode
    : cur.source_mode;
  const nextOnline =
    nextSource === 'offline'
      ? false
      : body.is_online !== undefined
      ? Boolean(body.is_online)
      : cur.is_online;
  const nextOn =
    body.is_on !== undefined ? Boolean(body.is_on) : cur.is_on;
  const nextNameAr = body.name_ar ? String(body.name_ar).trim() : cur.name_ar;
  const nextNameEn = body.name_en ? String(body.name_en).trim() : cur.name_en;
  const nextRoomId = body.room_id !== undefined ? body.room_id : cur.room_id;
  if (nextRoomId && nextRoomId !== cur.room_id) {
    const roomCheck = await query(
      `SELECT id FROM rooms WHERE id = $1 AND home_id = $2`,
      [nextRoomId, cur.home_id]
    );
    if (roomCheck.rows.length === 0) {
      const err = new Error('Room not found in user home');
      err.statusCode = 404;
      throw err;
    }
  }
  const nextState = body.state_json !== undefined ? body.state_json : cur.state_json;
  const now = new Date().toISOString();

  await query(
    `UPDATE devices
     SET name_ar = $1, name_en = $2, room_id = $3, source_mode = $4,
         is_online = $5, is_on = $6, state_json = $7::jsonb,
         last_seen_at = CASE WHEN $5 THEN $8 ELSE last_seen_at END,
         updated_at = $8
     WHERE id = $9`,
    [
      nextNameAr,
      nextNameEn,
      nextRoomId,
      nextSource,
      nextOnline,
      nextOn,
      JSON.stringify(nextState || {}),
      now,
      deviceId,
    ]
  );

  const all = await listUserDevices(userId);
  return all.find((d) => d.id === deviceId);
}

export async function deleteDevice(userId, deviceId) {
  const res = await query(
    `DELETE FROM devices
     WHERE id = $1 AND home_id IN (SELECT id FROM homes WHERE user_id = $2)
     RETURNING id`,
    [deviceId, userId]
  );
  if (res.rows.length === 0) {
    const err = new Error('Device not found');
    err.statusCode = 404;
    throw err;
  }
  return { deletedId: deviceId };
}

export async function recordDeviceReading(userId, body) {
  const deviceId = String(body.device_id || '').trim();
  const readingType = String(body.reading_type || '').trim();
  const readingValue = Number(body.reading_value);
  const dataSource = body.data_source === 'real' ? 'real' : 'simulated';

  if (!deviceId || !VALID_READING_TYPES.has(readingType)) {
    const err = new Error('Valid device_id and reading_type are required');
    err.statusCode = 400;
    throw err;
  }
  if (Number.isNaN(readingValue)) {
    const err = new Error('reading_value must be a valid number');
    err.statusCode = 400;
    throw err;
  }

  const devRes = await query(
    `SELECT d.id, d.home_id
     FROM devices d
     JOIN homes h ON h.id = d.home_id
     WHERE d.id = $1 AND h.user_id = $2`,
    [deviceId, userId]
  );
  if (devRes.rows.length === 0) {
    const err = new Error('Device not found');
    err.statusCode = 404;
    throw err;
  }
  const homeId = devRes.rows[0].home_id;
  const unitMap = {
    temperature: 'C',
    humidity: '%',
    voltage: 'V',
    current: 'A',
    power: 'W',
    energy: 'kWh',
  };
  const unit = body.unit || unitMap[readingType] || '';
  const now = new Date().toISOString();

  const ins = await query(
    `INSERT INTO device_readings (device_id, reading_type, reading_value, unit, data_source, recorded_at)
     VALUES ($1, $2, $3, $4, $5, $6)
     RETURNING id, device_id, reading_type, reading_value, unit, data_source, recorded_at`,
    [deviceId, readingType, readingValue, unit, dataSource, now]
  );

  await query(
    `UPDATE devices SET last_reading_at = $1, last_seen_at = $1, is_online = TRUE, updated_at = $1 WHERE id = $2`,
    [now, deviceId]
  );

  if (readingType === 'power' || readingType === 'energy') {
    const watts = readingType === 'power' ? Math.max(0, readingValue) : 0;
    const kwh =
      readingType === 'energy'
        ? Math.max(0, readingValue)
        : Number(((watts / 1000) * (5 / 60)).toFixed(4));
    const tariffRes = await query(
      `SELECT rate_per_kwh FROM energy_tariffs WHERE home_id = $1`,
      [homeId]
    );
    const rate = Number(tariffRes.rows[0]?.rate_per_kwh ?? 0.12);
    await query(
      `INSERT INTO energy_consumption (home_id, device_id, watts, kwh, cost, data_source, recorded_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7)`,
      [homeId, deviceId, watts, kwh, kwh * rate, dataSource, now]
    );
  }

  return ins.rows[0];
}

export async function getDeviceReadings(userId, deviceId, limit = 30) {
  const devRes = await query(
    `SELECT d.id FROM devices d JOIN homes h ON h.id = d.home_id WHERE d.id = $1 AND h.user_id = $2`,
    [deviceId, userId]
  );
  if (devRes.rows.length === 0) {
    const err = new Error('Device not found');
    err.statusCode = 404;
    throw err;
  }

  const res = await query(
    `SELECT id, device_id, reading_type, reading_value, unit, data_source, recorded_at
     FROM device_readings
     WHERE device_id = $1
     ORDER BY recorded_at DESC
     LIMIT $2`,
    [deviceId, Math.min(100, Math.max(1, Number(limit) || 30))]
  );
  return res.rows;
}

export async function sendDeviceCommand(userId, deviceId, command, params = {}) {
  const res = await query(
    `SELECT d.id, d.home_id, d.room_id, d.name_ar, d.name_en, d.source_mode,
            d.is_online, d.is_on, d.is_verified, d.hardware_id, d.state_json, dt.code AS type_code
     FROM devices d
     JOIN homes h ON h.id = d.home_id
     JOIN device_types dt ON dt.id = d.device_type_id
     WHERE d.id = $1 AND h.user_id = $2`,
    [deviceId, userId]
  );
  if (res.rows.length === 0) {
    const err = new Error('Device not found');
    err.statusCode = 404;
    throw err;
  }
  const dev = res.rows[0];
  if (dev.source_mode === 'real' && !dev.is_verified) {
    const err = new Error('Real device must be paired and verified before receiving commands');
    err.statusCode = 403;
    throw err;
  }
  if (
    dev.source_mode === 'offline' ||
    (!dev.is_online &&
      !(dev.source_mode === 'simulated' && command === 'simulate_reconnect'))
  ) {
    const err = new Error('Device is currently offline');
    err.statusCode = 409;
    throw err;
  }

  let next;
  try {
    next = applyDeviceCommand(dev, command, params);
  } catch (e) {
    const err = new Error(e.message);
    err.statusCode = 400;
    throw err;
  }

  const now = new Date().toISOString();
  const cmdTopic = mqttService.constructor.topics.command(
    dev.home_id,
    dev.room_id,
    dev.id
  );
  const stateTopic = mqttService.constructor.topics.state(
    dev.home_id,
    dev.room_id,
    dev.id
  );

  // For REAL hardware devices, dispatch the command over MQTT and wait for an
  // authenticated hardware state acknowledgment rather than falsely mutating state.
  if (dev.source_mode === 'real') {
    const pubRes = await mqttService.publish(
      cmdTopic,
      { command, params, ts: now },
      { qos: 1 }
    );
    const deliveryStatus = pubRes.brokerConnected
      ? 'dispatched_awaiting_ack'
      : 'queued_broker_offline';
    const eventDesc = `Dispatched ${command} to real device ${dev.name_en} (${deliveryStatus})`;

    await query(
      `INSERT INTO activity_logs (user_id, home_id, device_id, event_type, source, description)
       VALUES ($1, $2, $3, 'device_command', 'user', $4)`,
      [userId, dev.home_id, deviceId, eventDesc]
    );

    const all = await listUserDevices(userId);
    const currentDevice = all.find((d) => d.id === deviceId);
    const metrics = computeElectricalMetrics(dev, dev.state_json, dev.is_on);
    return {
      device: currentDevice,
      metrics,
      hardwareAcknowledged: false,
      deliveryStatus,
    };
  }

  await query(
    `UPDATE devices
     SET is_on = $1, is_online = $2, state_json = $3::jsonb,
         last_seen_at = CASE WHEN $2 THEN $4 ELSE last_seen_at END,
         updated_at = $4
     WHERE id = $5`,
    [next.isOn, next.isOnline, JSON.stringify(next.state), now, deviceId]
  );

  const metrics = computeElectricalMetrics(dev, next.state, next.isOn);

  // Mirror command to Arduino cloud relay state for hardware sync
  if (command === 'turn_on' || command === 'turn_off') {
    try {
      arduinoCloudService.setDeviceState(dev.id, command === 'turn_on');
    } catch {}
  }

  // Publish command & state to MQTT for simulated devices
  await mqttService.publish(cmdTopic, { command, params, ts: now }, { qos: 1 });
  await mqttService.publish(
    stateTopic,
    {
      deviceId: dev.id,
      source: dev.source_mode.toUpperCase(),
      isOn: next.isOn,
      isOnline: next.isOnline,
      watts: metrics.watts,
      voltage: metrics.voltage,
      current: metrics.current,
      state: next.state,
      ts: now,
    },
    { qos: 1, retain: true }
  );

  const eventDesc =
    dev.type_code === 'door_sensor' && command === 'set_door_state'
      ? `Alert: Door sensor ${dev.name_en} changed to ${next.state.doorState}`
      : `Executed ${command} on ${dev.name_en} (${dev.source_mode})`;

  await query(
    `INSERT INTO activity_logs (user_id, home_id, device_id, event_type, source, description)
     VALUES ($1, $2, $3, $4, 'user', $5)`,
    [
      userId,
      dev.home_id,
      deviceId,
      dev.type_code === 'door_sensor' ? 'security_alert' : 'device_command',
      eventDesc,
    ]
  );

  await query(
    `INSERT INTO simulation_logs (home_id, device_id, level, message)
     VALUES ($1, $2, 'info', $3)`,
    [dev.home_id, deviceId, eventDesc]
  );

  const all = await listUserDevices(userId);
  return {
    device: all.find((d) => d.id === deviceId),
    metrics,
  };
}

export async function changeDeviceSource(userId, deviceId, sourceMode) {
  if (!VALID_SOURCE_MODES.has(sourceMode)) {
    const err = new Error('source_mode must be real, simulated, or offline');
    err.statusCode = 400;
    throw err;
  }
  return updateDevice(userId, deviceId, {
    source_mode: sourceMode,
    is_online: sourceMode !== 'offline',
  });
}
