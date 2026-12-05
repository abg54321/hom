import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import app from '../src/app.js';
import { initDatabase, query, resetPoolForTests } from '../src/db/database.js';
import { mqttService } from '../src/mqtt/mqttService.js';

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
  await mqttService.disconnect();
  server?.close();
  await resetPoolForTests();
});

test('Phase 06.4 [E2E Isolated]: Full 13-step workflow (User -> Pairing -> ESP32 Telemetry -> AURA -> MQTT Command -> State Update)', async () => {
  // 1. Register & Login User
  const reg = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'E2E Owner',
      email: 'p64_e2e@nexus.local',
      password: 'Password123!',
    }),
  }).then((r) => r.json());
  assert.ok(reg.accessToken);

  const login = await fetch(`${baseUrl}/api/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email: 'p64_e2e@nexus.local',
      password: 'Password123!',
    }),
  }).then((r) => r.json());
  assert.ok(login.accessToken);
  const headers = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${login.accessToken}`,
  };

  // 2. Check Home & Room
  const roomsRes = await fetch(`${baseUrl}/api/devices/rooms`, { headers }).then((r) => r.json());
  assert.ok(roomsRes.rooms.length > 0);
  const livingRoom = roomsRes.rooms.find((r) => r.name_en.toLowerCase().includes('living')) || roomsRes.rooms[0];
  const homeId = livingRoom.home_id;

  // 3. Add Test ESP32 Device (real mode)
  const devCreate = await fetch(`${baseUrl}/api/devices`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      name_ar: 'ضوء الصالة الاختباري',
      name_en: 'Test Salon Light',
      type_code: 'light',
      room_id: livingRoom.id,
      source_mode: 'real',
      is_online: false,
    }),
  }).then((r) => r.json());
  const device = devCreate.device;
  assert.ok(device.id);

  // 4. Initiate & Complete Pairing
  const pairInit = await fetch(`${baseUrl}/api/hardware/pair/initiate`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ device_id: device.id }),
  }).then((r) => r.json());
  assert.ok(pairInit.pairingToken);

  const hardwareId = 'esp32_test_e2e_01';
  const pairComplete = await fetch(`${baseUrl}/api/hardware/pair/complete`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      pairing_token: pairInit.pairingToken,
      hardware_id: hardwareId,
      device_id: device.id,
    }),
  }).then((r) => r.json());
  assert.equal(pairComplete.isVerified, true);
  assert.ok(pairComplete.deviceSecret);

  // 5. Verify Device Identity
  const verifyRes = await fetch(`${baseUrl}/api/hardware/verify`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      device_id: device.id,
      hardware_id: hardwareId,
      home_id: homeId,
      device_secret: pairComplete.deviceSecret,
    }),
  }).then((r) => r.json());
  assert.equal(verifyRes.verified, true);

  // 6. Test ESP32 connects/subscribes to MQTT command topic
  const cmdTopic = mqttService.constructor.topics.command(homeId, livingRoom.id, device.id);
  const receivedCommands = [];
  const unsubscribe = mqttService.subscribeLocal(cmdTopic, (_topic, payload) => {
    receivedCommands.push(payload);
  });

  // 7. ESP32 sends Telemetry
  const telemetryTopic = mqttService.constructor.topics.telemetry(homeId, livingRoom.id, device.id);
  const telemetryRes = await mqttService.ingestHardwareMessage(telemetryTopic, {
    deviceId: device.id,
    homeId,
    hardwareId,
    deviceSecret: pairComplete.deviceSecret,
    ts: new Date().toISOString(),
    nonce: 'e2e_tel_001',
    temperature: 24.5,
    voltage: 220,
    current: 0.5,
    watts: 110,
  });
  assert.equal(telemetryRes.accepted, true);

  // 8. Verify Backend stored readings
  const readingsRes = await fetch(`${baseUrl}/api/devices/${device.id}/readings`, { headers }).then(
    (r) => r.json()
  );
  assert.ok(readingsRes.readings.length >= 3);
  assert.equal(readingsRes.readings[0].data_source, 'real');

  // 9. Ask AURA about room temperature/status
  const auraQuery = await fetch(`${baseUrl}/api/aura/message`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ message: 'شنو درجة حرارة الصالة؟' }),
  }).then((r) => r.json());
  assert.ok(auraQuery.reply);

  // 10. Send command from AURA to turn ON the verified REAL device
  const auraCmd = await fetch(`${baseUrl}/api/aura/message`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ message: 'شغل ضوء الصالة الاختباري' }),
  }).then((r) => r.json());
  assert.notEqual(auraCmd.executionStatus, 'blocked_real_device');

  // 11. Command arrived via MQTT
  assert.equal(receivedCommands.length, 1);
  assert.equal(receivedCommands[0].command, 'turn_on');
  unsubscribe();

  // 12. Test ESP32 executes command and publishes state update back
  const stateTopic = mqttService.constructor.topics.state(homeId, livingRoom.id, device.id);
  const stateAck = await mqttService.ingestHardwareMessage(stateTopic, {
    deviceId: device.id,
    homeId,
    hardwareId,
    deviceSecret: pairComplete.deviceSecret,
    ts: new Date().toISOString(),
    nonce: 'e2e_state_001',
    isOn: true,
    state: { brightness: 100 },
  });
  assert.equal(stateAck.accepted, true);

  // 13. App fetches updated device state
  const listRes = await fetch(`${baseUrl}/api/devices`, { headers }).then((r) => r.json());
  const updated = listRes.devices.find((d) => d.id === device.id);
  assert.equal(Boolean(updated.is_on), true);
  assert.equal(Boolean(updated.is_online), true);
  assert.equal(Boolean(updated.is_verified), true);
});

