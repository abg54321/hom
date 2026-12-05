import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import app from '../src/app.js';
import { initDatabase, resetPoolForTests } from '../src/db/database.js';
import { mqttService } from '../src/mqtt/mqttService.js';
import { simulationEngine } from '../src/simulation/simulationEngine.js';

let server;
let baseUrl;

test.before(async () => {
  await resetPoolForTests();
  await initDatabase({ forceInMemory: true });
  server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

test.after(async () => {
  simulationEngine.stop();
  await mqttService.disconnect();
  server?.close();
  await resetPoolForTests();
});

test('Phase 02: All 6 simulated devices, MQTT Pub/Sub, disconnect/reconnect, energy, automation & AURA', async () => {
  // 1. Register developer SAADI and normal user
  const reg = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'SAADI',
      email: 'saadi.phase2@nexus.local',
      password: 'password123',
      developerKey: 'SAADI_DEV_2026',
    }),
  });
  assert.equal(reg.status, 201);
  const { accessToken, homeId } = await reg.json();

  // Register normal user and verify 403 on SAADI developer endpoints
  const regNormal = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'Normal User',
      email: 'normal.user@nexus.local',
      password: 'password123',
    }),
  });
  assert.equal(regNormal.status, 201);
  const normalData = await regNormal.json();
  const blockedDevRes = await fetch(`${baseUrl}/api/dev/status`, {
    headers: { Authorization: `Bearer ${normalData.accessToken}` },
  });
  assert.equal(blockedDevRes.status, 403);
  const headers = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${accessToken}`,
  };

  // Subscribe locally to MQTT topic pattern
  const receivedTopics = [];
  const unsub = mqttService.subscribeLocal('nexus/+/+/+/state', (topic, payload) => {
    receivedTopics.push({ topic, payload });
  });

  // 2. Create all 6 simulated devices
  const createDev = async (payload) => {
    const r = await fetch(`${baseUrl}/api/devices`, {
      method: 'POST',
      headers,
      body: JSON.stringify(payload),
    });
    assert.equal(r.status, 201);
    return (await r.json()).device;
  };

  const light = await createDev({
    name_ar: 'إنارة غرفة النوم',
    name_en: 'Bedroom Light',
    type_code: 'light',
    source_mode: 'simulated',
    is_online: true,
  });
  const ac = await createDev({
    name_ar: 'مكيف الصالة',
    name_en: 'Living AC',
    type_code: 'ac',
    source_mode: 'simulated',
    is_online: true,
  });
  const fan = await createDev({
    name_ar: 'مروحة السقف',
    name_en: 'Ceiling Fan',
    type_code: 'fan',
    source_mode: 'simulated',
    is_online: true,
  });
  const plug = await createDev({
    name_ar: 'مقبس التلفاز',
    name_en: 'TV Plug',
    type_code: 'plug',
    source_mode: 'simulated',
    is_online: true,
  });
  const tempSensor = await createDev({
    name_ar: 'حساس الحرارة',
    name_en: 'Temp Sensor',
    type_code: 'sensor',
    source_mode: 'simulated',
    is_online: true,
  });
  const doorSensor = await createDev({
    name_ar: 'حساس الباب',
    name_en: 'Door Sensor',
    type_code: 'door_sensor',
    source_mode: 'simulated',
    is_online: true,
  });

  // 3. Test commands on Light, AC, Fan, Plug, Door Sensor
  const cmd = async (id, command, params = {}) => {
    const r = await fetch(`${baseUrl}/api/devices/${id}/command`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ command, params }),
    });
    return { status: r.status, body: await r.json() };
  };

  const lightRes = await cmd(light.id, 'set_brightness', { brightness: 75 });
  assert.equal(lightRes.status, 200);
  assert.equal(lightRes.body.device.state_json.brightness, 75);
  assert.ok(lightRes.body.metrics.watts > 0);

  const acRes = await cmd(ac.id, 'set_temperature', { temperature: 24 });
  assert.equal(acRes.status, 200);
  assert.equal(acRes.body.device.state_json.targetTemp, 24);

  const fanRes = await cmd(fan.id, 'set_fan_speed', { speed: 'high' });
  assert.equal(fanRes.status, 200);
  assert.equal(fanRes.body.metrics.watts, 70);

  const plugRes = await cmd(plug.id, 'turn_on');
  assert.equal(plugRes.status, 200);
  assert.equal(plugRes.body.metrics.voltage, 220);

  const doorRes = await cmd(doorSensor.id, 'set_door_state', { doorState: 'OPEN' });
  assert.equal(doorRes.status, 200);
  assert.equal(doorRes.body.device.state_json.doorState, 'OPEN');

  // Verify MQTT received state publishes
  assert.ok(receivedTopics.length >= 5);
  assert.ok(receivedTopics[0].topic.startsWith(`nexus/${homeId}/`));
  unsub();

  // 4. Test disconnect & reconnect simulation
  const disc = await cmd(fan.id, 'simulate_disconnect');
  assert.equal(disc.status, 200);
  assert.equal(disc.body.device.is_online, false);

  const blockedWhenOffline = await cmd(fan.id, 'turn_on');
  assert.equal(blockedWhenOffline.status, 409);

  const reconn = await cmd(fan.id, 'simulate_reconnect');
  assert.equal(reconn.status, 200);
  assert.equal(reconn.body.device.is_online, true);

  // 5. Run simulation tick -> updates sensor readings & energy
  const tickRes = await fetch(`${baseUrl}/api/dev/simulation/tick`, {
    method: 'POST',
    headers,
  });
  assert.equal(tickRes.status, 200);

  const sensorReadings = await fetch(`${baseUrl}/api/devices/${tempSensor.id}/readings`, {
    headers,
  }).then((r) => r.json());
  assert.ok(sensorReadings.readings.length >= 2);

  // 6. Test backend automation scene execution
  const sceneRes = await fetch(`${baseUrl}/api/automations/scene`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ scene: 'energy_saving' }),
  });
  assert.equal(sceneRes.status, 200);
  const sceneJson = await sceneRes.json();
  assert.ok(sceneJson.executedCount >= 2);

  // 7. Test AURA AI execution policy: allowed on SIMULATED, blocked on REAL
  const auraSim = await fetch(`${baseUrl}/api/ai/execute`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ device_id: light.id, command: 'turn_on' }),
  });
  assert.equal(auraSim.status, 200);

  await fetch(`${baseUrl}/api/devices/${light.id}/source`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ source_mode: 'real' }),
  });
  const auraRealBlocked = await fetch(`${baseUrl}/api/ai/execute`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ device_id: light.id, command: 'turn_off' }),
  });
  assert.equal(auraRealBlocked.status, 403);

  // 8. Test Developer Mode SAADI endpoints (start/stop sim + status)
  const startSim = await fetch(`${baseUrl}/api/dev/simulation/start`, {
    method: 'POST',
    headers,
  }).then((r) => r.json());
  assert.equal(startSim.simulation.isRunning, true);

  const stopSim = await fetch(`${baseUrl}/api/dev/simulation/stop`, {
    method: 'POST',
    headers,
  }).then((r) => r.json());
  assert.equal(stopSim.simulation.isRunning, false);

  const devStatus = await fetch(`${baseUrl}/api/dev/status`, { headers }).then((r) =>
    r.json()
  );
  assert.equal(devStatus.developer, 'SAADI');
  const mqttLogs = await fetch(`${baseUrl}/api/dev/mqtt/messages`, { headers }).then(
    (r) => r.json()
  );
  assert.ok(mqttLogs.messages.length > 0);
});

test('AC temperature lowers room Temp Sensor & energy persists across server restart', async () => {
  const os = await import('node:os');
  const path = await import('node:path');
  const fs = await import('node:fs/promises');
  const snapFile = path.join(os.tmpdir(), `nexus_restart_test_${Date.now()}.json`);

  await resetPoolForTests();
  await initDatabase({ snapshotPath: snapFile });
  const srv1 = http.createServer(app);
  await new Promise((r) => srv1.listen(0, r));
  const url1 = `http://127.0.0.1:${srv1.address().port}`;

  let token;
  let savedDailyKwh = 0;

  try {
    const reg = await fetch(`${url1}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        name: 'SAADI',
        email: 'restart@nexus.local',
        password: 'password123',
        developerKey: 'SAADI_DEV_2026',
      }),
    }).then((r) => r.json());
    token = reg.accessToken;
    const headers = {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    };

    const rooms = (
      await fetch(`${url1}/api/devices/rooms`, { headers }).then((r) => r.json())
    ).rooms;
    const livingRoomId = rooms[0].id;

    const ac = (
      await fetch(`${url1}/api/devices`, {
        method: 'POST',
        headers,
        body: JSON.stringify({
          name_ar: 'مكيف',
          name_en: 'AC',
          type_code: 'ac',
          room_id: livingRoomId,
          source_mode: 'simulated',
          is_online: true,
        }),
      }).then((r) => r.json())
    ).device;

    const sensor = (
      await fetch(`${url1}/api/devices`, {
        method: 'POST',
        headers,
        body: JSON.stringify({
          name_ar: 'حساس الحرارة',
          name_en: 'Temp Sensor',
          type_code: 'sensor',
          room_id: livingRoomId,
          source_mode: 'simulated',
          is_online: true,
          state_json: { temperature: 28.0, humidity: 50 },
        }),
      }).then((r) => r.json())
    ).device;

    // Set AC to 18C and run 3 simulation ticks
    await fetch(`${url1}/api/devices/${ac.id}/command`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ command: 'set_temperature', params: { temperature: 18 } }),
    });
    for (let i = 0; i < 3; i++) {
      await fetch(`${url1}/api/dev/simulation/tick`, { method: 'POST', headers });
    }

    const readings = (
      await fetch(`${url1}/api/devices/${sensor.id}/readings`, { headers }).then((r) =>
        r.json()
      )
    ).readings;
    const latestTemp = readings.find((r) => r.reading_type === 'temperature').reading_value;
    assert.ok(latestTemp < 28.0, `Expected temp < 28.0, got ${latestTemp}`);

    const summaryBefore = await fetch(`${url1}/api/dashboard/summary`, { headers }).then((r) =>
      r.json()
    );
    savedDailyKwh = summaryBefore.energy.dailyKwh;
    assert.ok(savedDailyKwh > 0);
  } finally {
    srv1.close();
    await resetPoolForTests();
  }

  // Simulated server restart with same snapshotPath
  await initDatabase({ snapshotPath: snapFile });
  const srv2 = http.createServer(app);
  await new Promise((r) => srv2.listen(0, r));
  const url2 = `http://127.0.0.1:${srv2.address().port}`;
  try {
    const loginRes = await fetch(`${url2}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'restart@nexus.local', password: 'password123' }),
    }).then((r) => r.json());
    const summaryAfter = await fetch(`${url2}/api/dashboard/summary`, {
      headers: { Authorization: `Bearer ${loginRes.accessToken}` },
    }).then((r) => r.json());
    assert.equal(summaryAfter.energy.dailyKwh, savedDailyKwh);
  } finally {
    srv2.close();
    await resetPoolForTests();
    await fs.unlink(snapFile).catch(() => {});
  }
});
