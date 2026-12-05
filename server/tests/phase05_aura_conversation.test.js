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

test('Phase 05: Real-World Iraqi Conversation, Context Pronouns, Ambiguity, Security & Stability', async () => {
  const regA = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'User A',
      email: 'p5_a@nexus.local',
      password: 'password123',
    }),
  }).then((r) => r.json());

  const regB = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'User B',
      email: 'p5_b@nexus.local',
      password: 'password123',
    }),
  }).then((r) => r.json());

  const hA = { 'Content-Type': 'application/json', Authorization: `Bearer ${regA.accessToken}` };
  const hB = { 'Content-Type': 'application/json', Authorization: `Bearer ${regB.accessToken}` };

  const roomsA = (await fetch(`${baseUrl}/api/devices/rooms`, { headers: hA }).then((r) => r.json())).rooms;
  const living = roomsA.find((r) => r.icon_key === 'living');
  const bedroom = roomsA.find((r) => r.icon_key === 'bedroom');
  const kitchen = roomsA.find((r) => r.icon_key === 'kitchen');

  const createDev = async (headers, body) =>
    (
      await fetch(`${baseUrl}/api/devices`, {
        method: 'POST',
        headers,
        body: JSON.stringify(body),
      }).then((r) => r.json())
    ).device;

  const bedLight = await createDev(hA, {
    name_ar: 'ضوء غرفة النوم',
    name_en: 'Bedroom Light',
    type_code: 'light',
    room_id: bedroom.id,
    source_mode: 'simulated',
    is_online: true,
  });
  const kitchenLight = await createDev(hA, {
    name_ar: 'ضوء المطبخ',
    name_en: 'Kitchen Light',
    type_code: 'light',
    room_id: kitchen.id,
    source_mode: 'simulated',
    is_online: true,
  });
  const livingAc = await createDev(hA, {
    name_ar: 'مكيف الصالة',
    name_en: 'Living AC',
    type_code: 'ac',
    room_id: living.id,
    source_mode: 'simulated',
    is_online: true,
    is_on: true,
  });
  await createDev(hA, {
    name_ar: 'حساس حرارة الصالة',
    name_en: 'Living Temp Sensor',
    type_code: 'sensor',
    room_id: living.id,
    source_mode: 'simulated',
    is_online: true,
    state_json: { temperature: 24.5, humidity: 45 },
  });
  const realDevice = await createDev(hA, {
    name_ar: 'مقبس حقيقي',
    name_en: 'Real Plug',
    type_code: 'plug',
    room_id: living.id,
    source_mode: 'real',
    is_online: true,
    is_on: false,
  });
  const offlineDevice = await createDev(hA, {
    name_ar: 'مروحة مطفية الشبكة',
    name_en: 'Offline Fan',
    type_code: 'fan',
    room_id: bedroom.id,
    source_mode: 'offline',
    is_online: false,
    is_on: false,
  });

  const ask = async (headers, message) => {
    const r = await fetch(`${baseUrl}/api/aura/message`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ message }),
    });
    assert.equal(r.status, 200);
    return r.json();
  };

  // 1. Iraqi Dialect
  const s1a = await ask(hA, 'شغل ضوء غرفة النوم');
  assert.equal(s1a.executionStatus, 'ok');
  assert.equal(s1a.actionCard.id, bedLight.id);
  assert.equal(s1a.actionCard.is_on, true);

  // 2. Contextual Follow-up with Pronouns ("خليها 50%" -> "رجعها 100%")
  const s2a = await ask(hA, 'خليها 50%');
  assert.equal(s2a.executionStatus, 'ok');
  assert.equal(s2a.actionCard.id, bedLight.id);
  assert.equal(s2a.actionCard.state_json.brightness, 50);

  const s2b = await ask(hA, 'رجعها 100%');
  assert.equal(s2b.executionStatus, 'ok');
  assert.equal(s2b.actionCard.id, bedLight.id);
  assert.equal(s2b.actionCard.state_json.brightness, 100);

  // 1b. "طفي المكيف بالصالة" & "خلي المكيف على 24 درجة"
  const s1b = await ask(hA, 'طفي المكيف بالصالة');
  assert.equal(s1b.executionStatus, 'ok');
  assert.equal(s1b.actionCard.id, livingAc.id);
  assert.equal(s1b.actionCard.is_on, false);

  const s1c = await ask(hA, 'خلي المكيف على 24 درجة');
  assert.equal(s1c.executionStatus, 'ok');
  assert.equal(s1c.actionCard.state_json.targetTemp, 24);

  // 1d. "شنو درجة حرارة الغرفة؟"
  const s1d = await ask(hA, 'شنو درجة حرارة الغرفة؟');
  assert.equal(s1d.executionStatus, 'ok');
  assert.ok(s1d.reply.includes('24.5'));

  // 1e. "شكد استهلاك الكهرباء اليوم؟"
  const s1e = await ask(hA, 'شكد استهلاك الكهرباء اليوم؟');
  assert.equal(s1e.executionStatus, 'ok');
  assert.ok(s1e.analyticsCard);

  // 3. Ambiguous cases (must clarify or ask confirmation, never guess)
  const s3a = await ask(hA, 'شغل الجهاز');
  assert.notEqual(s3a.executionStatus, 'ok');

  const s3b = await ask(hA, 'طفي كلشي');
  assert.equal(s3b.requiresConfirmation, true);

  const s3c = await ask(hA, 'شغل ضوء');
  assert.equal(s3c.executionStatus, 'needs_clarification');

  // 4. Security: REAL & OFFLINE must be blocked and state unchanged
  const s4Real = await ask(hA, 'شغل مقبس حقيقي');
  assert.equal(s4Real.executionStatus, 'blocked_real_device');

  const s4Off = await ask(hA, 'شغل مروحة مطفية الشبكة');
  assert.equal(s4Off.executionStatus, 'failed_offline');

  const devsAfter = (await fetch(`${baseUrl}/api/devices`, { headers: hA }).then((r) => r.json())).devices;
  assert.equal(devsAfter.find((d) => d.id === realDevice.id).is_on, false);
  assert.equal(devsAfter.find((d) => d.id === offlineDevice.id).is_on, false);
  assert.equal(devsAfter.find((d) => d.id === kitchenLight.id).is_on, false);

  // 5. Stability: Concurrent requests & User Data Isolation
  const conc = await Promise.all([
    ask(hA, 'شنو حالة البيت؟'),
    ask(hA, 'شكد استهلاك الكهرباء اليوم؟'),
    ask(hB, 'شنو حالة البيت؟'),
  ]);
  assert.ok(conc[2].reply.includes('0 جهاز')); // User B has 0 devices, no leak from User A!
});
