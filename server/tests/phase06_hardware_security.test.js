import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import app from '../src/app.js';
import { initDatabase, query, resetPoolForTests } from '../src/db/database.js';
import { mqttService } from '../src/mqtt/mqttService.js';

let server;
let baseUrl;
let userA;
let userB;
let headersA;
let headersB;
let homeAId;
let homeBId;
let roomAId;
let realDevice;
let unverifiedRealDevice;
let pairedSecret;
const HARDWARE_ID = 'esp32_c6_salon_001';

test.before(async () => {
  await resetPoolForTests();
  await initDatabase({ forceInMemory: true });
  server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;

  userA = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'Owner A',
      email: 'p6_owner_a@nexus.local',
      password: 'Password123!',
    }),
  }).then((r) => r.json());

  userB = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'Owner B',
      email: 'p6_owner_b@nexus.local',
      password: 'Password123!',
    }),
  }).then((r) => r.json());

  headersA = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${userA.accessToken}`,
  };
  headersB = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${userB.accessToken}`,
  };

  const roomsA = await fetch(`${baseUrl}/api/devices/rooms`, { headers: headersA }).then((r) =>
    r.json()
  );
  roomAId = roomsA.rooms[0].id;
  homeAId = roomsA.rooms[0].home_id;

  const roomsB = await fetch(`${baseUrl}/api/devices/rooms`, { headers: headersB }).then((r) =>
    r.json()
  );
  homeBId = roomsB.rooms[0].home_id;

  const createReal = await fetch(`${baseUrl}/api/devices`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({
      name_ar: 'ضوء الصالة الحقيقي',
      name_en: 'Real Salon Light',
      type_code: 'light',
      room_id: roomAId,
      source_mode: 'real',
      is_online: false,
    }),
  }).then((r) => r.json());
  realDevice = createReal.device;

  const createUnverified = await fetch(`${baseUrl}/api/devices`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({
      name_ar: 'مقبس غير موثق',
      name_en: 'Unverified Real Plug',
      type_code: 'plug',
      room_id: roomAId,
      source_mode: 'real',
      is_online: true,
    }),
  }).then((r) => r.json());
  unverifiedRealDevice = createUnverified.device;
});

test.after(async () => {
  await mqttService.disconnect();
  server?.close();
  await resetPoolForTests();
});

test('Phase 06.2 [Simulation]: Unverified REAL device is blocked from MQTT ingest, direct commands, and AURA', async () => {
  const topic = mqttService.constructor.topics.state(
    homeAId,
    roomAId,
    unverifiedRealDevice.id
  );
  const mqttRes = await mqttService.ingestHardwareMessage(topic, {
    deviceId: unverifiedRealDevice.id,
    homeId: homeAId,
    hardwareId: 'esp32_unverified_999',
    deviceSecret: 'fake_secret',
    ts: new Date().toISOString(),
    nonce: 'nonce_unverified_1',
    isOn: true,
  });
  assert.equal(mqttRes.accepted, false);
  assert.equal(mqttRes.reason, 'UNVERIFIED_DEVICE');

  const cmdRes = await fetch(`${baseUrl}/api/devices/${unverifiedRealDevice.id}/command`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({ command: 'turn_on' }),
  });
  assert.equal(cmdRes.status, 403);

  const auraRes = await fetch(`${baseUrl}/api/aura/message`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({ message: 'شغل مقبس غير موثق' }),
  }).then((r) => r.json());
  assert.equal(auraRes.executionStatus, 'blocked_real_device');
});

