import { env } from '../config/env.js';
import { query } from '../db/database.js';
import { getAuditLogs, recordAudit } from '../services/auditService.js';
import { executeBackendScene } from '../services/automationService.js';
import { sendDeviceCommand } from '../services/deviceService.js';
import { runMockAi } from '../services/mockAiService.js';
import { callOpenRouter } from '../services/openRouterService.js';
import { validateToolCall } from '../tools/toolValidator.js';

export async function handleChat(req, res, next) {
  try {
    const { message, language = 'ar', history = [], context = {} } = req.body;

    let aiResult;
    if (env.openRouterApiKey) {
      try {
        aiResult = await callOpenRouter({ message, language, history, context });
      } catch (err) {
        // Safe fallback to local mock if OpenRouter fails
        aiResult = runMockAi({ message, language, context });
        aiResult.fallbackReason = err.message;
      }
    } else {
      aiResult = runMockAi({ message, language, context });
    }

    const validatedCalls = [];
    const rejectedCalls = [];

    for (const call of aiResult.toolCalls || []) {
      const check = validateToolCall(call, context);
      if (check.valid) {
        validatedCalls.push(check.sanitized);
      } else {
        rejectedCalls.push({ call, reason: check.error });
      }
    }

    recordAudit({
      message,
      language,
      provider: aiResult.provider,
      validatedCalls,
      rejectedCalls,
    });

    res.json({
      reply: aiResult.reply,
      provider: aiResult.provider,
      toolCalls: validatedCalls,
      rejectedCalls,
    });
  } catch (err) {
    next(err);
  }
}

export function handleAuditLogs(_req, res) {
  res.json({ logs: getAuditLogs(50) });
}

export async function handleAiExecute(req, res, next) {
  try {
    const { device_id, command, params, scene } = req.body || {};
    if (scene) {
      const result = await executeBackendScene(req.user.id, scene);
      return res.json({ ok: true, mode: 'simulated_only', result });
    }
    if (!device_id || !command) {
      return res.status(400).json({ error: 'device_id and command are required' });
    }

    const devCheck = await query(
      `SELECT d.id, d.source_mode
       FROM devices d
       JOIN homes h ON h.id = d.home_id
       WHERE d.id = $1 AND h.user_id = $2`,
      [device_id, req.user.id]
    );
    if (devCheck.rows.length === 0) {
      return res.status(404).json({ error: 'Device not found for user' });
    }
    if (devCheck.rows[0].source_mode !== 'simulated') {
      return res.status(403).json({
        error: 'Phase 02 security policy: AURA AI can only control SIMULATED devices',
      });
    }

    const result = await sendDeviceCommand(
      req.user.id,
      device_id,
      command,
      params || {}
    );
    recordAudit({
      source: 'aura_ai',
      userId: req.user.id,
      device_id,
      command,
    });
    res.json({ ok: true, ...result });
  } catch (err) {
    next(err);
  }
}
