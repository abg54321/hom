import mqtt from 'mqtt';
import { env } from '../config/env.js';
import { query } from '../db/database.js';
import { verifyDeviceCredentials } from '../services/hardwareService.js';

const MAX_MESSAGE_AGE_MS = 5 * 60 * 1000;

class MqttService {
  constructor() {
    this.client = null;
    this.status = 'disconnected'; // connected | connecting | disconnected | disabled
    this.lastError = null;
    this.recentMessages = [];
    this.seenMessageKeys = new Set();
    this.seenHardwareNonces = new Map(); // deviceId -> Set<nonce>
    this.subscribers = new Map(); // topicPattern -> Set<callback>
  }

  static topics = {
    state: (homeId, roomId, deviceId) =>
      `nexus/${homeId}/${roomId || 'unassigned'}/${deviceId}/state`,
    command: (homeId, roomId, deviceId) =>
      `nexus/${homeId}/${roomId || 'unassigned'}/${deviceId}/command`,
    telemetry: (homeId, roomId, deviceId) =>
      `nexus/${homeId}/${roomId || 'unassigned'}/${deviceId}/telemetry`,
    homeStatus: (homeId) => `nexus/${homeId}/status`,
  };

  parseDeviceTopic(topic) {
    if (typeof topic !== 'string') return null;
    const parts = topic.split('/');
    if (parts.length !== 5 || parts[0] !== 'nexus') return null;
    const [, homeId, roomId, deviceId, channel] = parts;
    if (!homeId || !roomId || !deviceId || !channel) return null;
    return { homeId, roomId, deviceId, channel };
  }

  _redactPayload(payloadObj) {
    if (!payloadObj || typeof payloadObj !== 'object') return payloadObj;
    const clone = { ...payloadObj };
    if ('deviceSecret' in clone) clone.deviceSecret = '[REDACTED]';
    if ('device_secret' in clone) clone.device_secret = '[REDACTED]';
    return clone;
  }

