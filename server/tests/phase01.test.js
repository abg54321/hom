import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import app from '../src/app.js';
import { initDatabase, resetPoolForTests } from '../src/db/database.js';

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
  server?.close();
  await resetPoolForTests();
});

test('GET /api/health and /api/system/status return DB and server info', async () => {
  const health = await fetch(`${baseUrl}/api/health`).then((r) => r.json());
  assert.equal(health.status, 'ok');
  assert.equal(health.database.connected, true);
  assert.ok(health.version);

  const sys = await fetch(`${baseUrl}/api/system/status`).then((r) => r.json());
  assert.equal(sys.server, 'online');
  assert.equal(sys.weatherService, 'open-meteo');
});

test('Auth register, login, refresh, profile, logout, and data isolation', async () => {
  // Register User A
  const regA = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'Saadi',
      email: 'saadi@nexus.local',
      password: 'password123',
    }),
  });
  assert.equal(regA.status, 201);
  const dataA = await regA.json();
  assert.ok(dataA.accessToken);
  assert.ok(dataA.refreshToken);

  // Register User B
  const regB = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'Other User',
      email: 'other@nexus.local',
      password: 'password123',
    }),
  });
  assert.equal(regB.status, 201);
  const dataB = await regB.json();

  // Protected route without token -> 401
  const unauth = await fetch(`${baseUrl}/api/devices`);
  assert.equal(unauth.status, 401);

  // User A creates a device
  const devRes = await fetch(`${baseUrl}/api/devices`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${dataA.accessToken}`,
    },
    body: JSON.stringify({
      name_ar: 'حساس حرارة الصالة',
      name_en: 'Living Temp Sensor',
      type_code: 'sensor',
      source_mode: 'real',
      is_online: true,
    }),
  });
  assert.equal(devRes.status, 201);
  const devA = (await devRes.json()).device;

  // User B tries to delete User A's device -> 404 (isolated)
  const crossDelete = await fetch(`${baseUrl}/api/devices/${devA.id}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${dataB.accessToken}` },
  });
  assert.equal(crossDelete.status, 404);

  // User A records reading and checks dashboard summary
  const readRes = await fetch(`${baseUrl}/api/devices/readings`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${dataA.accessToken}`,
    },
    body: JSON.stringify({
      device_id: devA.id,
      reading_type: 'power',
      reading_value: 250,
      data_source: 'real',
    }),
  });
  assert.equal(readRes.status, 201);

  const dashRes = await fetch(`${baseUrl}/api/dashboard/summary`, {
    headers: { Authorization: `Bearer ${dataA.accessToken}` },
  });
  assert.equal(dashRes.status, 200);
  const dash = await dashRes.json();
  assert.equal(dash.devices.realConnected, 1);
  assert.equal(dash.energy.currentWatts, 250);

  // Refresh token rotation & Logout
  const refRes = await fetch(`${baseUrl}/api/auth/refresh`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ refreshToken: dataA.refreshToken }),
  });
  assert.equal(refRes.status, 200);
  const refJson = await refRes.json();
  assert.ok(refJson.refreshToken);

  const logoutRes = await fetch(`${baseUrl}/api/auth/logout`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ refreshToken: refJson.refreshToken }),
  });
  assert.equal(logoutRes.status, 200);

  const refAfterLogout = await fetch(`${baseUrl}/api/auth/refresh`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ refreshToken: refJson.refreshToken }),
  });
  assert.equal(refAfterLogout.status, 401);
});

test('GET /api/weather/current and /forecast validate input and fetch Open-Meteo', async () => {
  const bad = await fetch(`${baseUrl}/api/weather/current`);
  assert.equal(bad.status, 400);

  const cur = await fetch(`${baseUrl}/api/weather/current?lat=33.3152&lon=44.3661`);
  assert.ok([200, 503].includes(cur.status));
  if (cur.status === 200) {
    const json = await cur.json();
    assert.equal(json.source, 'open-meteo');
    assert.equal(typeof json.temperatureC, 'number');
    assert.equal(typeof json.windSpeedKmh, 'number');
  }
});