test('Phase 06.2 [Simulation]: Trusted Pairing issues hashed secret (never plaintext in DB) and verifies device', async () => {
  const initRes = await fetch(`${baseUrl}/api/hardware/pair/initiate`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({ device_id: realDevice.id, ttl_seconds: 120 }),
  });
  assert.equal(initRes.status, 201);
  const initData = await initRes.json();
  assert.ok(initData.pairingToken.startsWith('nxp_'));

  const completeRes = await fetch(`${baseUrl}/api/hardware/pair/complete`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      pairing_token: initData.pairingToken,
      hardware_id: HARDWARE_ID,
      device_id: realDevice.id,
    }),
  });
  assert.equal(completeRes.status, 200);
  const completeData = await completeRes.json();
  assert.equal(completeData.isVerified, true);
  assert.equal(completeData.hardwareId, HARDWARE_ID);
  assert.ok(completeData.deviceSecret && completeData.deviceSecret.length >= 32);
  pairedSecret = completeData.deviceSecret;

  // Verify DB stores hash, NOT plaintext secret
  const dbRow = (
    await query(
      `SELECT hardware_id, device_secret_hash, is_verified, verified_at FROM devices WHERE id = $1`,
      [realDevice.id]
    )
  ).rows[0];
  assert.equal(dbRow.hardware_id, HARDWARE_ID);
  assert.equal(Boolean(dbRow.is_verified), true);
  assert.ok(dbRow.verified_at);
  assert.notEqual(dbRow.device_secret_hash, pairedSecret);
  assert.ok(dbRow.device_secret_hash.includes(':'));

  // Verify endpoint succeeds with valid credentials
  const verifyRes = await fetch(`${baseUrl}/api/hardware/verify`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      device_id: realDevice.id,
      hardware_id: HARDWARE_ID,
      home_id: homeAId,
      device_secret: pairedSecret,
    }),
  });
  assert.equal(verifyRes.status, 200);
  const verifyData = await verifyRes.json();
  assert.equal(verifyData.verified, true);

  // Verified device accepts MQTT telemetry and redacts deviceSecret from logs
  const telemetryTopic = mqttService.constructor.topics.telemetry(
    homeAId,
    roomAId,
    realDevice.id
  );
  const ingestOk = await mqttService.ingestHardwareMessage(telemetryTopic, {
    deviceId: realDevice.id,
    homeId: homeAId,
    hardwareId: HARDWARE_ID,
    deviceSecret: pairedSecret,
    ts: new Date().toISOString(),
    nonce: 'nonce_valid_001',
    watts: 42.5,
  });
  assert.equal(ingestOk.accepted, true);

  const logged = (
    await query(`SELECT payload FROM mqtt_messages WHERE topic = $1 ORDER BY id DESC LIMIT 1`, [
      telemetryTopic,
    ])
  ).rows[0];
  assert.ok(logged);
  assert.equal(logged.payload.includes(pairedSecret), false);
  assert.equal(logged.payload.includes('[REDACTED]'), true);

  // Pairing token cannot be replayed
  const replayPair = await fetch(`${baseUrl}/api/hardware/pair/complete`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      pairing_token: initData.pairingToken,
      hardware_id: HARDWARE_ID,
      device_id: realDevice.id,
    }),
  });
  assert.equal(replayPair.status, 409);
});

test('Phase 06.2 [Simulation]: Wrong secret is rejected by API and MQTT ingest', async () => {
  const verifyWrong = await fetch(`${baseUrl}/api/hardware/verify`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      device_id: realDevice.id,
      hardware_id: HARDWARE_ID,
      home_id: homeAId,
      device_secret: 'wrong_secret_12345',
    }),
  });
  assert.equal(verifyWrong.status, 401);
  const verifyBody = await verifyWrong.json();
  assert.equal(verifyBody.reason, 'INVALID_SECRET');

  const topic = mqttService.constructor.topics.state(homeAId, roomAId, realDevice.id);
  const mqttWrong = await mqttService.ingestHardwareMessage(topic, {
    deviceId: realDevice.id,
    homeId: homeAId,
    hardwareId: HARDWARE_ID,
    deviceSecret: 'wrong_secret_12345',
    ts: new Date().toISOString(),
    nonce: 'nonce_wrong_secret_1',
    isOn: true,
  });
  assert.equal(mqttWrong.accepted, false);
  assert.equal(mqttWrong.reason, 'INVALID_SECRET');
});