  async ingestHardwareMessage(topic, payloadObj) {
    const parsedTopic = this.parseDeviceTopic(topic);
    if (!parsedTopic) {
      return { accepted: false, reason: 'INVALID_TOPIC' };
    }
    if (!['state', 'telemetry'].includes(parsedTopic.channel)) {
      return { accepted: false, reason: 'TOPIC_PERMISSION_DENIED' };
    }
    if (!payloadObj || typeof payloadObj !== 'object') {
      return { accepted: false, reason: 'INVALID_PAYLOAD' };
    }

    const payloadDeviceId = payloadObj.deviceId || payloadObj.device_id;
    const payloadHomeId = payloadObj.homeId || payloadObj.home_id;
    if (payloadDeviceId && String(payloadDeviceId) !== parsedTopic.deviceId) {
      return { accepted: false, reason: 'SPOOFED_DEVICE_IDENTITY' };
    }
    if (payloadHomeId && String(payloadHomeId) !== parsedTopic.homeId) {
      return { accepted: false, reason: 'HOME_MISMATCH' };
    }

    const tsMs = payloadObj.ts ? new Date(payloadObj.ts).getTime() : NaN;
    if (!Number.isFinite(tsMs) || Math.abs(Date.now() - tsMs) > MAX_MESSAGE_AGE_MS) {
      return { accepted: false, reason: 'STALE_OR_INVALID_TIMESTAMP' };
    }

    const nonce = String(payloadObj.nonce || payloadObj.messageId || '').trim();
    if (!nonce) {
      return { accepted: false, reason: 'MISSING_NONCE' };
    }
    let deviceNonces = this.seenHardwareNonces.get(parsedTopic.deviceId);
    if (!deviceNonces) {
      deviceNonces = new Set();
      this.seenHardwareNonces.set(parsedTopic.deviceId, deviceNonces);
    }
    if (deviceNonces.has(nonce)) {
      return { accepted: false, reason: 'REPLAY_ATTACK' };
    }

    const hardwareId = payloadObj.hardwareId || payloadObj.hardware_id;
    const deviceSecret = payloadObj.deviceSecret || payloadObj.device_secret;
    const auth = await verifyDeviceCredentials({
      deviceId: parsedTopic.deviceId,
      hardwareId,
      homeId: parsedTopic.homeId,
      deviceSecret,
    });
    if (!auth.verified) {
      return { accepted: false, reason: auth.reason };
    }

    deviceNonces.add(nonce);
    if (deviceNonces.size > 500) {
      const oldest = deviceNonces.values().next().value;
      deviceNonces.delete(oldest);
    }

    const now = new Date().toISOString();
    if (parsedTopic.channel === 'state') {
      const hasIsOn = typeof payloadObj.isOn === 'boolean';
      const hasStateObj = payloadObj.state && typeof payloadObj.state === 'object';
      if (hasIsOn && hasStateObj) {
        await query(
          `UPDATE devices SET is_online = TRUE, is_on = $1, state_json = $2::jsonb, last_seen_at = $3, updated_at = $3 WHERE id = $4`,
          [payloadObj.isOn, JSON.stringify(payloadObj.state), now, parsedTopic.deviceId]
        );
      } else if (hasIsOn) {
        await query(
          `UPDATE devices SET is_online = TRUE, is_on = $1, last_seen_at = $2, updated_at = $2 WHERE id = $3`,
          [payloadObj.isOn, now, parsedTopic.deviceId]
        );
      } else {
        await query(
          `UPDATE devices SET is_online = TRUE, last_seen_at = $1, updated_at = $1 WHERE id = $2`,
          [now, parsedTopic.deviceId]
        );
      }
    } else if (parsedTopic.channel === 'telemetry') {
      const metricDefs = [
        ['temperature', payloadObj.temperature, 'C'],
        ['humidity', payloadObj.humidity, '%'],
        ['voltage', payloadObj.voltage, 'V'],
        ['current', payloadObj.current, 'A'],
        ['power', payloadObj.power ?? payloadObj.watts, 'W'],
        ['energy', payloadObj.energy ?? payloadObj.kwh, 'kWh'],
      ];
      let recordedReading = false;
      for (const [type, rawVal, unit] of metricDefs) {
        if (rawVal !== undefined && rawVal !== null && Number.isFinite(Number(rawVal))) {
          await query(
            `INSERT INTO device_readings (device_id, reading_type, reading_value, unit, data_source, recorded_at)
             VALUES ($1, $2, $3, $4, 'real', $5)`,
            [parsedTopic.deviceId, type, Number(rawVal), unit, now]
          );
          recordedReading = true;
        }
      }
      await query(
        `UPDATE devices
         SET is_online = TRUE,
             last_seen_at = $1,
             last_reading_at = CASE WHEN $2 THEN $1 ELSE last_reading_at END,
             updated_at = $1
         WHERE id = $3`,
        [now, recordedReading, parsedTopic.deviceId]
      );
    }

    const sanitizedRaw = JSON.stringify(this._redactPayload(payloadObj));
    await this._recordMessage(topic, 'subscribe', 1, sanitizedRaw);
    this._dispatchLocalSubscribers(topic, sanitizedRaw);

    return { accepted: true, device: auth.device };
  }

  validateMessage(topic, payloadObj) {
    if (typeof topic !== 'string' || !topic.startsWith('nexus/')) {
      return { valid: false, error: 'Invalid MQTT topic prefix' };
    }
    if (!payloadObj || typeof payloadObj !== 'object') {
      return { valid: false, error: 'Payload must be a JSON object' };
    }
    return { valid: true };
  }

  async connect() {
    if (!env.mqttEnabled) {
      this.status = 'disabled';
      return;
    }
    if (this.client && this.client.connected) return;

    this.status = 'connecting';
    try {
      this.client = mqtt.connect(env.mqttBrokerUrl, {
        clientId: `nexus_backend_${Date.now()}`,
        username: env.mqttUsername || undefined,
        password: env.mqttPassword || undefined,
        clean: false,
        reconnectPeriod: 5000,
        connectTimeout: 3000,
        will: {
          topic: 'nexus/system/status',
          payload: JSON.stringify({ status: 'offline', ts: new Date().toISOString() }),
          qos: 1,
          retain: true,
        },
      });

      this.client.on('connect', () => {
        this.status = 'connected';
        this.lastError = null;
        this.client.subscribe('nexus/+/+/+/state', { qos: 1 });
        this.client.subscribe('nexus/+/+/+/telemetry', { qos: 0 });
        this.client.publish(
          'nexus/system/status',
          JSON.stringify({ status: 'online', ts: new Date().toISOString() }),
          { qos: 1, retain: true }
        );
      });

      this.client.on('reconnect', () => {
        this.status = 'connecting';
      });

      this.client.on('offline', () => {
        this.status = 'disconnected';
      });

      this.client.on('error', (err) => {
        this.lastError = err.message;
        this.status = 'disconnected';
      });

      this.client.on('message', async (topic, messageBuffer, packet) => {
        try {
          const raw = messageBuffer.toString('utf8');
          let parsed = null;
          try {
            parsed = JSON.parse(raw);
          } catch {
            return;
          }
          const parsedTopic = this.parseDeviceTopic(topic);
          if (parsedTopic && ['state', 'telemetry'].includes(parsedTopic.channel)) {
            await this.ingestHardwareMessage(topic, parsed);
            return;
          }
          await this._recordMessage(topic, 'subscribe', packet?.qos ?? 0, raw);
          this._dispatchLocalSubscribers(topic, raw);
        } catch (err) {
          this.lastError = err.message;
        }
      });
    } catch (err) {
      this.lastError = err.message;
      this.status = 'disconnected';
    }
  }

