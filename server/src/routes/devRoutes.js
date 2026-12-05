import { Router } from 'express';
import { getAuraConfig, updateAuraConfig } from '../ai/auraConfigService.js';
import { env } from '../config/env.js';
import { query } from '../db/database.js';
import { requireAuth } from '../middleware/authMiddleware.js';
import { mqttService } from '../mqtt/mqttService.js';
import { createBackup, listBackups, resolveSafeBackupPath, restoreBackup } from '../services/backupService.js';
import { getRecentErrorLogs } from '../services/loggerService.js';
import { getSystemMonitoring } from '../services/monitoringService.js';
import { simulationEngine } from '../simulation/simulationEngine.js';

const router = Router();

function requireDeveloper(req, res, next) {
  if (!req.user || req.user.role !== 'developer') {
    return res.status(403).json({ error: 'Developer SAADI access required' });
  }
  next();
}

router.use(requireAuth, requireDeveloper);

router.get('/status', async (req, res, next) => {
  try {
    const devCounts = await query(
      `SELECT d.source_mode, COUNT(*)::int AS count
       FROM devices d
       JOIN homes h ON h.id = d.home_id
       WHERE h.user_id = $1
       GROUP BY d.source_mode`,
      [req.user.id]
    );
    res.json({
      developer: 'SAADI',
      simulation: simulationEngine.getStatus(),
      mqtt: mqttService.getStatus(),
      devicesBySource: devCounts.rows,
    });
  } catch (err) {
    next(err);
  }
});

router.post('/simulation/start', (_req, res) => {
  simulationEngine.start();
  res.json({ ok: true, simulation: simulationEngine.getStatus() });
});

router.post('/simulation/stop', (_req, res) => {
  simulationEngine.stop();
  res.json({ ok: true, simulation: simulationEngine.getStatus() });
});

router.post('/simulation/tick', async (_req, res, next) => {
  try {
    const result = await simulationEngine.tick();
    res.json({ ok: true, result });
  } catch (err) {
    next(err);
  }
});

router.get('/mqtt/messages', async (_req, res, next) => {
  try {
    const rows = await query(
      `SELECT id, topic, direction, qos, payload, created_at
       FROM mqtt_messages
       ORDER BY id DESC
       LIMIT 40`
    );
    res.json({
      mqtt: mqttService.getStatus(),
      messages: rows.rows.length > 0 ? rows.rows : mqttService.recentMessages,
    });
  } catch (err) {
    next(err);
  }
});

router.get('/simulation/logs', async (req, res, next) => {
  try {
    const rows = await query(
      `SELECT sl.id, sl.device_id, sl.level, sl.message, sl.created_at
       FROM simulation_logs sl
       LEFT JOIN homes h ON h.id = sl.home_id
       WHERE sl.home_id IS NULL OR h.user_id = $1
       ORDER BY sl.id DESC
       LIMIT 50`,
      [req.user.id]
    );
    res.json({ logs: rows.rows });
  } catch (err) {
    next(err);
  }
});

router.get('/devices/:id/events', async (req, res, next) => {
  try {
    const rows = await query(
      `SELECT al.id, al.event_type, al.source, al.description, al.created_at
       FROM activity_logs al
       JOIN homes h ON h.id = al.home_id
       WHERE al.device_id = $1 AND h.user_id = $2
       ORDER BY al.id DESC
       LIMIT 50`,
      [req.params.id, req.user.id]
    );
    res.json({ events: rows.rows });
  } catch (err) {
    next(err);
  }
});

router.get('/ai/config', (_req, res) => {
  res.json(getAuraConfig());
});

router.put('/ai/config', (req, res) => {
  res.json(updateAuraConfig(req.body || {}));
});

router.post('/ai/test-connection', async (_req, res) => {
  if (!env.openRouterApiKey) {
    return res.json({
      connected: false,
      provider: 'local_fallback',
      reason: 'OPENROUTER_API_KEY not configured',
    });
  }
  try {
    const resp = await fetch(`${env.openRouterBaseUrl}/models`, {
      headers: { Authorization: `Bearer ${env.openRouterApiKey}` },
      signal: AbortSignal.timeout(5000),
    });
    return res.json({
      connected: resp.ok,
      statusCode: resp.status,
      provider: 'openrouter',
    });
  } catch (err) {
    return res.json({
      connected: false,
      provider: 'openrouter',
      reason: err.message,
    });
  }
});

router.get('/ai/logs', async (_req, res, next) => {
  try {
    const logs = await query(
      `SELECT id, user_id, provider, model, prompt_tokens, completion_tokens, response_time_ms, status, error_message, created_at
       FROM aura_request_logs
       ORDER BY id DESC
       LIMIT 50`
    );
    res.json({ logs: logs.rows });
  } catch (err) {
    next(err);
  }
});

router.get('/monitoring', async (_req, res, next) => {
  try {
    const monitoring = await getSystemMonitoring();
    const backups = await listBackups();
    res.json({
      developer: 'SAADI',
      monitoring,
      backups: backups.slice(0, 5),
      recentErrors: getRecentErrorLogs(15),
    });
  } catch (err) {
    next(err);
  }
});

router.get('/errors', (_req, res) => {
  res.json({ errors: getRecentErrorLogs(50) });
});

router.get('/backups', async (_req, res, next) => {
  try {
    res.json({ backups: await listBackups() });
  } catch (err) {
    next(err);
  }
});

router.post('/backup', async (_req, res, next) => {
  try {
    const info = await createBackup();
    res.status(201).json(info);
  } catch (err) {
    next(err);
  }
});

router.post('/backup/restore', async (req, res, next) => {
  try {
    const { fileName } = req.body || {};
    if (!fileName) return res.status(400).json({ error: 'fileName is required' });
    const safePath = resolveSafeBackupPath(fileName);
    const result = await restoreBackup(safePath);
    res.json(result);
  } catch (err) {
    next(err);
  }
});

export default router;