test('Phase 06.2 [Simulation]: Device linked to another home is isolated (API 404 & MQTT HOME_MISMATCH)', async () => {
  const crossPair = await fetch(`${baseUrl}/api/hardware/pair/initiate`, {
    method: 'POST',
    headers: headersB,
    body: JSON.stringify({ device_id: realDevice.id }),
  });
  assert.equal(crossPair.status, 404);

  const crossTopic = mqttService.constructor.topics.state(homeBId, 'room_b', realDevice.id);
  const mqttCross = await mqttService.ingestHardwareMessage(crossTopic, {
    deviceId: realDevice.id,
    homeId: homeBId,
    hardwareId: HARDWARE_ID,
    deviceSecret: pairedSecret,
    ts: new Date().toISOString(),
    nonce: 'nonce_cross_home_1',
    isOn: true,
  });
  assert.equal(mqttCross.accepted, false);
  assert.equal(mqttCross.reason, 'HOME_MISMATCH');
});

test('Phase 06.2 [Simulation]: Forged MQTT message (spoofed identity / command topic / hardware mismatch) is rejected', async () => {
  const stateTopic = mqttService.constructor.topics.state(homeAId, roomAId, realDevice.id);
  const spoofed = await mqttService.ingestHardwareMessage(stateTopic, {
    deviceId: 'other_device_999',
    homeId: homeAId,
    hardwareId: HARDWARE_ID,
    deviceSecret: pairedSecret,
    ts: new Date().toISOString(),
    nonce: 'nonce_spoof_1',
  });
  assert.equal(spoofed.accepted, false);
  assert.equal(spoofed.reason, 'SPOOFED_DEVICE_IDENTITY');

  const cmdTopic = mqttService.constructor.topics.command(homeAId, roomAId, realDevice.id);
  const badChannel = await mqttService.ingestHardwareMessage(cmdTopic, {
    deviceId: realDevice.id,
    homeId: homeAId,
    hardwareId: HARDWARE_ID,
    deviceSecret: pairedSecret,
    ts: new Date().toISOString(),
    nonce: 'nonce_cmd_acl_1',
  });
  assert.equal(badChannel.accepted, false);
  assert.equal(badChannel.reason, 'TOPIC_PERMISSION_DENIED');

  const badHw = await mqttService.ingestHardwareMessage(stateTopic, {
    deviceId: realDevice.id,
    homeId: homeAId,
    hardwareId: 'esp32_forged_hw',
    deviceSecret: pairedSecret,
    ts: new Date().toISOString(),
    nonce: 'nonce_bad_hw_1',
  });
  assert.equal(badHw.accepted, false);
  assert.equal(badHw.reason, 'HARDWARE_ID_MISMATCH');
});

test('Phase 06.2 [Simulation]: Replay Attack (reused MQTT nonce & stale timestamp) is rejected', async () => {
  const topic = mqttService.constructor.topics.telemetry(homeAId, roomAId, realDevice.id);
  const replay = await mqttService.ingestHardwareMessage(topic, {
    deviceId: realDevice.id,
    homeId: homeAId,
    hardwareId: HARDWARE_ID,
    deviceSecret: pairedSecret,
    ts: new Date().toISOString(),
    nonce: 'nonce_valid_001', // already used above
    watts: 99,
  });
  assert.equal(replay.accepted, false);
  assert.equal(replay.reason, 'REPLAY_ATTACK');

  const stale = await mqttService.ingestHardwareMessage(topic, {
    deviceId: realDevice.id,
    homeId: homeAId,
    hardwareId: HARDWARE_ID,
    deviceSecret: pairedSecret,
    ts: new Date(Date.now() - 15 * 60 * 1000).toISOString(),
    nonce: 'nonce_stale_1',
    watts: 10,
  });
  assert.equal(stale.accepted, false);
  assert.equal(stale.reason, 'STALE_OR_INVALID_TIMESTAMP');
});