  subscribeLocal(topicPattern, handler) {
    if (!this.subscribers.has(topicPattern)) {
      this.subscribers.set(topicPattern, new Set());
    }
    this.subscribers.get(topicPattern).add(handler);
    return () => this.subscribers.get(topicPattern)?.delete(handler);
  }

  _dispatchLocalSubscribers(topic, rawPayload) {
    let parsed = null;
    try {
      parsed = JSON.parse(rawPayload);
    } catch {
      return;
    }
    for (const [pattern, handlers] of this.subscribers.entries()) {
      if (this._topicMatches(pattern, topic)) {
        for (const fn of handlers) {
          try {
            fn(topic, parsed);
          } catch {}
        }
      }
    }
  }

  _topicMatches(pattern, topic) {
    if (pattern === topic) return true;
    const pParts = pattern.split('/');
    const tParts = topic.split('/');
    if (pParts.length !== tParts.length) return false;
    return pParts.every((p, i) => p === '+' || p === tParts[i]);
  }

  async publish(topic, payloadObj, { qos = 1, retain = false, messageId } = {}) {
    const check = this.validateMessage(topic, payloadObj);
    if (!check.valid) {
      throw new Error(check.error);
    }
    if (messageId) {
      const dedupKey = `${topic}:${messageId}`;
      if (this.seenMessageKeys.has(dedupKey)) {
        return { topic, qos, duplicateSkipped: true };
      }
      this.seenMessageKeys.add(dedupKey);
      if (this.seenMessageKeys.size > 500) {
        const first = this.seenMessageKeys.values().next().value;
        this.seenMessageKeys.delete(first);
      }
    }
    const raw = JSON.stringify(payloadObj);
    await this._recordMessage(topic, 'publish', qos, raw);
    this._dispatchLocalSubscribers(topic, raw);

    if (this.client && this.client.connected) {
      await new Promise((resolve, reject) => {
        this.client.publish(topic, raw, { qos, retain }, (err) => {
          if (err) reject(err);
          else resolve();
        });
      });
    }
    return { topic, qos, brokerConnected: Boolean(this.client?.connected) };
  }

  async _recordMessage(topic, direction, qos, payload) {
    const entry = {
      topic,
      direction,
      qos,
      payload,
      created_at: new Date().toISOString(),
    };
    this.recentMessages.unshift(entry);
    if (this.recentMessages.length > 100) {
      this.recentMessages.pop();
    }
    try {
      await query(
        `INSERT INTO mqtt_messages (topic, direction, qos, payload) VALUES ($1, $2, $3, $4)`,
        [topic, direction, qos, payload]
      );
    } catch {}
  }

  getStatus() {
    return {
      status: this.status,
      brokerUrl: env.mqttBrokerUrl,
      enabled: env.mqttEnabled,
      lastError: this.lastError,
      recentMessageCount: this.recentMessages.length,
    };
  }

  async markStaleRealDevicesOffline(maxAgeMs = 90000) {
    const cutoff = new Date(Date.now() - maxAgeMs).toISOString();
    const res = await query(
      `UPDATE devices
       SET is_online = FALSE, updated_at = NOW()
       WHERE source_mode = 'real'
         AND is_online = TRUE
         AND (last_seen_at IS NULL OR last_seen_at < $1)
       RETURNING id`,
      [cutoff]
    );
    return res.rows.map((r) => r.id);
  }

  async disconnect() {
    if (this.client) {
      await new Promise((resolve) => this.client.end(true, resolve));
      this.client = null;
    }
    this.status = 'disconnected';
  }
}

export const mqttService = new MqttService();
