import crypto from 'node:crypto';
import { query } from '../db/database.js';
import { sendDeviceCommand } from './deviceService.js';

export async function listAutomations(userId) {
  const res = await query(
    `SELECT ar.*
     FROM automation_rules ar
     JOIN homes h ON h.id = ar.home_id
     WHERE h.user_id = $1
     ORDER BY ar.created_at DESC`,
    [userId]
  );
  return res.rows;
}

export async function createAutomation(userId, body) {
  const homeRes = await query(
    `SELECT id FROM homes WHERE user_id = $1 ORDER BY created_at ASC LIMIT 1`,
    [userId]
  );
  if (homeRes.rows.length === 0) {
    const err = new Error('Home not found');
    err.statusCode = 404;
    throw err;
  }
  const homeId = homeRes.rows[0].id;
  const ruleType = body.rule_type;
  if (
    ![
      'scheduled_on',
      'scheduled_off',
      'scene_sleep',
      'scene_away',
      'energy_saving',
    ].includes(ruleType)
  ) {
    const err = new Error('Invalid rule_type');
    err.statusCode = 400;
    throw err;
  }

  if (body.target_device_id) {
    const devCheck = await query(
      `SELECT id FROM devices WHERE id = $1 AND home_id = $2`,
      [body.target_device_id, homeId]
    );
    if (devCheck.rows.length === 0) {
      const err = new Error('Target device not found in user home');
      err.statusCode = 404;
      throw err;
    }
  }

  const id = `ar_${crypto.randomUUID()}`;
  const nameAr = String(body.name_ar || 'قاعدة أتمتة').trim();
  const nameEn = String(body.name_en || 'Automation Rule').trim();

  await query(
    `INSERT INTO automation_rules (id, home_id, name_ar, name_en, rule_type, trigger_hour, trigger_minute, target_device_id)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
    [
      id,
      homeId,
      nameAr,
      nameEn,
      ruleType,
      body.trigger_hour ?? null,
      body.trigger_minute ?? null,
      body.target_device_id || null,
    ]
  );

  const list = await listAutomations(userId);
  return list.find((r) => r.id === id);
}

export async function executeBackendScene(userId, sceneName) {
  const devRes = await query(
    `SELECT d.id, d.source_mode, dt.code AS type_code
     FROM devices d
     JOIN homes h ON h.id = d.home_id
     JOIN device_types dt ON dt.id = d.device_type_id
     WHERE h.user_id = $1 AND d.source_mode = 'simulated' AND d.is_online = TRUE`,
    [userId]
  );
  const devices = devRes.rows;
  const executed = [];

  for (const dev of devices) {
    if (sceneName === 'sleep') {
      if (dev.type_code === 'light' || dev.type_code === 'plug') {
        await sendDeviceCommand(userId, dev.id, 'turn_off');
        executed.push({ deviceId: dev.id, command: 'turn_off' });
      } else if (dev.type_code === 'ac') {
        await sendDeviceCommand(userId, dev.id, 'set_temperature', { temperature: 22 });
        executed.push({ deviceId: dev.id, command: 'set_temperature' });
      }
    } else if (sceneName === 'away') {
      if (dev.type_code !== 'sensor' && dev.type_code !== 'door_sensor') {
        await sendDeviceCommand(userId, dev.id, 'turn_off');
        executed.push({ deviceId: dev.id, command: 'turn_off' });
      }
    } else if (sceneName === 'energy_saving') {
      if (dev.type_code === 'light') {
        await sendDeviceCommand(userId, dev.id, 'set_brightness', { brightness: 40 });
        executed.push({ deviceId: dev.id, command: 'set_brightness' });
      } else if (dev.type_code === 'ac') {
        await sendDeviceCommand(userId, dev.id, 'set_mode', { mode: 'auto' });
        executed.push({ deviceId: dev.id, command: 'set_mode' });
      }
    }
  }

  return { scene: sceneName, executedCount: executed.length, executed };
}