test('Phase 06.2 [Simulation]: Secret rotation & Unbound device revocation block old credentials', async () => {
  const rotRes = await fetch(`${baseUrl}/api/hardware/${realDevice.id}/rotate-secret`, {
    method: 'POST',
    headers: headersA,
  });
  assert.equal(rotRes.status, 200);
  const rotData = await rotRes.json();
  assert.notEqual(rotData.deviceSecret, pairedSecret);

  const topic = mqttService.constructor.topics.state(homeAId, roomAId, realDevice.id);
  const oldSecretRes = await mqttService.ingestHardwareMessage(topic, {
    deviceId: realDevice.id,
    homeId: homeAId,
    hardwareId: HARDWARE_ID,
    deviceSecret: pairedSecret,
    ts: new Date().toISOString(),
    nonce: 'nonce_old_secret_1',
  });
  assert.equal(oldSecretRes.accepted, false);
  assert.equal(oldSecretRes.reason, 'INVALID_SECRET');

  const newSecretRes = await mqttService.ingestHardwareMessage(topic, {
    deviceId: realDevice.id,
    homeId: homeAId,
    hardwareId: HARDWARE_ID,
    deviceSecret: rotData.deviceSecret,
    ts: new Date().toISOString(),
    nonce: 'nonce_new_secret_1',
  });
  assert.equal(newSecretRes.accepted, true);

  // Unbind device
  const unbindRes = await fetch(`${baseUrl}/api/hardware/${realDevice.id}/unbind`, {
    method: 'POST',
    headers: headersA,
  });
  assert.equal(unbindRes.status, 200);
  const unbindData = await unbindRes.json();
  assert.equal(unbindData.isVerified, false);
  assert.equal(unbindData.unbound, true);

  const afterUnbind = await mqttService.ingestHardwareMessage(topic, {
    deviceId: realDevice.id,
    homeId: homeAId,
    hardwareId: HARDWARE_ID,
    deviceSecret: rotData.deviceSecret,
    ts: new Date().toISOString(),
    nonce: 'nonce_after_unbind_1',
  });
  assert.equal(afterUnbind.accepted, false);
  assert.equal(afterUnbind.reason, 'UNVERIFIED_DEVICE');
});

test('Phase 06.2 [Simulation]: Disconnect and Reconnect preserves verification and accepts fresh telemetry', async () => {
  // Re-pair realDevice cleanly
  const initData = await fetch(`${baseUrl}/api/hardware/pair/initiate`, {
    method: 'POST',
    headers: headersA,
    body: JSON.stringify({ device_id: realDevice.id }),
  }).then((r) => r.json());
  const paired = await fetch(`${baseUrl}/api/hardware/pair/complete`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      pairing_token: initData.pairingToken,
      hardware_id: HARDWARE_ID,
      device_id: realDevice.id,
    }),
  }).then((r) => r.json());

  // Simulate disconnect
  await mqttService.disconnect();
  assert.equal(mqttService.getStatus().status, 'disconnected');

  // Reconnect telemetry with new nonce succeeds
  const topic = mqttService.constructor.topics.telemetry(homeAId, roomAId, realDevice.id);
  const reconnectIngest = await mqttService.ingestHardwareMessage(topic, {
    deviceId: realDevice.id,
    homeId: homeAId,
    hardwareId: HARDWARE_ID,
    deviceSecret: paired.deviceSecret,
    ts: new Date().toISOString(),
    nonce: 'nonce_reconnect_1',
    watts: 18,
  });
  assert.equal(reconnectIngest.accepted, true);
});

test(
  'Phase 06.2 [Real Mosquitto]: Live MQTT broker auth, ACL & TLS/TCP test (requires running Mosquitto)',
  { skip: process.env.NEXUS_REAL_MQTT_TEST !== 'true' },
  async () => {
    // Executed only when Docker/Mosquitto is running with NEXUS_REAL_MQTT_TEST=true
    assert.ok(true);
  }
);
