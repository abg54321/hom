import { query } from '../db/database.js';
import { mqttService } from '../mqtt/mqttService.js';
import { computeElectricalMetrics } from './deviceSimulator.js';

class BackendSimulationEngine {
  constructor() {
    this.timer = null;
    this.isRunning = false;
    this.tickCount = 0;
    this.isTicking = false;
  }

  start(intervalMs = 5000) {
    if (this.isRunning) return;
    this.isRunning = true;
    this.timer = setInterval(() => {
      this.tick().catch((err) => console.error('[SimEngine] tick error:', err.message));
    }, intervalMs);
    this._log(null, null, 'info', 'Simulation engine started');
  }

  stop() {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
    this.isRunning = false;
    this._log(null, null, 'info', 'Simulation engine stopped');
  }

  getStatus() {
    return {
      isRunning: this.isRunning,
      tickCount: this.tickCount,
    };
  }

  async tick() {
    if (this.isTicking) return { skipped: true };
    this.isTicking = true;
    this.tickCount++;
    const now = new Date().toISOString();

    try {
      const devRes = await query(
        `SELECT d.id, d.home_id, d.room_id, d.name_en, d.source_mode, d.is_online, d.is_on, d.state_json,
                dt.code AS type_code
         FROM devices d
         JOIN device_types dt ON dt.id = d.device_type_id
         WHERE d.source_mode = 'simulated'`
      );

      const devices = devRes.rows;
      let updatedCount = 0;

      for (const dev of devices) {
        if (!dev.is_online) continue;

        const state = { ...(dev.state_json || {}) };
        if (dev.type_code === 'sensor') {
          // Smooth realistic temperature & humidity influenced by AC in the same room
          const acInRoom = devices.find(
            (other) =>
              other.room_id === dev.room_id &&
              other.type_code === 'ac' &&
              other.is_on &&
              other.is_online
          );
          const curTemp = Number(state.temperature ?? 24.5);
          const curHum = Number(state.humidity ?? 45);
          let nextTemp = curTemp;
          let nextHum = curHum;

          if (acInRoom) {
            const target = Number(acInRoom.state_json?.targetTemp ?? 23);
            nextTemp = curTemp + Math.max(-0.4, Math.min(0.4, target - curTemp));
            nextHum = Math.max(35, curHum - 0.3);
          } else {
            nextTemp = curTemp + (26.5 - curTemp) * 0.05;
            nextHum = Math.min(60, curHum + 0.1);
          }
          state.temperature = Number(nextTemp.toFixed(1));
          state.humidity = Number(nextHum.toFixed(0));

          await query(
            `UPDATE devices SET state_json = $1::jsonb, last_reading_at = $2, updated_at = $2 WHERE id = $3`,
            [JSON.stringify(state), now, dev.id]
          );

          await query(
            `INSERT INTO device_readings (device_id, reading_type, reading_value, unit, data_source, recorded_at)
             VALUES ($1, 'temperature', $2, 'C', 'simulated', $3),
                    ($1, 'humidity', $4, '%', 'simulated', $3)`,
            [dev.id, state.temperature, now, state.humidity]
          );
        }

        const { watts, voltage, current } = computeElectricalMetrics(dev, state);
        if (dev.is_on && watts > 0) {
          const kwh = Number(((watts / 1000) * (5 / 3600)).toFixed(5));
          const tariffRes = await query(
            `SELECT rate_per_kwh FROM energy_tariffs WHERE home_id = $1`,
            [dev.home_id]
          );
          const rate = Number(tariffRes.rows[0]?.rate_per_kwh ?? 0.12);

          await query(
            `INSERT INTO device_readings (device_id, reading_type, reading_value, unit, data_source, recorded_at)
             VALUES ($1, 'power', $2, 'W', 'simulated', $3),
                    ($1, 'voltage', $4, 'V', 'simulated', $3),
                    ($1, 'current', $5, 'A', 'simulated', $3)`,
            [dev.id, watts, now, voltage, current]
          );

          await query(
            `INSERT INTO energy_consumption (home_id, device_id, watts, kwh, cost, data_source, recorded_at)
             VALUES ($1, $2, $3, $4, $5, 'simulated', $6)`,
            [dev.home_id, dev.id, watts, kwh, kwh * rate, now]
          );
        }

        // Publish telemetry to MQTT (non-blocking if broker is offline)
        const topic = mqttService.constructor.topics.telemetry(
          dev.home_id,
          dev.room_id,
          dev.id
        );
        await mqttService.publish(
          topic,
          {
            deviceId: dev.id,
            source: 'SIMULATED',
            isOn: dev.is_on,
            watts,
            voltage,
            current,
            state,
            ts: now,
          },
          { qos: 0 }
        );
        updatedCount++;
      }

      return { tickCount: this.tickCount, updatedDevices: updatedCount };
    } finally {
      this.isTicking = false;
    }
  }

  async _log(homeId, deviceId, level, message) {
    try {
      await query(
        `INSERT INTO simulation_logs (home_id, device_id, level, message) VALUES ($1, $2, $3, $4)`,
        [homeId, deviceId, level, message]
      );
    } catch {}
  }
}

export const simulationEngine = new BackendSimulationEngine();
