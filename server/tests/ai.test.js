import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import app from '../src/app.js';
import { validateToolCall } from '../src/tools/toolValidator.js';
import { runMockAi } from '../src/services/mockAiService.js';

test('Tool validator allows valid control_device call', () => {
  const res = validateToolCall(
    {
      name: 'control_device',
      arguments: {
        device_id: 'dev_living_ac',
        action: 'set_ac_temp',
        parameters: { targetTemp: 24 },
      },
    },
    { devices: [{ id: 'dev_living_ac' }] }
  );
  assert.equal(res.valid, true);
});

test('Tool validator rejects unauthorized tool name', () => {
  const res = validateToolCall({ name: 'exec_shell', arguments: {} });
  assert.equal(res.valid, false);
});

test('Tool validator rejects out-of-range AC temperature', () => {
  const res = validateToolCall({
    name: 'control_device',
    arguments: {
      device_id: 'dev_living_ac',
      action: 'set_ac_temp',
      parameters: { targetTemp: 99 },
    },
  });
  assert.equal(res.valid, false);
});

test('Mock AI understands Arabic terrace lights command', () => {
  const res = runMockAi({ message: 'شغل كلوبات الطارمة', language: 'ar' });
  assert.equal(res.provider, 'local_mock');
  assert.equal(res.toolCalls[0].name, 'control_device');
  assert.equal(res.toolCalls[0].arguments.device_id, 'dev_terrace_light');
  assert.equal(res.toolCalls[0].arguments.action, 'turn_on');
});

test('Mock AI understands Arabic cinema scene command', () => {
  const res = runMockAi({ message: 'فعل وضع السينما', language: 'ar' });
  assert.equal(res.toolCalls[0].name, 'activate_scene');
  assert.equal(res.toolCalls[0].arguments.scene_id, 'scene_cinema');
});

test('HTTP /api/health and /api/ai/chat endpoints work & reject unsafe input', async () => {
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}`;

  try {
    const healthRes = await fetch(`${baseUrl}/api/health`);
    assert.equal(healthRes.status, 200);
    const healthJson = await healthRes.json();
    assert.equal(healthJson.status, 'ok');

    const chatRes = await fetch(`${baseUrl}/api/ai/chat`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        message: 'شغل المكيف وخليه على 24',
        language: 'ar',
        context: {
          devices: [
            {
              id: 'dev_living_ac',
              nameAr: 'مكيف غرفة المعيشة',
              nameEn: 'Living Room AC',
              type: 'ac',
            },
          ],
        },
      }),
    });
    assert.equal(chatRes.status, 200);
    const chatJson = await chatRes.json();
    assert.ok(chatJson.reply && chatJson.reply.length > 0);
    if (chatJson.toolCalls.length > 0) {
      assert.equal(chatJson.toolCalls[0].name, 'control_device');
      assert.equal(chatJson.toolCalls[0].arguments.device_id, 'dev_living_ac');
    }

    const badRes = await fetch(`${baseUrl}/api/ai/chat`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ message: '; DROP TABLE devices;' }),
    });
    assert.equal(badRes.status, 400);
  } finally {
    server.close();
  }
});
