import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import app from '../src/app.js';
import { initDatabase, query, resetPoolForTests } from '../src/db/database.js';
import { mqttService } from '../src/mqtt/mqttService.js';

let server;
let baseUrl;
let headersA;
let headersB;
let homeAId;
let roomAId;
let roomBId;
let devBId;

test.before(async () => {
  await resetPoolForTests();
  await initDatabase({ forceInMemory: true });
  server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;

  const regA = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'Recovery Owner A',
      email: 'rec_a@nexus.local',
      password: 'Password123!',
    }),
  }).then((r) => r.json());

  const regB = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'Recovery Owner B',
      email: 'rec_b@nexus.local',
      password: 'Password123!',
    }),
  }).then((r) => r.json());

  headersA = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${regA.accessToken}`,
  };
  headersB = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${regB.accessToken}`,
  };

  const roomsA = (
    await fetch(`${baseUrl}/api/devices/rooms`, { headers: headersA }).then((r) => r.json())
  ).rooms;
  roomAId = roomsA[0].id;
  homeAId = roomsA[0].home_id;

  const roomsB = (
    await fetch(`${baseUrl}/api/devices/rooms`, { headers: headersB }).then((r) => r.json())
  ).rooms;
  roomBId = roomsB[0].id;

  const devB = (
    await fetch(`${baseUrl}/api/devices`, {
      method: 'POST',
      headers: headersB,
      body: JSON.stringify({
        name_ar: 'جهاز ب',
        name_en: 'User B Device',
        type_code: 'plug',
        room_id: roomBId,
        source_mode: 'simulated',
        is_online: true,
      }),
    }).then((r) => r.json())
  ).device;
  devBId = devB.id;
});

test.after(async () => {
  await mqttService.disconnect();
  server?.close();
  await resetPoolForTests();
});

test('Recovery: Real device command does NOT falsely flip state before ESP32 hardware ack', async () => {
  const realDev = (
    await fetch(`${baseUrl}/api/devices`, {
      method: 'POST',
      headers: headersA,
      body: JSON.stringify({
        name_ar: 'إنارة حقيقية',
        name_en: 'Real Verified Light',
        type_code: 'light',
        room_id: roomAId,
        source_mode: 'real',
        is_online: false,
      }),
    }).then((r) => r.json())
  ).device;

  // Pair and verify
  const initPair = await fetch(`${baseUrl}/api/hardware/pair/initiate`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({ device_id: realDev.id }),
  }).then((r) => r.json());

  const paired = await fetch(`${baseUrl}/api/hardware/pair/complete`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      pairing_token: initPair.pairingToken,
      hardware_id: 'esp32_ack_test_01',
      device_id: realDev.id,
    }),
  }).then((r) => r.json());
  assert.equal(paired.isVerified, true);

  // Command via API -> must dispatch MQTT without claiming confirmed execution
  const cmdResp = await fetch(`${baseUrl}/api/devices/${realDev.id}/command`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({ command: 'turn_on' }),
  });
  assert.equal(cmdResp.status, 200);
  const cmdBody = await cmdResp.json();
  assert.equal(cmdBody.hardwareAcknowledged, false);
  assert.equal(Boolean(cmdBody.device.is_on), false);

  // Command via AURA -> must report pending_hardware_ack and NOT falsely mutate is_on
  const auraResp = await fetch(`${baseUrl}/api/aura/message`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({ message: 'شغل إنارة حقيقية' }),
  }).then((r) => r.json());
  assert.equal(auraResp.executionStatus, 'pending_hardware_ack');

  const beforeAck = (
    await fetch(`${baseUrl}/api/devices`, { headers: headersA }).then((r) => r.json())
  ).devices.find((d) => d.id === realDev.id);
  assert.equal(Boolean(beforeAck.is_on), false);

  // Once ESP32 sends authenticated state ack, DB reflects confirmed state
  const stateTopic = mqttService.constructor.topics.state(homeAId, roomAId, realDev.id);
  const ack = await mqttService.ingestHardwareMessage(stateTopic, {
    deviceId: realDev.id,
    homeId: homeAId,
    hardwareId: 'esp32_ack_test_01',
    deviceSecret: paired.deviceSecret,
    ts: new Date().toISOString(),
    nonce: 'ack_confirm_001',
    isOn: true,
  });
  assert.equal(ack.accepted, true);

  const afterAck = (
    await fetch(`${baseUrl}/api/devices`, { headers: headersA }).then((r) => r.json())
  ).devices.find((d) => d.id === realDev.id);
  assert.equal(Boolean(afterAck.is_on), true);

  // Stale real device timeout marks device offline
  await query(
    `UPDATE devices SET last_seen_at = $1 WHERE id = $2`,
    [new Date(Date.now() - 180000).toISOString(), realDev.id]
  );
  const markedOffline = await mqttService.markStaleRealDevicesOffline(60000);
  assert.ok(markedOffline.includes(realDev.id));
});

test('Recovery: Offline mode rejects commands, IDOR cross-home refs blocked, invalid inputs rejected', async () => {
  const offlineDev = (
    await fetch(`${baseUrl}/api/devices`, {
      method: 'POST',
      headers: headersA,
      body: JSON.stringify({
        name_ar: 'مقبس مقطوع المصدر',
        name_en: 'Offline Mode Plug',
        type_code: 'plug',
        room_id: roomAId,
        source_mode: 'offline',
      }),
    }).then((r) => r.json())
  ).device;

  const offCmd = await fetch(`${baseUrl}/api/devices/${offlineDev.id}/command`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({ command: 'turn_on' }),
  });
  assert.equal(offCmd.status, 409);

  // Cross-home room_id update must be blocked (404)
  const crossRoomRes = await fetch(`${baseUrl}/api/devices/${offlineDev.id}`, {
    method: 'PUT',
    headers: headersA,
    body: JSON.stringify({ room_id: roomBId }),
  });
  assert.equal(crossRoomRes.status, 404);

  // Cross-home automation target_device_id must be blocked (404)
  const crossAutoRes = await fetch(`${baseUrl}/api/automations`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({
      name_ar: 'قاعدة',
      name_en: 'Cross Rule',
      rule_type: 'scheduled_off',
      target_device_id: devBId,
    }),
  });
  assert.equal(crossAutoRes.status, 404);

  // Non-numeric brightness rejected (400)
  const simLight = (
    await fetch(`${baseUrl}/api/devices`, {
      method: 'POST',
      headers: headersA,
      body: JSON.stringify({
        name_ar: 'ضوء اختبار',
        name_en: 'Validation Light',
        type_code: 'light',
        room_id: roomAId,
        source_mode: 'simulated',
        is_online: true,
      }),
    }).then((r) => r.json())
  ).device;

  const badBright = await fetch(`${baseUrl}/api/devices/${simLight.id}/command`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({ command: 'set_brightness', params: { brightness: 'invalid' } }),
  });
  assert.equal(badBright.status, 400);

  // Invalid settings coordinates rejected (400)
  const badCoords = await fetch(`${baseUrl}/api/settings`, {
    method: 'PUT',
    headers: headersA,
    body: JSON.stringify({ manual_lat: 999, manual_lon: 'abc' }),
  });
  assert.equal(badCoords.status, 400);
});