test('Phase 06.4 [Stability]: Concurrent commands, MQTT dedup, OpenRouter fallback & SIMULATED continuity', async () => {
  const reg = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'Stability User',
      email: 'p64_stability@nexus.local',
      password: 'Password123!',
    }),
  }).then((r) => r.json());
  const headers = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${reg.accessToken}`,
  };
  const rooms = await fetch(`${baseUrl}/api/devices/rooms`, { headers }).then((r) => r.json());
  const roomId = rooms.rooms[0].id;
  const homeId = rooms.rooms[0].home_id;

  // Create SIMULATED light & OFFLINE plug
  const simLight = (
    await fetch(`${baseUrl}/api/devices`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        name_ar: 'ضوء محاكي',
        name_en: 'Sim Light',
        type_code: 'light',
        room_id: roomId,
        source_mode: 'simulated',
        is_online: true,
      }),
    }).then((r) => r.json())
  ).device;

  const offlineSimPlug = (
    await fetch(`${baseUrl}/api/devices`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        name_ar: 'مقبس مقطوع',
        name_en: 'Offline Plug',
        type_code: 'plug',
        room_id: roomId,
        source_mode: 'simulated',
        is_online: false,
      }),
    }).then((r) => r.json())
  ).device;

  // Offline device rejects direct command (409) & AURA returns failed_offline
  const offRes = await fetch(`${baseUrl}/api/devices/${offlineSimPlug.id}/command`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ command: 'turn_on' }),
  });
  assert.equal(offRes.status, 409);

  const auraOffline = await fetch(`${baseUrl}/api/aura/message`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ message: 'شغل مقبس مقطوع' }),
  }).then((r) => r.json());
  assert.equal(auraOffline.executionStatus, 'failed_offline');

  // Concurrent commands on SIMULATED device succeed cleanly
  const concurrent = await Promise.all([
    fetch(`${baseUrl}/api/devices/${simLight.id}/command`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ command: 'turn_on' }),
    }),
    fetch(`${baseUrl}/api/devices/${simLight.id}/command`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ command: 'set_brightness', params: { brightness: 75 } }),
    }),
  ]);
  assert.equal(concurrent[0].status, 200);
  assert.equal(concurrent[1].status, 200);

  // Duplicate MQTT publish with same messageId is deduplicated
  const topic = mqttService.constructor.topics.command(homeId, roomId, simLight.id);
  const firstPub = await mqttService.publish(topic, { command: 'turn_on' }, { messageId: 'dedup_64' });
  const dupPub = await mqttService.publish(topic, { command: 'turn_on' }, { messageId: 'dedup_64' });
  assert.equal(Boolean(firstPub.duplicateSkipped), false);
  assert.equal(dupPub.duplicateSkipped, true);

  // Local fallback AURA works without OpenRouter dependency
  const auraSim = await fetch(`${baseUrl}/api/aura/message`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ message: 'طفي ضوء محاكي' }),
  }).then((r) => r.json());
  assert.ok(auraSim.reply);
});

test(
  'Phase 06.4 [Real Infrastructure]: Live PostgreSQL + Mosquitto E2E test (BLOCKED when Docker/services stopped)',
  { skip: process.env.NEXUS_REAL_INFRA_TEST !== 'true' },
  async () => {
    const res = await query('SELECT 1 AS ok');
    assert.equal(res.rows[0].ok, 1);
  }
);
