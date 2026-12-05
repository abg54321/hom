import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { newDb } from 'pg-mem';
import app from '../src/app.js';
import { initDatabase, resetPoolForTests } from '../src/db/database.js';
import { mqttService } from '../src/mqtt/mqttService.js';
import { createBackup, restoreBackup } from '../src/services/backupService.js';
import { redactSecrets } from '../src/services/loggerService.js';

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

test('Phase 04 Security: Lockout, Refresh Rotation Reuse Detection, SAADI 403 & Log Redaction', async () => {
  // Secret redaction
  const redacted = redactSecrets({
    password: 'secret',
    openrouter_api_key: 'sk-or-v1-abc123456',
  });
  assert.equal(redacted.password, '[REDACTED]');
  assert.equal(redacted.openrouter_api_key, '[REDACTED]');

  // Register normal user & SAADI developer
  const normal = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'User',
      email: 'lockout@nexus.local',
      password: 'password123',
    }),
  }).then((r) => r.json());

  const dev = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'SAADI',
      email: 'saadi.p4@nexus.local',
      password: 'password123',
      developerKey: 'SAADI_DEV_2026',
    }),
  }).then((r) => r.json());

  // Normal user blocked from /api/dev/monitoring -> 403
  const normMon = await fetch(`${baseUrl}/api/dev/monitoring`, {
    headers: { Authorization: `Bearer ${normal.accessToken}` },
  });
  assert.equal(normMon.status, 403);

  // Audit route requires developer role -> 401 unauth, 403 normal, 200 SAADI
  const auditUnauth = await fetch(`${baseUrl}/api/ai/audit`);
  assert.equal(auditUnauth.status, 401);
  const auditNorm = await fetch(`${baseUrl}/api/ai/audit`, {
    headers: { Authorization: `Bearer ${normal.accessToken}` },
  });
  assert.equal(auditNorm.status, 403);

  // Path traversal rejected on /api/dev/backup/restore
  const badRestore = await fetch(`${baseUrl}/api/dev/backup/restore`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${dev.accessToken}`,
    },
    body: JSON.stringify({ fileName: '../../.env' }),
  });
  assert.equal(badRestore.status, 400);

  // SAADI allowed on /api/dev/monitoring -> 200
  const devMon = await fetch(`${baseUrl}/api/dev/monitoring`, {
    headers: { Authorization: `Bearer ${dev.accessToken}` },
  });
  assert.equal(devMon.status, 200);
  const monJson = await devMon.json();
  assert.equal(monJson.developer, 'SAADI');
  assert.ok(monJson.monitoring.memory.rssMb > 0);

  // Refresh token rotation & reuse detection
  const rot1 = await fetch(`${baseUrl}/api/auth/refresh`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ refreshToken: normal.refreshToken }),
  });
  assert.equal(rot1.status, 200);
  const rot1Json = await rot1.json();

  // Reusing old refresh token -> 401 & revokes session
  const reuse = await fetch(`${baseUrl}/api/auth/refresh`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ refreshToken: normal.refreshToken }),
  });
  assert.equal(reuse.status, 401);

  // New token also revoked after reuse detection
  const afterReuse = await fetch(`${baseUrl}/api/auth/refresh`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ refreshToken: rot1Json.refreshToken }),
  });
  assert.equal(afterReuse.status, 401);

  // Account lockout after 5 failed login attempts -> 423
  for (let i = 0; i < 5; i++) {
    const fail = await fetch(`${baseUrl}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'lockout@nexus.local', password: 'wrong' }),
    });
    assert.equal(fail.status, 401);
  }
  const locked = await fetch(`${baseUrl}/api/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: 'lockout@nexus.local', password: 'password123' }),
  });
  assert.equal(locked.status, 423);
});

test('Phase 04 Database Backup & Restore into separate isolated DB instance', async () => {
  const backupDir = path.join(os.tmpdir(), `nexus_backups_${Date.now()}`);
  const bkp = await createBackup({ backupDir });
  assert.ok(bkp.checksum);

  // Create separate isolated PostgreSQL/pg-mem instance & restore into it
  const separateDb = newDb({ autoCreateForeignKeyIndices: true });
  const adapter = separateDb.adapters.createPg();
  const separatePool = new adapter.Pool();

  const schema1 = await fs.readFile(
    path.resolve('src/db/migrations/001_initial_schema.sql'),
    'utf8'
  );
  const schema2 = await fs.readFile(
    path.resolve('src/db/migrations/002_phase02_simulation_mqtt.sql'),
    'utf8'
  );
  await separatePool.query(schema1);
  await separatePool.query(schema2);
  await separatePool.query(
    `INSERT INTO device_types (id, code, name_ar, name_en, category) VALUES
     ('type_light','light','إضاءة ذكية','Lights','lighting'),
     ('type_ac','ac','مكيف هواء','Air Conditioners','climate'),
     ('type_fan','fan','مروحة ذكية','Fans','climate'),
     ('type_plug','plug','مقبس ذكي','Smart Plugs','power'),
     ('type_sensor','sensor','مستشعر','Sensors','sensing'),
     ('type_door_sensor','door_sensor','حساس الباب','Door Sensor','security'),
     ('type_other','other','أجهزة أخرى','Other Devices','other')
     ON CONFLICT (code) DO NOTHING`
  );

  const restoreRes = await restoreBackup(bkp.fullPath, {
    queryFn: (t, p) => separatePool.query(t, p),
  });
  assert.equal(restoreRes.ok, true);
  assert.ok(restoreRes.restoredRows > 0);

  const usersCount = await separatePool.query(`SELECT COUNT(*)::int AS cnt FROM users`);
  assert.ok(usersCount.rows[0].cnt >= 2);
  await separatePool.end();
  await fs.rm(backupDir, { recursive: true, force: true });
});

test('Phase 04 MQTT Duplicate Protection', async () => {
  const r1 = await mqttService.publish(
    'nexus/h1/r1/d1/state',
    { isOn: true },
    { qos: 1, messageId: 'msg_dup_1' }
  );
  assert.equal(r1.duplicateSkipped, undefined);

  const r2 = await mqttService.publish(
    'nexus/h1/r1/d1/state',
    { isOn: true },
    { qos: 1, messageId: 'msg_dup_1' }
  );
  assert.equal(r2.duplicateSkipped, true);
});

test('Phase 04 Load & Stress Test (10 -> 25 -> 50 concurrent requests)', async () => {
  const reg = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'LoadUser',
      email: 'load@nexus.local',
      password: 'password123',
    }),
  }).then((r) => r.json());

  const runBatch = async (concurrency) => {
    const start = Date.now();
    const timings = [];
    let failed = 0;

    await Promise.all(
      Array.from({ length: concurrency }, async (_, idx) => {
        const t0 = Date.now();
        const endpoint =
          idx % 3 === 0
            ? '/api/health'
            : idx % 3 === 1
            ? '/api/dashboard/summary'
            : '/api/aura/message';
        const resp = await fetch(`${baseUrl}${endpoint}`, {
          method: endpoint === '/api/aura/message' ? 'POST' : 'GET',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${reg.accessToken}`,
          },
          body:
            endpoint === '/api/aura/message'
              ? JSON.stringify({ message: 'شنو حالة البيت؟' })
              : undefined,
        });
        timings.push(Date.now() - t0);
        if (resp.status >= 500) failed++;
      })
    );

    timings.sort((a, b) => a - b);
    const totalMs = Date.now() - start;
    const avgMs = Number(
      (timings.reduce((s, v) => s + v, 0) / timings.length).toFixed(1)
    );
    const p95Ms = timings[Math.floor(timings.length * 0.95)] || timings.at(-1);
    return { concurrency, totalMs, avgMs, p95Ms, failed };
  };

  const b10 = await runBatch(10);
  const b25 = await runBatch(25);
  const b50 = await runBatch(50);

  console.log('LOAD_TEST_RESULTS:', JSON.stringify({ b10, b25, b50 }));
  assert.equal(b10.failed, 0);
  assert.equal(b25.failed, 0);
  assert.equal(b50.failed, 0);
});
