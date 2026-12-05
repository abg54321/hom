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

test('Phase 03: Iraqi dialect, multi-turn context, energy analytics, suggestions, safe execution & SAADI AI dev', async () => {
  const reg = await fetch(`${baseUrl}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'SAADI',
      email: 'saadi.p3@nexus.local',
      password: 'password123',
      developerKey: 'SAADI_DEV_2026',
    }),
  }).then((r) => r.json());
  const headers = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${reg.accessToken}`,
  };

  const rooms = (
    await fetch(`${baseUrl}/api/devices/rooms`, { headers }).then((r) => r.json())
  ).rooms;
  const living = rooms.find((r) => r.icon_key === 'living');
  const bedroom = rooms.find((r) => r.icon_key === 'bedroom');

  // Create simulated devices in Living & Bedroom + 1 REAL device + 1 OFFLINE device
  const livingLight = (
    await fetch(`${baseUrl}/api/devices`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        name_ar: 'ضويات الصالة',
        name_en: 'Living Lights',
        type_code: 'light',
        room_id: living.id,
        source_mode: 'simulated',
        is_online: true,
      }),
    }).then((r) => r.json())
  ).device;

  const livingAc = (
    await fetch(`${baseUrl}/api/devices`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        name_ar: 'مكيف الصالة',
        name_en: 'Living AC',
        type_code: 'ac',
        room_id: living.id,
        source_mode: 'simulated',
        is_online: true,
      }),
    }).then((r) => r.json())
  ).device;

  const bedroomAc = (
    await fetch(`${baseUrl}/api/devices`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        name_ar: 'مكيف غرفة النوم',
        name_en: 'Bedroom AC',
        type_code: 'ac',
        room_id: bedroom.id,
        source_mode: 'simulated',
        is_online: true,
      }),
    }).then((r) => r.json())
  ).device;

  const realPlug = (
    await fetch(`${baseUrl}/api/devices`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        name_ar: 'مقبس حقيقي',
        name_en: 'Real Plug',
        type_code: 'plug',
        room_id: living.id,
        source_mode: 'real',
        is_online: true,
      }),
    }).then((r) => r.json())
  ).device;

  const askAura = async (message) => {
    const r = await fetch(`${baseUrl}/api/aura/message`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ message }),
    });
    assert.equal(r.status, 200);
    return r.json();
  };

  // 1. Iraqi dialect: "شغل ضويات الصالة"
  const r1 = await askAura('شغل ضويات الصالة');
  assert.equal(r1.executionStatus, 'ok');
  assert.equal(r1.actionCard.id, livingLight.id);
  assert.equal(r1.actionCard.is_on, true);

  // 2. Multi-turn context: "شغل المكيف" -> asks which room -> "غرفة النوم"
  const r2 = await askAura('شغل المكيف');
  assert.equal(r2.executionStatus, 'needs_clarification');
  assert.ok(r2.reply.includes('غرفة'));

  const r3 = await askAura('غرفة النوم');
  assert.equal(r3.executionStatus, 'ok');
  assert.equal(r3.actionCard.id, bedroomAc.id);
  assert.equal(r3.actionCard.is_on, true);

  // 3. Blocked REAL device command
  const rReal = await askAura('شغل مقبس حقيقي');
  assert.equal(rReal.executionStatus, 'blocked_real_device');
  assert.equal(realPlug.source_mode, 'real');

  // 4. Sensitive command requires confirmation -> confirm
  const rConfirm = await askAura('طفي جميع الأجهزة');
  assert.equal(rConfirm.requiresConfirmation, true);
  assert.ok(rConfirm.pendingAction);

  const confirmed = await fetch(`${baseUrl}/api/aura/confirm`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ pendingAction: rConfirm.pendingAction }),
  }).then((r) => r.json());
  assert.equal(confirmed.ok, true);

  // 5. Prediction when data insufficient -> informs user honestly
  const rPredEmpty = await askAura('توقع استهلاك الكهرباء الشهري');
  assert.equal(rPredEmpty.analyticsCard.prediction.hasEnoughData, false);

  // Record 3 energy readings -> prediction works & IQD cost calculated
  for (let i = 0; i < 3; i++) {
    await fetch(`${baseUrl}/api/devices/readings`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        device_id: livingAc.id,
        reading_type: 'energy',
        reading_value: 1.5,
        data_source: 'simulated',
      }),
    });
  }
  const rEnergy = await askAura('شكد مستهلكين كهرباء اليوم؟');
  assert.ok(rEnergy.analyticsCard.daily.totalKwh >= 4.5);
  assert.ok(rEnergy.analyticsCard.daily.estimatedCostIqd > 0);
  assert.equal(rEnergy.analyticsCard.prediction.hasEnoughData, true);

  // 6. Proactive suggestions (accept/reject)
  await askAura('شغل مكيف الصالة');
  const suggList = (
    await fetch(`${baseUrl}/api/aura/suggestions`, { headers }).then((r) => r.json())
  ).suggestions;
  assert.ok(suggList.length > 0);
  const pendingSugg = suggList.find((s) => s.status === 'pending');
  if (pendingSugg) {
    const resp = await fetch(`${baseUrl}/api/aura/suggestions/${pendingSugg.id}/respond`, {
      method: 'POST',
      headers,
      body: JSON.stringify({ decision: 'accept' }),
    }).then((r) => r.json());
    assert.equal(resp.suggestion.status, 'accepted');
  }

  // 7. SAADI AI Dev Config & Logs
  const aiCfg = await fetch(`${baseUrl}/api/dev/ai/config`, {
    method: 'PUT',
    headers,
    body: JSON.stringify({ model: 'anthropic/claude-3.5-sonnet' }),
  }).then((r) => r.json());
  assert.equal(aiCfg.model, 'anthropic/claude-3.5-sonnet');

  const aiLogs = await fetch(`${baseUrl}/api/dev/ai/logs`, { headers }).then((r) => r.json());
  assert.ok(aiLogs.logs.length > 0);
});
