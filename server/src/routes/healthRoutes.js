import { Router } from 'express';
import { env } from '../config/env.js';
import { checkDbHealth } from '../db/database.js';

const router = Router();
const startedAt = Date.now();

router.get('/health', async (_req, res) => {
  const db = await checkDbHealth();
  res.json({
    status: db.connected ? 'ok' : 'degraded',
    service: 'nexus-aura-backend',
    version: env.appVersion,
    database: db,
    uptimeSeconds: Math.floor((Date.now() - startedAt) / 1000),
    serverTime: new Date().toISOString(),
    aiProvider: env.openRouterApiKey ? 'openrouter' : 'local_mock',
    model: env.openRouterApiKey ? env.openRouterModel : 'aura-local-mock',
  });
});

router.get('/system/status', async (_req, res) => {
  const db = await checkDbHealth();
  res.json({
    server: 'online',
    database: db,
    weatherService: 'open-meteo',
    auraAi: {
      provider: env.openRouterApiKey ? 'openrouter' : 'local_mock',
      configured: Boolean(env.openRouterApiKey),
    },
    uptimeSeconds: Math.floor((Date.now() - startedAt) / 1000),
    serverTime: new Date().toISOString(),
  });
});

export default router;
